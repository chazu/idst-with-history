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
{ import: StaticCompiler }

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

"Program is the StaticProgram that gets the static expressions.  In dynamic mode it is nil.

 (static) and (dynamic) change the mode for the rest of the file.  (static expr...) and (dynamic
 expr...) change it only for the expressions.  Static code without the option -o is an error."

Program := [ nil ]	"see the option -o"
Mode	:= [ #dynamic ]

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
    | expr mode |
    mode := Mode.
    outer := CurrentEvaluator.
    CurrentEvaluator := self.
    [expr := self next]
	whileTrue:
	   [Options verbose ifTrue: [expr println].
	    expr := self evaluate: expr.
	    Options verbose ifTrue: [StdOut nextPutAll: ' => '; println: expr]].
    CurrentEvaluator := outer.
    Mode := mode.
]

ColaEvaluator evaluate: expr
[
    | head |
    head := (expr isExpression and: [expr notEmpty]) ifTrue: [expr first].
    (head == #static or: [head == #dynamic]) ifTrue: [^self evaluate: expr inMode: head].
    ^Mode == #static
	ifTrue:  [self evaluateStatic: expr head: head]
	ifFalse: [self evaluateDynamic: expr head: head]
]

"A grammar can send evaluate to an expression while it reads the input.  The message eval always
 evaluates the expression now, but evaluate obeys the mode."

Object evaluate		[ ^CurrentEvaluator evaluate: self ]

ColaEvaluator evaluate: expr inMode: aSymbol
[
    | mode result |
    (aSymbol == #static and: [Program isNil]) ifTrue: [self error: 'static code needs the option -o FILE'].
    mode := Mode.
    Mode := aSymbol.
    expr size == 1 ifTrue: [^nil].
    expr from: 1 do: [:e | result := self evaluate: e].
    Mode := mode.
    ^result
]

"In dynamic mode an entry is a normal definition."

ColaEvaluator evaluateDynamic: expr head: head
[
    head == #entry ifTrue: [expr := self dynamicEntry: expr.  head := #define].
    (head == #define and: [expr size > 1 and: [expr second isSymbol]])
	ifTrue: [DynamicDefinitions add: (self definition: expr) named: expr second].
    ^expr eval
]

ColaEvaluator dynamicEntry: expr
[
    | table |
    expr size > 2 ifFalse: [self error: 'syntax error: ', expr printString].
    (expr size == 3 and: [expr third isLambda or: [expr third isString]])
	ifTrue: [^Expression with: #define with: expr second with: expr third].
    table := OrderedCollection new.
    table add: #let; add: (Expression with: (Expression with: #'_table'
	with: (Expression with: #malloc with: (Expression with: #* with: expr size - 2 with: #_WORD_SIZE)))).
    2 to: expr size - 1 do: [:i |
	table add: ((Expression new: 4) at: 0 put: #'set-long@'; at: 1 put: #'_table'; at: 2 put: i - 2; at: 3 put: (expr at: i); yourself)].
    table add: #'_table'.
    ^Expression with: #define with: expr second with: table asExpression
]

"(load file) reads the file now.  Its expressions are static too."

ColaEvaluator evaluateStatic: expr head: head
[
    | definition |
    head == #load ifTrue: [^expr eval].
    definition := self definition: expr.
    (head == #define and: [expr size > 1 and: [expr second isSymbol]])
	ifTrue: [StaticDefinitions add: definition named: expr second].
    Program compile: definition.
    ^nil
]

ColaEvaluator definition: expr
[
    ^Definition of: expr position: name, ':', input line printString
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

_object printErrorPosition
[
    CurrentPosition value ifTrue: [^CurrentPosition value printPosition].
    CurrentEvaluator ifTrue: [CurrentEvaluator printPosition].
]

Object error: reason
[
    StdErr cr; backtrace; cr.
    self printErrorPosition.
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
    self printErrorPosition.
    {
	fprintf(stderr, "%s does not understand '%s'\n\n", (char *)v__cName, (char *)v__cSelector);
	exit(1);
    }
]

"-o FILE: the files after this option are static.  Write C code for them to FILE."

[
    | done output |
    Options libdir: (OS argumentAt: 0) dirname, '/../jolt2'.
    OS arguments do:
	[:arg |
	    (Program and: [output isNil])
		ifTrue: [output := arg.  Mode := #static]
		ifFalse:
		   [arg = '-o'
			ifTrue:  [Program := StaticProgram new]
			ifFalse:
			   [((Options parseOption: arg) or: [CompilerOptions parseOption: arg])
				ifFalse: [ColaEvaluator readFileNamed: (done := arg)]]]].
    done ifFalse: [ColaEvaluator readFile: StdIn].
    Program ifTrue: [Program writeFileNamed: output].
]
