" StaticCompiler.st -- write C code for Jolt expressions

  The compiler of jolt2 makes a tree of Instructions from an expression.  The dynamic code
  generators make machine code from the tree.  This file writes the tree as C statements.

  A top-level expression becomes one C function, a piece.  The pieces run one time, in the order of
  the expressions, before the first call of an entry (see static.h).

  Static code can use a name that only dynamic code defines, for example printf in boot.k.  The
  program then gets all the top-level definitions of that name, in their original order.
"

{ import: Objects }
{ import: Expression }
{ import: Instruction }
{ import: Compiler }

"---------------- definitions"

DefinitionCount := [ 0 ]

"A top-level expression and its place in the order of evaluation"

Definition : Object ( expression sequence position compiled )

Definition of: anExpression position: aString
[
    self := self new.
    expression := anExpression.
    position := aString.
    sequence := DefinitionCount := DefinitionCount + 1.
]

Definition expression	[ ^expression ]
Definition sequence	[ ^sequence ]
Definition position	[ ^position ]
Definition compiled	[ ^compiled ]
Definition compiled: b	[  compiled := b ]
Definition printPosition	[ StdErr nextPutAll: position; nextPutAll: ': ' ]	"see Object error: in main.st"

DefinitionTable : IdentityDictionary ()

DefinitionTable add: aDefinition named: aName
[
    (self at: aName ifAbsent: [self at: aName put: OrderedCollection new]) addLast: aDefinition
]

DefinitionTable named: aName	[ ^self at: aName ifAbsent: [] ]

DynamicDefinitions := [ DefinitionTable new ]
StaticDefinitions  := [ DefinitionTable new ]

"A syntax function can need a name that only static code defines.  Dynamic code then evaluates the
 latest definition.  The definition can use its own name, so remove it first."

GlobalEnvironment lookupVariable: name
[
    | var definitions |
    (var := super lookupVariable: name) ifTrue: [^var].
    (definitions := StaticDefinitions named: name) ifFalse: [^nil].
    StaticDefinitions removeKey: name ifAbsent: [].
    definitions last expression _eval.
    ^super lookupVariable: name
]

"---------------- C text"

"An identifier.  Different names can give the same identifier: see StaticEnvironment uniqueName:."

SmallInteger isIdentifierPart
[
    ^(self between: $a and: $z) or: [(self between: $A and: $Z) or: [self between: $0 and: $9]]
]

String cIdentifier
[
    | out |
    out := WriteStream on: (String new: 16).
    self do: [:c | out nextPut: (c isIdentifierPart ifTrue: [c] ifFalse: [$_])].
    ^out contents
]

Symbol cIdentifier	[ ^self asString cIdentifier ]

String cString
[
    | out |
    out := WriteStream on: (String new: 16).
    out nextPut: $".
    self do: [:c |
	((c between: 32 and: 126) and: [c ~~ $" and: [c ~~ $\\ and: [c ~~ $?]]])
	    ifTrue:  [out nextPut: c]
	    ifFalse: [out nextPut: $\\; nextPut: c // 64 + $0; nextPut: c // 8 \\ 8 + $0; nextPut: c \\ 8 + $0]].
    ^(out nextPut: $"; yourself) contents
]

Symbol cString	[ ^self asString cString ]

"A C constant of the type word.  The smallest integer has no direct notation."

Integer cWord_: _value
[
    | integer |
    integer := Integer value_: _value.
    ^integer >= 0
	ifTrue:  [integer printString, 'L']
	ifFalse: ['(-', (integer + 1) negated printString, 'L - 1)']
]

Float cDigits	[ ^String value_: self _cDigits ]

Float _cDigits
{
    static char buf[64];
    double d;
    memcpy(&d, self, sizeof(d));
    snprintf(buf, sizeof(buf), "%.17g", d);
    if (!strpbrk(buf, ".en")) strcat(buf, ".0");
    _return (oop)buf;
}

"An expression that makes a quoted object"

Object	     cLiteral: program	[ self error: 'static code cannot contain this quoted object: ', self printString ]
UndefinedObject cLiteral: program [ ^'0L' ]
SmallInteger cLiteral: program	[ ^'SMALL(', self printString, 'L)' ]
LargeInteger cLiteral: program	[ ^self printString cLiteralFor: 'jolt_integer' ]
Float	     cLiteral: program	[ ^self cDigits cLiteralFor: 'jolt_float' ]
Symbol	     cLiteral: program	[ ^program addSymbol: self ]
String	     cLiteral: program	[ ^self cLiteralFor: 'jolt_string' ]
String	     cLiteralFor: name	[ ^name, '(', self cString, ', ', self size printString, 'L)' ]

Array cLiteral: program
[
    | out |
    out := WriteStream on: (String new: 64).
    out nextPutAll: 'jolt_list('; print: self size; nextPut: $L.
    self do: [:element | out nextPutAll: ', '; nextPutAll: (element cLiteral: program)].
    ^(out nextPut: $); yourself) contents
]

"---------------- global names"

StaticVariable : Variable ( place )

StaticVariable withName: aName place: aString	[ self := self withName: aName.  place := aString ]
StaticVariable place			[ ^place ]
StaticVariable translateLvalue: compiler [ ^StaticAddress new arg: place ]
StaticVariable printOn: aStream		[ aStream print: name; nextPut: $=; nextPutAll: place ]

"value is an instruction class, and arg is its argument"

StaticEntry : Variable ( value arg )

StaticEntry withName: aName value: aLeaf arg: anObject
[
    self := self withName: aName.
    value := aLeaf.
    arg := anObject.
]

StaticEntry translateRvalue: compiler	[ ^value new arg: arg ]
StaticEntry translateLvalue: compiler	[ compiler error: 'cannot set an entry: ', name ]

StaticEnvironment : GlobalEnvironment ( names used needed )

StaticEnvironment new
[
    self := super new.
    names  := OrderedCollection new.	"the members of the struct G"
    used   := IdentitySet new.
    needed := OrderedCollection new.	"names that get their dynamic definitions"
]

StaticEnvironment names		[ ^names ]
StaticEnvironment needed	[ ^needed ]

StaticEnvironment uniqueName: aString
[
    | unique count |
    unique := aString.
    count := 1.
    [used includes: unique asSymbol] whileTrue: [unique := aString, '__', (count := count + 1) printString].
    used add: unique asSymbol.
    ^unique
]

StaticEnvironment newPlace: aString
[
    ^'G.', (names addLast: (self uniqueName: aString))
]

"Syntax is always dynamic."

StaticEnvironment lookupSyntax: name	[ ^TheGlobalEnvironment lookupSyntax: name ]
StaticEnvironment defineSyntax: name	[ ^TheGlobalEnvironment defineSyntax: name ]
StaticEnvironment defineActive: name	[ ^TheGlobalEnvironment defineActive: name ]

StaticEnvironment lookupVariable: name
[
    | var |
    (var := self at: name ifAbsent: []) ifTrue: [^var].
    (var := TheGlobalEnvironment lookupActive: name) ifTrue: [^var].
    (DynamicDefinitions named: name)
	ifTrue:  [needed addLast: name]
	ifFalse: [(self definesInitially: name) ifFalse: [^nil]].
    ^self defineVariable: name
]

Environment lookupActive: name		[ ^active ifTrue: [active at: name ifAbsent: []] ]

"(define name value) does not need the dynamic definitions, but a name that has them is global."

StaticEnvironment lookupDefined: name
[
    ^self at: name ifAbsent: [(DynamicDefinitions named: name) ifTrue: [self defineVariable: name]]
]

LocalEnvironment lookupDefined: name	[ ^self at: name ifAbsent: [parent lookupDefined: name] ]

StaticEnvironment defineVariable: name
[
    ^self at: name ifAbsent: [self at: name put: (StaticVariable withName: name place: (self newPlace: 'v_', name cIdentifier))]
]

"The names that Compiler.st defines"

InitialValues := [ #(
    (_RTLD_DEFAULT	'RTLD_DEFAULT')
    (_RTLD_LAZY		'RTLD_LAZY')
    (_RTLD_NOW		'RTLD_NOW')
    (_RTLD_GLOBAL	'RTLD_GLOBAL')
    (_dlsym		'jolt_dlsym')
    (_WORD_SIZE		'sizeof(word)')
) ]

StaticEnvironment definesInitially: name
[
    InitialValues do: [:pair | pair first == name ifTrue: [^true]].
    ^false
]

"---------------- instructions that only static code has"

StaticValue	: Leaf ()	StaticValue	name [ ^#staticvalue ]		"arg is a C expression of the type word"
StaticAddress	: Leaf ()	StaticAddress	name [ ^#staticaddress ]	"arg is a C variable"
StaticFunction	: Leaf ()	StaticFunction	name [ ^#staticfunction ]	"arg is a CFunction"
LoadWord	: Unary ()	LoadWord	name [ ^#loadword ]
StoreWord	: Binary ()	StoreWord	name [ ^#storeword ]

"---------------- C functions"

FunctionCount := [ 0 ]

CFunction : Object ( name symbol arity parameters locals body count )

"aSymbol is the name of an entry, or nil"

CFunction withName: aString symbol: aSymbol arity: anInteger
[
    self := self new.
    arity := anInteger.
    name := aString.
    symbol := aSymbol.
    parameters := OrderedCollection new.
    locals := OrderedCollection new.
    body := WriteStream on: (String new: 256).
    count := 0.
]

CFunction name		[ ^name ]
CFunction symbol	[ ^symbol ]
CFunction arity		[ ^arity ]
CFunction isExported	[ ^symbol and: [symbol ~~ #main] ]	"see StaticProgram writeMain:on:"

CFunction newParameter: aName	[ ^parameters addLast: (self newName: aName) ]
CFunction newLocal: aName	[ ^locals     addLast: (self newName: aName) ]
CFunction newName: aName	[ ^aName cIdentifier, '_', (count := count + 1) printString ]

CFunction statement: aString	[ body nextPutAll: '  '; nextPutAll: aString; nextPutAll: ';\n' ]
CFunction label: aLabel		[ body nextPut: $L; print: aLabel ordinal; nextPutAll: ':;\n' ]

CFunction isEmpty		[ ^body position == 0 ]

"Keep a value that depends on the time or the place of the evaluation"

CFunction keep: aString
[
    | temp |
    temp := locals addLast: 't', (count := count + 1) printString.
    self statement: temp, '= ', aString.
    ^temp
]

CFunction writeHeadOn: aStream
[
    self isExported ifFalse: [aStream nextPutAll: 'static '].
    aStream nextPutAll: 'word '; nextPutAll: name; nextPut: $(.
    parameters isEmpty ifTrue: [aStream nextPutAll: 'void'].
    parameters doWithIndex: [:parameter :index |
	index > 0 ifTrue: [aStream nextPutAll: ', '].
	aStream nextPutAll: 'word '; nextPutAll: parameter].
    aStream nextPut: $).
]

CFunction writePrototypeOn: aStream
[
    self writeHeadOn: aStream.
    self isExported ifTrue: [aStream nextPutAll: ' SYMBOL('; nextPutAll: symbol cString; nextPut: $)].
    aStream nextPutAll: ';\n'.
]

CFunction writeOn: aStream
[
    self writeHeadOn: aStream.
    aStream nextPutAll: '\n{\n'.
    locals do: [:local | aStream nextPutAll: '  word '; nextPutAll: local; nextPutAll: '= 0;\n'].
    symbol ifTrue: [aStream nextPutAll: '  jolt_enter();\n'].
    aStream nextPutAll: body contents; nextPutAll: '  return 0;\n}\n\n'.
]

"---------------- instructions to C

 emitC: writes the statements that an instruction needs.  It answers a C expression for the value,
 or nil if there is no value.  The expression has the type word.  It contains only constants and
 temporaries, so its value does not change when the program uses it later or more than one time."

Instruction emitC: f		[ self error: 'cannot write C for the instruction ', self name asString ]

UndefinedObject orZero		[ ^'0L' ]	"the code after a jump has no value"
String orZero			[]

Instruction valueC: f		[ ^(self emitC: f) orZero ]

ENTER emitC: f			[ ^nil ]
NOP   emitC: f			[ ^nil ]
RETV  emitC: f			[ f statement: 'return 0'.  ^nil ]
RETI4 emitC: f			[ f statement: 'return ', (lhs valueC: f).  ^nil ]
DROP  emitC: f			[ lhs emitC: f.  ^nil ]
Label emitC: f			[ f label: self.  ^nil ]
BRA   emitC: f			[ f statement: 'goto L', destination ordinal printString.  ^nil ]
BRZ   emitC: f			[ f statement: 'if (!', (lhs valueC: f), ') goto L', destination ordinal printString.  ^nil ]
BRNZ  emitC: f			[ f statement: 'if (', (lhs valueC: f), ') goto L', destination ordinal printString.  ^nil ]

"Several instructions can give the value of a block, for example in (if a b c)."

Block emitC: f
[
    | values result |
    values := 0.
    instructions do: [:insn | insn isVoid ifFalse: [values := values + 1]].
    values == 0 ifTrue: [instructions do: [:insn | insn emitC: f].  ^nil].
    (values == 1 and: [instructions last isVoid not])
	ifTrue: [instructions do: [:insn | result := insn emitC: f].  ^result].
    result := f newLocal: 'value'.
    instructions do: [:insn |
	insn isVoid
	    ifTrue:  [insn emitC: f]
	    ifFalse: [f statement: result, '= ', (insn valueC: f)]].
    ^f keep: result
]

CNSTI4  emitC: f		[ ^Integer cWord_: arg ]
CNSTP4  emitC: f		[ self error: 'static code cannot contain the address of an object in the compiler' ]
ADDRGP4 emitC: f		[ self error: 'static code cannot use a dynamic variable: ', arg printString ]
ADDRFP4 emitC: f		[ ^'(word)__builtin_frame_address(0)' ]
PARAMI4 emitC: f		[ arg location: (f newParameter: arg name).  ^nil ]
ADDRLP4 emitC: f		[ ^'ADDR(', (self placeC: f), ')' ]

StaticValue    emitC: f		[ ^arg ]
StaticAddress  emitC: f		[ ^'ADDR(', arg, ')' ]
StaticFunction emitC: f		[ ^'(word)', arg name ]

Variable name			[ ^name ]

"The C variable at an address, or nil"

Instruction   placeC: f		[ ^nil ]
StaticAddress placeC: f		[ ^arg ]
ADDRLP4	      placeC: f		[ ^arg location ifNil: [arg location: (f newLocal: arg name).  arg location] ]

"Loads and stores"

Instruction memoryC: f type: aString	[ ^'MEM(', aString, ', ', (self valueC: f), ')' ]
Instruction wordC: f			[ ^(self placeC: f) ifNil: [self memoryC: f type: 'mem_word'] ]

INDIRI1  emitC: f		[ ^f keep: (lhs memoryC: f type: 'mem_1') ]
INDIRI2  emitC: f		[ ^f keep: (lhs memoryC: f type: 'mem_2') ]
INDIRI4  emitC: f		[ ^f keep: (lhs memoryC: f type: 'mem_4') ]
LoadWord emitC: f		[ ^f keep: (lhs wordC: f) ]

Binary storeC: f type: aString
[
    | value |
    value := lhs valueC: f.
    f statement: (rhs memoryC: f type: aString), '= (', aString, ')', value.
    ^value
]

ASGNI1 emitC: f			[ ^self storeC: f type: 'mem_1' ]
ASGNI2 emitC: f			[ ^self storeC: f type: 'mem_2' ]
ASGNI4 emitC: f			[ ^self storeC: f type: 'mem_4' ]

StoreWord emitC: f
[
    | value |
    value := lhs valueC: f.
    f statement: (rhs wordC: f), '= ', value.
    ^value
]

"Arithmetic"

NOTI4 emitC: f			[ ^'(word)!', (lhs valueC: f) ]
COMI4 emitC: f			[ ^'~', (lhs valueC: f) ]
NEGI4 emitC: f			[ ^'NEG(', (lhs valueC: f), ')' ]

Binary emitC: f macro: aString
[
    | a |
    a := lhs valueC: f.
    ^aString, '(', a, ', ', (rhs valueC: f), ')'
]

Binary emitC: f operator: aString
[
    | a |
    a := lhs valueC: f.
    ^'(', a, ' ', aString, ' ', (rhs valueC: f), ')'
]

Binary emitC: f test: aString	[ ^'(word)', (self emitC: f operator: aString) ]

ADDI4 emitC: f	[ ^self emitC: f macro: 'ADD' ]
SUBI4 emitC: f	[ ^self emitC: f macro: 'SUB' ]
MULI4 emitC: f	[ ^self emitC: f macro: 'MUL' ]
SHLI4 emitC: f	[ ^self emitC: f macro: 'SHL' ]
SHLU4 emitC: f	[ ^self emitC: f macro: 'SHL' ]
SHRI4 emitC: f	[ ^self emitC: f macro: 'SHR' ]
SHRU4 emitC: f	[ ^self emitC: f macro: 'SHRU' ]
DIVI4 emitC: f	[ ^f keep: (self emitC: f operator: '/') ]	"a division by zero can stop the program"
MODI4 emitC: f	[ ^f keep: (self emitC: f operator: '%') ]
ANDI4 emitC: f	[ ^self emitC: f operator: '&' ]
ORI4  emitC: f	[ ^self emitC: f operator: '|' ]
XORI4 emitC: f	[ ^self emitC: f operator: '^' ]
LTI4  emitC: f	[ ^self emitC: f test: '<' ]
LEI4  emitC: f	[ ^self emitC: f test: '<=' ]
EQI4  emitC: f	[ ^self emitC: f test: '==' ]
NEI4  emitC: f	[ ^self emitC: f test: '!=' ]
GEI4  emitC: f	[ ^self emitC: f test: '>=' ]
GTI4  emitC: f	[ ^self emitC: f test: '>' ]

"Calls.  A direct call needs the correct number of arguments."

CALLI4 emitC: f
[
    | function types values |
    function := arguments first.
    (function name == #staticfunction and: [function arg arity == self arity])
	ifTrue:  [function := function arg name.  types := nil]
	ifFalse: [function := function isStaticConstant ifTrue: [f keep: (function valueC: f)] ifFalse: [function valueC: f].  types := WriteStream on: (String new: 32)].
    values := WriteStream on: (String new: 32).
    arguments from: 1 do: [:argument |
	| value |
	value := argument valueC: f.
	values position > 0 ifTrue: [values nextPutAll: ', '.  types ifTrue: [types nextPutAll: ', ']].
	values nextPutAll: value.
	types ifTrue: [types nextPutAll: 'word']].
    types	    ifFalse: [^f keep: function, '(', values contents, ')'].
    self arity == 0 ifTrue:  [^f keep: 'CALL0(', function, ')'].
    ^f keep: 'CALL(', function, ', (', types contents, '), (', values contents, '))'
]

"---------------- programs"

StaticProgram : Object ( environment pieces functions strings entries symbols symbolNames )

StaticProgram new
[
    self := super new.
    environment := StaticEnvironment new.
    pieces	:= OrderedCollection new.
    functions	:= OrderedCollection new.
    entries	:= OrderedCollection new.	"C declarations"
    strings	:= WriteStream on: (String new: 256).
    symbols	:= IdentityDictionary new.	"name to place"
    symbolNames	:= OrderedCollection new.	"in the order of their use"
]

StaticProgram environment	[ ^environment ]
StaticProgram strings		[ ^strings ]
StaticProgram entries		[ ^entries ]

"The program can change a string, so a string is an array and not a C constant."

StaticProgram addString: aString
[
    | name |
    name := environment uniqueName: 'chars'.
    strings nextPutAll: 'static char '; nextPutAll: name; nextPutAll: '[]= '; nextPutAll: aString cString; nextPutAll: ';\n'.
    ^name
]

StaticProgram addSymbol: aSymbol
[
    ^symbols at: aSymbol ifAbsent:
	[symbolNames addLast: aSymbol.
	 symbols at: aSymbol put: (environment newPlace: 's_', aSymbol cIdentifier)]
]

StaticProgram newFunction: aString arity: anInteger
[
    ^functions addLast: (CFunction withName: (environment uniqueName: aString) symbol: nil arity: anInteger)
]

StaticProgram newEntry: aName arity: anInteger
[
    ^functions addLast: (CFunction withName: (environment uniqueName: 'x_', aName cIdentifier) symbol: aName arity: anInteger)
]

StaticProgram literal: anObject at: place in: piece
[
    piece statement: place, '= ', (anObject cLiteral: self)
]

StaticProgram compile: aDefinition
[
    | outer compiler piece |
    outer := CurrentPosition value.
    CurrentPosition value: aDefinition.
    compiler := StaticCompiler for: self.
    piece := compiler compilePiece: aDefinition.
    piece function isEmpty ifFalse: [functions addLast: piece function.  pieces addLast: piece].
    aDefinition compiled: true.
    CurrentPosition value: outer.
]

"Error messages use this position, if there is one, and not that of the evaluator."

CurrentPosition : Object ( value )
CurrentPosition value		[ ^value ]
CurrentPosition value: x	[  value := x ]
[ CurrentPosition := CurrentPosition new ]

"Compile the dynamic definitions that the program needs.  They can need more definitions."

StaticProgram finish
[
    | index |
    index := 0.
    [index < environment needed size]
	whileTrue:
	   [(DynamicDefinitions named: (environment needed at: index)) do: [:definition |
		definition compiled ifFalse: [self compile: definition]].
	    index := index + 1].
]

StaticProgram writeOn: aStream
[
    self finish.
    aStream nextPutAll: '/* This file was written by jolt3.  Do not change it. */\n\n#include "static.h"\n\n'.
    aStream nextPutAll: strings contents; nextPutAll: '\nstatic struct {\n  word unused;\n'.
    environment names do: [:name | aStream nextPutAll: '  word '; nextPutAll: name; nextPutAll: ';\n'].
    aStream nextPutAll: '} G;\n\n'.
    functions do: [:function | function writePrototypeOn: aStream].
    aStream cr.
    entries do: [:entry | aStream nextPutAll: entry; cr].
    aStream cr.
    functions do: [:function | function writeOn: aStream].
    self writeStartOn: aStream.
    functions do: [:function | function symbol == #main ifTrue: [self writeMain: function on: aStream]].
]

StaticProgram writeStartOn: aStream
[
    aStream nextPutAll: 'static void jolt_start(void)\n{\n  jolt_roots(&G, sizeof(G));\n'.
    InitialValues do: [:pair |
	| var |
	(var := environment at: pair first ifAbsent: [])
	    ifTrue: [aStream nextPutAll: '  '; nextPutAll: var place; nextPutAll: '= (word)'; nextPutAll: pair second; nextPutAll: ';\n']].
    symbolNames do: [:symbol |
	aStream nextPutAll: '  '; nextPutAll: (symbols at: symbol); nextPutAll: '= jolt_symbol('; nextPutAll: symbol cString; nextPutAll: ');\n'].
    self sortedPieces do: [:piece |
	aStream nextPutAll: '  '; nextPutAll: piece function name; nextPutAll: '();\t/* '; nextPutAll: piece position; nextPutAll: ' */\n'].
    aStream nextPutAll: '}\n'.
]

"Most pieces are already in order."

StaticProgram sortedPieces
[
    | sorted index |
    sorted := Array new: pieces size.
    0 to: pieces size - 1 do: [:i |
	| piece |
	piece := pieces at: i.
	index := i.
	[index > 0 and: [(sorted at: index - 1) sequence > piece sequence]]
	    whileTrue: [sorted at: index put: (sorted at: index - 1).  index := index - 1].
	sorted at: index put: piece].
    ^sorted
]

"C needs the correct type for main."

StaticProgram writeMain: function on: aStream
[
    function arity > 3 ifTrue: [self error: 'main has more than 3 parameters'].
    aStream nextPutAll: '\nint main(int argc, char **argv, char **envp)\n{\n  return (int)'; nextPutAll: function name; nextPut: $(;
	nextPutAll: (#('' '(word)argc' '(word)argc, (word)argv' '(word)argc, (word)argv, (word)envp') at: function arity);
	nextPutAll: ');\n}\n'.
]

StaticProgram writeFileNamed: aString
[
    | text file |
    aString ifFalse: [self error: 'the option -o needs a file name'].
    self writeOn: (text := WriteStream on: (String new: 4096)).
    file := File create: aString.
    file write: text contents; close.
]

"A piece is a function and its place in the order"

StaticPiece : Object ( function sequence position )

StaticPiece withFunction: f definition: aDefinition
[
    self := self new.
    function := f.
    sequence := aDefinition sequence.
    position := aDefinition position.
]

StaticPiece function	[ ^function ]
StaticPiece sequence	[ ^sequence ]
StaticPiece position	[ ^position ]

"---------------- compiler"

StaticCompiler : Compiler ( program piece definedName )

"program is a StaticProgram.  piece is the CFunction that makes the quoted objects.  definedName gives
 a lambda its name in C."

StaticCompiler for: aProgram
[
    self := self withGeneratorType: CodeGenerator default.
    program := aProgram.
    environment := aProgram environment.
]

StaticCompiler compilePiece: aDefinition
[
    piece := CFunction withName: (environment uniqueName: 'piece') symbol: nil arity: 0.
    aDefinition expression isEntryDefinition
	ifTrue:  [self compileEntry: aDefinition expression]
	ifFalse: [((Block new add: (aDefinition expression translate: self); yourself) dropped) emitC: piece].
    ^StaticPiece withFunction: piece definition: aDefinition
]

Object	   isEntryDefinition	[ ^false ]
Expression isEntryDefinition	[ ^self notEmpty and: [self first == #entry] ]

Object	   isLambda		[ ^false ]
Expression isLambda		[ ^self notEmpty and: [self first == #lambda] ]

"Each function has its own compiler."

StaticCompiler compileLambda: form as: aFunction
[
    | inner |
    inner := StaticCompiler for: program.
    inner compileBody: form as: aFunction piece: piece.
    ^aFunction
]

StaticCompiler compileBody: form as: aFunction piece: aPiece
[
    | block |
    form size >= 3 ifFalse: [self errorSyntax: form].
    piece := aPiece.
    block := Block new.
    self beginScope.
    form second do: [:param |
	param isSymbol ifFalse: [self errorSyntax: form second].
	(PARAMI4 new arg: (self defineParameter: param)) emitC: aFunction].
    form from: 2 to: form size - 2 do: [:expr | block add: (expr translate: self) dropped].
    block add: (form last translate: self).
    self endScope.
    block isVoid
	ifTrue:  [block emitC: aFunction]
	ifFalse: [(RETI4 new lhs: block) emitC: aFunction].
]

"(entry name (lambda ...)) is a function.  (entry name 1 foo ...) is an array of words.  (entry name
 ''abc'') is an array of characters.  In static code the value of the name is the address."

StaticCompiler compileEntry: form
[
    | name place function |
    (form size > 2 and: [(name := form second) isSymbol]) ifFalse: [self errorSyntax: form].
    (environment at: name ifAbsent: []) ifTrue: [self error: 'already defined: ', name].
    (form size == 3 and: [form third isLambda])
	ifTrue:
	   [function := program newEntry: name arity: form third second size.
	    environment at: name put: (StaticEntry withName: name value: StaticFunction arg: function).
	    ^self compileLambda: form third as: function].
    place := environment uniqueName: 'x_', name cIdentifier.
    (form size == 3 and: [form third isString])
	ifTrue:  [program entries addLast: 'char ', place, '[] SYMBOL(', name cString, ')= ', form third cString, ';']
	ifFalse: [self compileTable: form name: name place: place].
    environment at: name put: (StaticEntry withName: name value: StaticValue arg: '(word)', place).
]

"The C compiler initialises the constants, and the piece initialises the other words."

StaticCompiler compileTable: form name: name place: place
[
    | table index |
    index := 0.
    table := WriteStream on: (String new: 64).
    table nextPutAll: 'word '; nextPutAll: place; nextPut: $[; print: form size - 2; nextPutAll: '] SYMBOL('; nextPutAll: name cString; nextPutAll: ')= { '.
    form from: 2 to: form size - 1 do: [:expr |
	| insn |
	insn := expr translate: self.
	insn isStaticConstant
	    ifTrue:  [table nextPutAll: (insn emitC: piece)]
	    ifFalse: [table nextPut: $0.
		      piece statement: place, '[', index printString, ']= ', (insn valueC: piece)].
	table nextPutAll: ', '.
	index := index + 1].
    table nextPutAll: '};'.
    program entries addLast: table contents.
    piece statement: 'jolt_roots(', place, ', sizeof(', place, '))'.
]

Instruction    isStaticConstant	[ ^false ]
CNSTI4	       isStaticConstant	[ ^true ]
StaticValue    isStaticConstant	[ ^arg beginsWith: '(word)' ]
StaticFunction isStaticConstant	[ ^true ]

"---------------- translation that is different for static code"

StaticCompiler load: address	[ ^LoadWord new lhs: address ]
StaticCompiler store		[ ^StoreWord ]
StaticCompiler defineVariable: name from: form
[
    | var value |
    form size <= 3 ifFalse: [self errorSyntax: form].
    var := (environment lookupDefined: name) ifNil: [environment defineVariable: name].
    (form size == 3 and: [form third isLambda]) ifTrue: [definedName := name].
    value := form size == 3
	ifTrue:  [form third translate: self]
	ifFalse: [CNSTI4 new arg: nil].
    ^self store new lhs: value; rhs: (var translateLvalue: self)
]

StaticCompiler xLambda: form
[
    | name |
    form size >= 3 ifFalse: [self errorSyntax: form].
    name := definedName ifTrue: ['f_', definedName cIdentifier] ifFalse: ['f'].
    definedName := nil.
    ^StaticFunction new arg: (self compileLambda: form as: (program newFunction: name arity: form second size))
]

"A syntax function works in the compiler.  It is not a part of the program."

StaticCompiler xSyntax: form	[ super xSyntax: form.  ^NOP new ]
StaticCompiler xActive: form	[ super xActive: form.  ^NOP new ]

StaticCompiler xExtern: form
[
    | name |
    (form size == 2 and: [(name := form second) isSymbol]) ifFalse: [self errorSyntax: form].
    ^Expression with: #define with: name with:
	(Expression with: #_dlsym with: #_RTLD_DEFAULT with: name asString)
]

"The C compiler knows the size of a word."

StaticCompiler wordOffset: index
[
    ^MULI4 new
	lhs: (StaticValue new arg: '(word)sizeof(word)');
	rhs: (index translate: self)
]

StaticCompiler xLong: expr
[
    expr size == 3 ifFalse: [^super xLong: expr].
    ^self load: (ADDI4 new
		    lhs: (expr second translate: self);
		    rhs: (self wordOffset: expr third))
]

StaticCompiler xSetLong: expr
[
    expr size == 4 ifFalse: [^super xSetLong: expr].
    ^self store new
	lhs: (expr fourth translate: self);
	rhs: (ADDI4 new
		lhs: (expr second translate: self);
		rhs: (self wordOffset: expr third))
]

StaticCompiler translateString: aString
[
    ^StaticValue new arg: '(word)', (program addString: aString)
]

StaticCompiler translateFloat: aFloat	[ ^self literal: aFloat ]

StaticCompiler xQuote: expr
[
    expr size == 2 ifFalse: [self errorArgumentCount: expr].
    ^self literal: expr second
]

"nil, small integers and symbols need no place of their own"

StaticCompiler literal: anObject
[
    | place |
    anObject		     ifNil:  [^StaticValue new arg: '0L'].
    anObject isSmallInteger  ifTrue: [^StaticValue new arg: (anObject cLiteral: program)].
    anObject isSymbol	     ifTrue: [^self load: (StaticAddress new arg: (program addSymbol: anObject))].
    place := program environment newPlace: 'literal'.
    program literal: anObject at: place in: piece.
    ^self load: (StaticAddress new arg: place)
]
