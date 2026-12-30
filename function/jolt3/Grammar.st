" Grammar.st -- grammars inside Jolt expressions

  RuleParser.g reads the rules.  RuleGenerator.g makes a Jolt lambda from a rule when the rule is
  used for the first time.  The lambda sends messages to a Matcher.
"

{ import: Objects }
{ import: Expression }
{ import: Compiler }
{ import: FunctionParser }
{ import: RuleGenerator }

"---------------- the input and the results while a grammar runs"

Matcher : Object ( input result slots )

Matcher on: aTokenStream
[
    self := self new.
    input := aTokenStream.
]

"Messages for the actions in a grammar.  Slots start at 0, and each use of a rule has its own."

Matcher @ slot		[ ^slots at: slot ]
Matcher peek		[ ^input peek ]
Matcher readPosition	[ ^input index ]
Matcher contents	[ ^input printString ]

"Messages from the code of RuleGenerator.  Those that match something answer nil if they fail."

Matcher position	[ ^input position ]
Matcher reset :position	[  input position: position.  ^nil ]
Matcher atEnd		[ ^input atEnd ]

Matcher result		[ ^result ]
Matcher setResult :x	[  result := x ]
Matcher store :slot	[  slots at: slot put: result ]
Matcher collect :slot	[  slots at: slot put: (result := OrderedCollection new) ]

"In (. ->0)* ->1 slot 0 gets a result for each element.  In .* ->1 there is no result to collect."

Matcher add :slot
[
    result == (slots at: slot) ifTrue: [self error: '->', slot printString, ' collects an expression without a result'].
    (slots at: slot) addLast: result
]

Matcher text :start
[
    result := start ifTrue: [start text: input position] ifFalse: [String new: 0]
]

Matcher next		[ ^input nextToken ]

Matcher storeNext :slot
[
    | token |
    (token := input nextToken) ifFalse: [^nil].
    slots at: slot put: (result := token value).
]

Matcher literal :x
[
    (input peekToken and: [input peek == x]) ifFalse: [^nil].
    input nextToken.
]

Matcher string :aString
[
    ^aString isEmpty or: [input matchString: aString]
]

Matcher class :characterClass
[
    | c |
    ((c := input peek) isSmallInteger and: [0 ~~ (characterClass bitAt: c)]) ifFalse: [^nil].
    input nextToken.
]

"#( e ) matches a list that is the next element of the input.  A string is not a list."

Matcher enter
[
    | outer |
    (input peek isSequenceableCollection and: [input peek isString not]) ifFalse: [^nil].
    outer := Array with: input with: input position.
    input := input next tokenStream.
    ^outer
]

Matcher leave :outer :matched
[
    input := outer first.
    matched ifFalse: [^self reset :outer second].
]

Matcher apply :aRule
[
    | outer matched |
    outer := slots.
    slots := aRule newSlots.
    matched := aRule _apply: self.
    slots := outer.
    ^matched
]

"---------------- rules"

GrammarRule : Object ( grammar name expression slots _function )

GrammarRule withName: aSymbol expression: aTokenGroup in: aGrammar
[
    self := self new.
    name := aSymbol.
    expression := aTokenGroup.
    grammar := aGrammar.
]

RuleGenerator for: aGrammar	[ self := self new.  grammar := aGrammar ]
RuleGenerator slots		[ ^slots ]

GrammarRule compile
[
    | generator |
    generator := RuleGenerator for: grammar.
    (generator start :(TokenGroup with: expression) tokenStream) ifFalse: [self error: 'cannot compile rule ', name].
    slots := generator slots.
    _function := generator result asExpression _eval.
]

GrammarRule newSlots
[
    _function ifFalse: [self compile].
    ^Array new: slots
]

GrammarRule _apply: aMatcher
{
    _return ((oop (*)(oop, oop, oop))self->v__function)(0, v_aMatcher, v_aMatcher);
}

"The rule COLA-expression reads a Jolt expression."

FormRule : GrammarRule ()

FormRule newSlots	[ ^nil ]
FormRule _apply: matcher	[ ^matcher matchForm ]

Matcher matchForm
[
    | parser |
    parser := FunctionParser new.
    (parser start :input) ifFalse: [^nil].
    result := parser result.
]

"---------------- grammars"

Grammar : IdentityDictionary ( name lastRule startRule )

Grammars := [ IdentityDictionary new ]

Grammar name: aSymbol		[  Grammars at: (name := aSymbol) put: self ]
Grammar named: aSymbol		[ ^Grammars at: aSymbol ifAbsent: [self error: 'no such grammar: ', aSymbol] ]

Grammar at: ruleName		[ ^super at: ruleName ifAbsent: [self error: 'no such rule: ', ruleName] ]

Grammar at: ruleName put: expression
[
    (self includesKey: ruleName) ifTrue: [StdErr nextPutAll: 'grammar rule ', ruleName, ' is redefined\n'].
    ^super at: ruleName put: (lastRule := GrammarRule withName: ruleName expression: expression in: self)
]

Grammar startWith: expression
[
    startRule := GrammarRule withName: #start expression: expression in: self.
]

"Answer the result, or nil if the grammar does not match.  parse: continues from the position of a TokenStream."

Grammar parse: input
[
    | matcher |
    matcher := Matcher on: input tokenStream.
    ^(matcher apply :(startRule ifNil: [lastRule])) ifTrue: [matcher result]
]

Grammar match: aCollection	[ ^self parse: aCollection tokenStream ]
Grammar parseError		[  self error: 'the input does not match the grammar' ]

Grammar printOn: aStream
[
    aStream nextPutAll: 'Grammar('.
    self keysDo: [:key | aStream space; nextPutAll: key asString].
    aStream nextPut: $).
]

RuleParser newGrammar	[ ^Grammar new ]

"The grammar with the name COLA is FunctionParser."

ColaGrammar : Grammar ()

ColaGrammar at: ruleName
[
    ^(ruleName == #expression or: [ruleName == #expr])
	ifTrue:  [FormRule new]
	ifFalse: [super at: ruleName]
]

[ ColaGrammar new name: #COLA ]
