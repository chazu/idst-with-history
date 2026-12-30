" main.st -- read and evaluate files of Jolt expressions

  The parser comes from FunctionParser.g.  The compiler and the .k files are the ones in ../jolt2.
"

{ import: Object }

{ import: Expression }
{ import: Compiler }
{ import: CompilerOptions }
{ import: CodeGenerator }
{ import: CodeGenerator-local }
{ import: Options }

{ import: FunctionParser }
{ import: Grammar }

"The parser makes TokenGroups.  The compiler and the .k files need Expressions."

TokenGroup asExpression
[
    | expr index |
    expr := Expression new: self size.
    index := 0.
    self do: [:element | expr at: index put: element asExpression.  index := index + 1].
    ^expr
]

"----------------------------------------------------------------"

ColaEvaluator : Object ( name input outer )

CurrentEvaluator := [ nil ]	"for error messages"

ColaEvaluator on: aStream name: aString
[
    self := self new.
    name := aString.
    input := aStream tokenStream.
]

"Answer nil, not an expression, at the end of the input."

ColaEvaluator next
[
    | parser near |
    parser := FunctionParser new.
    parser Spacing :input.
    input atEnd ifTrue: [^nil].
    (parser start :input) ifTrue: [^parser result].
    near := input printString.
    self error: 'syntax error near: ', (near copyFrom: 0 to: (near size min: 60) - 1)
]

ColaEvaluator evaluateAll
[
    | expr |
    outer := CurrentEvaluator.
    CurrentEvaluator := self.
    [expr := self next]
	whileTrue:
	   [Options verbose ifTrue: [expr println].
	    expr := expr eval.
	    Options verbose ifTrue: [StdOut nextPutAll: ' => '; println: expr]].
    CurrentEvaluator := outer.
]

"A grammar without a quote reads the input after the expression that contains it.  The result is an
 expression that replaces the grammar.  The syntax apply-grammar is in ../jolt2/boot.k."

ColaEvaluator input	[ ^input ]

Grammar translate: aCompiler
[
    ^(Expression with: #'apply-grammar' with: self with: CurrentEvaluator input) translate: aCompiler
]

ColaEvaluator printPosition
[
    StdErr nextPutAll: name; nextPut: $:; print: input line; nextPutAll: ': '.
]

ColaEvaluator readFileNamed: fileName
[
    self readFile:
	(fileName = '-'
	    ifTrue:  [StdIn]
	    ifFalse: [(File openIfPresent: fileName) ifNil: [File open: Options libdir, '/', fileName]])
]

"boot.k sends this message, with a file or a string."

ColaEvaluator readFile: aFile
[
    (self on: aFile name: (aFile isFile ifTrue: [aFile name] ifFalse: ['<string>'])) evaluateAll
]

"----------------------------------------------------------------"

Object error: reason
[
    StdErr cr; backtrace; cr.
    CurrentEvaluator ifTrue: [CurrentEvaluator printPosition].
    StdErr nextPutAll: reason; cr; cr.
    { exit(1); }.
]

_object doesNotUnderstand: aSelector
[
    | _cName _cSelector |
    _cName := self _debugName.
    _cSelector := aSelector _stringValue.
    {
	fprintf(stderr, "\n%s\n", _backtrace());
	fflush(stderr);
    }.
    CurrentEvaluator ifTrue: [CurrentEvaluator printPosition].
    {
	fprintf(stderr, "%s does not understand '%s'\n\n", (char *)v__cName, (char *)v__cSelector);
	exit(1);
    }
]

[
    | done |
    Options libdir: (OS argumentAt: 0) dirname, '/../jolt2'.
    OS arguments do:
	[:arg |
	    ((Options parseOption: arg) or: [CompilerOptions parseOption: arg])
		ifFalse: [ColaEvaluator readFileNamed: (done := arg)]].
    done ifFalse: [ColaEvaluator readFile: StdIn].
]
