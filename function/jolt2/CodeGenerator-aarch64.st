" CodeGenerator-aarch64.st -- translate abstract Instructions to 64-bit ARM machine instructions

  Copyright (c) 2006, 2007 Ian Piumarta
  All rights reserved.

  Permission is hereby granted, free of charge, to any person obtaining a
  copy of this software and associated documentation files (the 'Software'),
  to deal in the Software without restriction, including without limitation
  the rights to use, copy, modify, merge, publish, distribute, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, provided that the above copyright notice(s) and this
  permission notice appear in all copies of the Software and that both the
  above copyright notice(s) and this permission notice appear in supporting
  documentation.

  THE SOFTWARE IS PROVIDED 'AS IS'.  USE ENTIRELY AT YOUR OWN RISK.
"

{ import: Objects }
{ import: Expression }
{ import: Resource }
{ import: Instruction }
{ import: CompilerOptions }
{ import: CodeGenerator }
{ import: CodeMemory }

{ include "asm-aarch64.h" }

"
  Values are in x9-x15 (a call destroys them) and x19-x28 (saved by the
  callee).  They are never in the argument registers x0-x7.  Therefore the
  moves to the argument registers cannot destroy a value.

  x16 is a scratch register.  x18 is not used: Apple reserves it.
"

ARM64CodeGenerator : CodeGenerator ( argumentRegisters x0 fp sp scratch localsSize )

ARM64CodeGenerator wordSize	[ ^8 ]

ARM64CodeGenerator new
[
    self := super new.
    argumentRegisters := OrderedCollection new.
     0 to:  7 do: [:i | argumentRegisters addLast: (self registerNumber: i)].
     9 to: 15 do: [:i | ccrs add: (self registerNumber: i)].
    19 to: 28 do: [:i | csrs add: (self registerNumber: i)].
    x0      := argumentRegisters first.
    scratch := self registerNumber: 16.
    fp      := self registerNumber: 29.
    sp      := Register withClass: P4 name: 'sp' encoding: 31.
]

ARM64CodeGenerator registerNumber: i	[ ^Register withClass: I4 name: 'x' , i printString encoding: i ]

ARM64CodeGenerator x0		[ ^x0 ]
ARM64CodeGenerator fp		[ ^fp ]
ARM64CodeGenerator scratch	[ ^scratch ]

ARM64CodeGenerator clobberRegisters: insn	[ insn clobberARM64: self ]

Instruction clobberARM64: gen	[]
Call	    clobberARM64: gen	[ gen clobberCall: self ]

ARM64CodeGenerator clobberCall: insn	[ ccrs do: [:ccr | self clobberRegister: ccr] ]

"finaliseFrame sets the offsets"

ARM64CodeGenerator allocateParam: insn
[
    ^(params add: (Temporary withBase: sp offset: 0)) allocate
]

ARM64CodeGenerator allocateSpill: insn
[
    spills do: [:temp | temp live ifFalse: [^temp allocate]].
    ^(spills add: (Temporary withBase: sp offset: 0)) allocate
]

ARM64CodeGenerator allocateTemp: insn
[
    temps do: [:temp | temp live ifFalse: [^temp allocate]].
    ^(temps add: (Temporary withBase: sp offset: 0)) allocate
]

"
  | in args 8...	  |
  |-----------------------| <- FP + 16
  | saved FP, LR	  | <- FP
  | saved x19-x28	  |
  | in args 0-7		  |
  | temps, spills	  |
  | out args 8...	  | <- SP
"

ARM64CodeGenerator finaliseFrame
[
    | offset |
    offset := parametersSize.
    spills do: [:temp | temp offset: offset.  offset := offset + 8].
    temps  do: [:temp | temp offset: offset.  offset := offset + 8].
    params doWithIndex: [:param :index |
	index < 8
	    ifTrue:  [param offset: offset.  offset := offset + 8]
	    ifFalse: [param base: fp; offset: index - 8 * 8 + 16]].
    localsSize := offset.
    csrs do: [:reg | reg used ifTrue: [offset := offset + 8]].
    frameSize := offset + 15 // 16 * 16.
]

ARM64CodeGenerator emitPrologue
[
    self enter.
    frameSize == 0 ifFalse: [self addR: sp R: sp I_: (0 - frameSize) _integerValue].
    self saveRegisters: [:reg :offset | self strR: reg Mb: sp d: offset].
    params doWithIndex: [:param :index |
	index < 8 ifTrue: [self strR: (argumentRegisters at: index) Mb: param base d: param offset]].
]

ARM64CodeGenerator emitEpilogue
[
    self saveRegisters: [:reg :offset | self ldrR: reg Mb: sp d: offset].
    self leave.
]

ARM64CodeGenerator saveRegisters: aBlock
[
    | offset |
    offset := localsSize.
    csrs do: [:reg | reg used ifTrue: [aBlock value: reg value: offset.  offset := offset + 8]].
]

ARM64CodeGenerator noteCall: call
[
    parametersSize := parametersSize max: call arity - 8 * 8.
]

ARM64CodeGenerator calli4: call
[
    | func |
    call arity - 1 downTo: 0 do: [:index | self emit: call argumentAt: index].
    (func := call function) reload: self.
    self blrR: func output.
    self movR: call output R: x0.
]

ARM64CodeGenerator emit: call argumentAt: index
[
    | insn |
    (insn := call argumentAt: index) reload: self.
    index < 8
	ifTrue:  [self movR: (argumentRegisters at: index) R: insn output]
	ifFalse: [self strR: insn output Mb: sp d: index - 8 * 8]
]

ARM64CodeGenerator spilli4:  reg to:   tmp	[ self strR: reg Mb: tmp base d: tmp offset ]
ARM64CodeGenerator reloadi4: reg from: tmp	[ self ldrR: reg Mb: tmp base d: tmp offset ]

"----------------------------------------------------------------"

StaticARM64CodeGenerator : ARM64CodeGenerator ()

StaticARM64CodeGenerator print: op				[ StdOut tab; nextPutAll: op; tab ]
StaticARM64CodeGenerator print: op with: a			[ self print: op.  StdOut print: a; cr ]
StaticARM64CodeGenerator print: op with: a with: b		[ self print: op.  StdOut print: a; nextPutAll: ', '; nextPutAll: b printName; cr ]
StaticARM64CodeGenerator print: op with: a with: b with: c	[ self print: op.  StdOut print: a; nextPutAll: ', '; print: b; nextPutAll: ', '; print: c; cr ]
StaticARM64CodeGenerator print: op with: a with: b with: c with: d
[
    self print: op.
    StdOut print: a; nextPutAll: ', '; print: b; nextPutAll: ', '; print: c; nextPutAll: ', '; print: d; cr.
]
StaticARM64CodeGenerator print: op with: a immediate_: _i	[ self print: op.  StdOut print: a; nextPutAll: ', #'; print: (Integer value_: _i); cr ]
StaticARM64CodeGenerator print: op with: a with: b immediate_: _i
[
    self print: op.
    StdOut print: a; nextPutAll: ', '; print: b; nextPutAll: ', #'; print: (Integer value_: _i); cr.
]
StaticARM64CodeGenerator print: op with: a literal_: _i		[ self print: op.  StdOut print: a; nextPutAll: ', ='; print: (Integer value_: _i); cr ]
StaticARM64CodeGenerator print: op label: l			[ self print: op.  StdOut nextPut: $L; print: l ordinal; cr ]
StaticARM64CodeGenerator print: op with: a label: l		[ self print: op.  StdOut print: a; nextPutAll: ', L'; print: l ordinal; cr ]
StaticARM64CodeGenerator print: op with: a base: b offset: d	[ self print: op.  StdOut print: a.  self printBase: b offset: d ]
StaticARM64CodeGenerator print: op withWord: a base: b offset: d
[
    self print: op.
    StdOut nextPut: $w; print: a encoding.
    self printBase: b offset: d.
]
StaticARM64CodeGenerator printBase: b offset: d			[ StdOut nextPutAll: ', ['; print: b; nextPutAll: ', #'; print: d; nextPut: $]; cr ]

Register printName	[ ^name ]
Symbol   printName	[ ^self asString ]

StaticARM64CodeGenerator define: l	[ StdOut nextPut: $L; print: l ordinal; nextPut: $:; cr ]

StaticARM64CodeGenerator addR: d R: a R: b        [ self print: 'add' with: d with: a with: b ]
StaticARM64CodeGenerator andR: d R: a R: b        [ self print: 'and' with: d with: a with: b ]
StaticARM64CodeGenerator asrR: d R: a R: b        [ self print: 'asr' with: d with: a with: b ]
StaticARM64CodeGenerator eorR: d R: a R: b        [ self print: 'eor' with: d with: a with: b ]
StaticARM64CodeGenerator lslR: d R: a R: b        [ self print: 'lsl' with: d with: a with: b ]
StaticARM64CodeGenerator lsrR: d R: a R: b        [ self print: 'lsr' with: d with: a with: b ]
StaticARM64CodeGenerator mulR: d R: a R: b        [ self print: 'mul' with: d with: a with: b ]
StaticARM64CodeGenerator orrR: d R: a R: b        [ self print: 'orr' with: d with: a with: b ]
StaticARM64CodeGenerator sdivR: d R: a R: b       [ self print: 'sdiv' with: d with: a with: b ]
StaticARM64CodeGenerator subR: d R: a R: b        [ self print: 'sub' with: d with: a with: b ]
StaticARM64CodeGenerator addR: d R: s I_: _i      [ self print: 'add' with: d with: s immediate_: _i ]
StaticARM64CodeGenerator msubR: d R: n R: m R: a  [ self print: 'msub' with: d with: n with: m with: a ]
StaticARM64CodeGenerator cmpR: a R: b             [ self print: 'cmp' with: a with: b ]
StaticARM64CodeGenerator cmpZeroR: a              [ self print: 'cmp' with: a immediate_: 0 _integerValue ]
StaticARM64CodeGenerator cseteqR: d               [ self print: 'cset' with: d with: 'eq' asSymbol ]
StaticARM64CodeGenerator csetneR: d               [ self print: 'cset' with: d with: 'ne' asSymbol ]
StaticARM64CodeGenerator csetltR: d               [ self print: 'cset' with: d with: 'lt' asSymbol ]
StaticARM64CodeGenerator csetleR: d               [ self print: 'cset' with: d with: 'le' asSymbol ]
StaticARM64CodeGenerator csetgtR: d               [ self print: 'cset' with: d with: 'gt' asSymbol ]
StaticARM64CodeGenerator csetgeR: d               [ self print: 'cset' with: d with: 'ge' asSymbol ]
StaticARM64CodeGenerator mvnR: d R: s             [ self print: 'mvn' with: d with: s ]
StaticARM64CodeGenerator negR: d R: s             [ self print: 'neg' with: d with: s ]
StaticARM64CodeGenerator movR: d R: s             [ d == s ifFalse: [self print: 'mov' with: d with: s] ]
StaticARM64CodeGenerator movR: d I_: _i           [ self print: 'ldr' with: d literal_: _i ]
StaticARM64CodeGenerator movR: d L: l             [ self print: 'adr' with: d label: l ]
StaticARM64CodeGenerator bL: l                    [ self print: 'b' label: l ]
StaticARM64CodeGenerator cbzR: r L: l             [ self print: 'cbz' with: r label: l ]
StaticARM64CodeGenerator cbnzR: r L: l            [ self print: 'cbnz' with: r label: l ]
StaticARM64CodeGenerator brR: r                   [ self print: 'br' with: r ]
StaticARM64CodeGenerator blrR: r                  [ self print: 'blr' with: r ]
StaticARM64CodeGenerator ldrR: r Mb: b d: d       [ self print: 'ldr' with: r base: b offset: d ]
StaticARM64CodeGenerator ldrswR: r Mb: b d: d     [ self print: 'ldrsw' with: r base: b offset: d ]
StaticARM64CodeGenerator ldrshR: r Mb: b d: d     [ self print: 'ldrsh' with: r base: b offset: d ]
StaticARM64CodeGenerator ldrsbR: r Mb: b d: d     [ self print: 'ldrsb' with: r base: b offset: d ]
StaticARM64CodeGenerator strR: r Mb: b d: d       [ self print: 'str' with: r base: b offset: d ]
StaticARM64CodeGenerator strwR: r Mb: b d: d      [ self print: 'str' withWord: r base: b offset: d ]
StaticARM64CodeGenerator strhR: r Mb: b d: d      [ self print: 'strh' withWord: r base: b offset: d ]
StaticARM64CodeGenerator strbR: r Mb: b d: d      [ self print: 'strb' withWord: r base: b offset: d ]
StaticARM64CodeGenerator enter                    [ StdOut nextPutAll: '	stp	x29, x30, [sp, #-16]!\n	mov	x29, sp\n' ]
StaticARM64CodeGenerator leave                    [ StdOut nextPutAll: '	mov	sp, x29\n	ldp	x29, x30, [sp], #16\n	ret\n' ]

"----------------------------------------------------------------"

DynamicARM64CodeGenerator : ARM64CodeGenerator ()

DynamicARM64CodeGenerator asmPass	{ _return (oop)(((long)asm_pass << 1) | 1); }
DynamicARM64CodeGenerator _asmPC	{ _return (oop)asm_pc; }

DynamicARM64CodeGenerator define: l
[
    self asmPass == 0
	ifTrue:  [l address_: self _asmPC]
	ifFalse: [l phaseCheck_: self _asmPC]
]

DynamicARM64CodeGenerator _
{
#   undef _P
#   undef _I
#   undef _R
#   undef _A
#   define _P(v)	((long)v__##v)
#   define _I(v)	((long)v_##v >> 1)
#   define _R(v)	((long)(((struct t_Register *)(v_##v))->v__encoding))
#   define _A(v)	((uintptr_t)(((struct t_Label *)(v_##v))->v__address))
}

DynamicARM64CodeGenerator addR: d R: a R: b        { ADDrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator andR: d R: a R: b        { ANDrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator asrR: d R: a R: b        { ASRrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator eorR: d R: a R: b        { EORrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator lslR: d R: a R: b        { LSLrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator lsrR: d R: a R: b        { LSRrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator mulR: d R: a R: b        { MULrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator orrR: d R: a R: b        { ORRrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator sdivR: d R: a R: b       { SDIVrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator subR: d R: a R: b        { SUBrrr(_R(d), _R(a), _R(b)); }
DynamicARM64CodeGenerator addR: d R: s I_: _i      { ADDrri(_R(d), _R(s), _P(i)); }
DynamicARM64CodeGenerator msubR: d R: n R: m R: a  { MSUBrrrr(_R(d), _R(n), _R(m), _R(a)); }
DynamicARM64CodeGenerator cmpR: a R: b             { CMPrr(_R(a), _R(b)); }
DynamicARM64CodeGenerator cmpZeroR: a              { CMPri0(_R(a)); }
DynamicARM64CodeGenerator cseteqR: d               { CSETr(_R(d), EQ); }
DynamicARM64CodeGenerator csetneR: d               { CSETr(_R(d), NE); }
DynamicARM64CodeGenerator csetltR: d               { CSETr(_R(d), LT); }
DynamicARM64CodeGenerator csetleR: d               { CSETr(_R(d), LE); }
DynamicARM64CodeGenerator csetgtR: d               { CSETr(_R(d), GT); }
DynamicARM64CodeGenerator csetgeR: d               { CSETr(_R(d), GE); }
DynamicARM64CodeGenerator mvnR: d R: s             { MVNrr(_R(d), _R(s)); }
DynamicARM64CodeGenerator negR: d R: s             { NEGrr(_R(d), _R(s)); }
DynamicARM64CodeGenerator movR: d R: s             { if (_R(d) != _R(s)) MOVrr(_R(d), _R(s)); }
DynamicARM64CodeGenerator movR: d I_: _i           { MOVri(_R(d), _P(i)); }
DynamicARM64CodeGenerator movR: d L: l             { MOVrp(_R(d), _A(l)); }
DynamicARM64CodeGenerator bL: l                    { Bl(_A(l)); }
DynamicARM64CodeGenerator cbzR: r L: l             { CBZrl(_R(r), _A(l)); }
DynamicARM64CodeGenerator cbnzR: r L: l            { CBNZrl(_R(r), _A(l)); }
DynamicARM64CodeGenerator brR: r                   { BRr(_R(r)); }
DynamicARM64CodeGenerator blrR: r                  { BLRr(_R(r)); }
DynamicARM64CodeGenerator ldrR: r Mb: b d: d       { LDRrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator ldrswR: r Mb: b d: d     { LDRSWrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator ldrshR: r Mb: b d: d     { LDRSHrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator ldrsbR: r Mb: b d: d     { LDRSBrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator strR: r Mb: b d: d       { STRrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator strwR: r Mb: b d: d      { STRWrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator strhR: r Mb: b d: d      { STRHrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator strbR: r Mb: b d: d      { STRBrm(_R(r), _R(b), _I(d)); }
DynamicARM64CodeGenerator enter                    { asmEnter(); }
DynamicARM64CodeGenerator leave                    { asmLeave(); }

"----------------------------------------------------------------"

CodeGenerator versionString	[ ^self default versionString ]

CodeGenerator default		[ ^ARM64CodeGenerator ]

ARM64CodeGenerator static	[ ^StaticARM64CodeGenerator ]
ARM64CodeGenerator dynamic	[ ^DynamicARM64CodeGenerator ]

ARM64CodeGenerator versionString
[
    ^'ARM64 1.0'
]

"----------------------------------------------------------------"

CodeGenerator		  isStatic	[ ^false ]
StaticARM64CodeGenerator  isStatic	[ ^true ]

CodeGenerator		  isDynamic	[ ^false ]
DynamicARM64CodeGenerator isDynamic	[ ^true ]

StaticARM64CodeGenerator defineVariable: name
[
    StdOut nextPutAll: '	.data\n'.
    StdOut nextPutAll: name; nextPutAll: ':	.quad	_'; nextPutAll: name; cr.
    StdOut nextPutAll: '	.text\n'.
]

DynamicARM64CodeGenerator defineVariable: name
[
]

"----------------------------------------------------------------"

{ import: ReductionGrammar }

"The names of the instructions are those of the 32-bit machines, but a value
 has 64 bits.  Only the instructions that use memory have a size: indiri4 and
 asgni4 use 4 bytes, indiri8 and asgni8 use a word."

ARM64CodeGenerator offsetIsSmall: insn	{ _return ((unsigned long)((struct t_Leaf *)v_insn)->v_arg < 0x1000) ? v_insn : 0; }

ARM64Grammar := [
    ReductionGrammar new
	"-------------------------------- baseline --------------------------------"

	at: #VOID add: #REG			"discard";
	at: #VOID add: #(label		)	do: [:op :gen | gen define: op];
	at: #VOID add: #(enter		)	do: [:op :gen | gen emitPrologue];
	at: #VOID add: #(retv		)	do: [:op :gen | gen emitEpilogue];
	at: #VOID add: #(reti4 	 REG	)	do: [:op :gen | gen movR:    gen x0	 R: op lhs output;  emitEpilogue];
	at: #VOID add: #(drop  	 REG	)	do: [:op :gen | ];
	at: #VOID add: #(brz   	 REG	)	do: [:op :gen | gen cbzR:    op lhs output L: op destination];
	at: #VOID add: #(brnz  	 REG	)	do: [:op :gen | gen cbnzR:   op lhs output L: op destination];
	at: #VOID add: #(bri  	 REG	)	do: [:op :gen | gen brR:     op lhs output];
	at: #VOID add: #(bra		)	do: [:op :gen | gen bL:      op destination];
	at: #REG  add: #(cnsti4	 	)	do: [:op :gen | gen movR:    op output I_: op arg];
	at: #REG  add: #(cnstp4	 	)	do: [:op :gen | gen movR:    op output I_: op arg];
	at: #REG  add: #(parami4 	)	do: [:op :gen | ];
	at: #REG  add: #(addrfp4 	)	do: [:op :gen | gen movR:    op output	 R: gen fp];
	at: #REG  add: #(addrgp4 	)	do: [:op :gen | gen movR:    op output I_: op arg _address];
	at: #REG  add: #(addrjp4 	)	do: [:op :gen | gen movR:    op output	 L: op arg];
	at: #REG  add: #(addrlp4 	)	do: [:op :gen | gen addR:    op output	 R: op arg base I_: op arg offset _integerValue];
	at: #REG  add: #(indiri1 REG	)	do: [:op :gen | gen ldrsbR:  op output	Mb: op lhs output d: 0];
	at: #REG  add: #(indiri2 REG	)	do: [:op :gen | gen ldrshR:  op output	Mb: op lhs output d: 0];
	at: #REG  add: #(indiri4 REG	)	do: [:op :gen | gen ldrswR:  op output	Mb: op lhs output d: 0];
	at: #REG  add: #(indiri8 REG	)	do: [:op :gen | gen ldrR:    op output	Mb: op lhs output d: 0];
	at: #REG  add: #(noti4 	 REG	)	do: [:op :gen | gen cmpZeroR: op lhs output;  cseteqR: op output];
	at: #REG  add: #(comi4 	 REG	)	do: [:op :gen | gen mvnR:    op output	 R: op lhs output];
	at: #REG  add: #(negi4 	 REG	)	do: [:op :gen | gen negR:    op output	 R: op lhs output];
	at: #REG  add: #(calli4	 REG	)	do: [:op :gen | gen calli4:  op];
	at: #REG  add: #(asgni1  REG REG)	do: [:op :gen | gen strbR:   op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(asgni2  REG REG)	do: [:op :gen | gen strhR:   op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(asgni4  REG REG)	do: [:op :gen | gen strwR:   op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(asgni8  REG REG)	do: [:op :gen | gen strR:    op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(andi4   REG REG)	do: [:op :gen | gen andR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(ori4    REG REG)	do: [:op :gen | gen orrR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(xori4 	 REG REG)	do: [:op :gen | gen eorR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(addi4 	 REG REG)	do: [:op :gen | gen addR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(subi4 	 REG REG)	do: [:op :gen | gen subR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(muli4 	 REG REG)	do: [:op :gen | gen mulR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(divi4 	 REG REG)	do: [:op :gen | gen sdivR:   op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(modi4 	 REG REG)	do: [:op :gen | gen sdivR:   gen scratch R: op lhs output R: op rhs output;
								    msubR:   op output	 R: gen scratch	  R: op rhs output R: op lhs output];
	at: #REG  add: #(shli4 	 REG REG)	do: [:op :gen | gen lslR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shlu4 	 REG REG)	do: [:op :gen | gen lslR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shri4 	 REG REG)	do: [:op :gen | gen asrR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shru4 	 REG REG)	do: [:op :gen | gen lsrR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(lti4 	 REG REG)	do: [:op :gen | gen cmpR:    op lhs output R: op rhs output;  csetltR: op output];
	at: #REG  add: #(lei4 	 REG REG)	do: [:op :gen | gen cmpR:    op lhs output R: op rhs output;  csetleR: op output];
	at: #REG  add: #(eqi4 	 REG REG)	do: [:op :gen | gen cmpR:    op lhs output R: op rhs output;  cseteqR: op output];
	at: #REG  add: #(nei4 	 REG REG)	do: [:op :gen | gen cmpR:    op lhs output R: op rhs output;  csetneR: op output];
	at: #REG  add: #(gei4 	 REG REG)	do: [:op :gen | gen cmpR:    op lhs output R: op rhs output;  csetgeR: op output];
	at: #REG  add: #(gti4 	 REG REG)	do: [:op :gen | gen cmpR:    op lhs output R: op rhs output;  csetgtR: op output];

	"-------------------------------- optimisations --------------------------------"

	at: #REG  add: #(indiri8 (addrlp4))	do: [:op :gen | gen ldrR:    op output	Mb: op lhs arg base d: op lhs arg offset];
	at: #REG  add: #(addi4 REG (cnsti4))
		  if: [:op | ARM64CodeGenerator offsetIsSmall: op rhs]
						do: [:op :gen | gen addR:    op output	 R: op lhs output I_: op rhs arg];

	yourself
]

"----------------------------------------------------------------"

ARM64RegisterFilter    : RegisterAllocator ()
ARM64RegisterAllocator : RegisterAllocator ()

ARM64RegisterFilter    REG  :insn	[ ^true ]
ARM64RegisterAllocator REG  :insn	[ ^codeGenerator allocateRegister: insn ]

ARM64CodeGenerator grammar		[ ^ARM64Grammar ]
ARM64CodeGenerator registerFilter	[ ^ARM64RegisterFilter   "on: self"]
ARM64CodeGenerator registerAllocator	[ ^ARM64RegisterAllocator on: self ]

"----------------------------------------------------------------"

StaticARM64CodeGenerator generate: tree
[
    self finaliseFrame.
    tree generate: self.
    ^Array with: 0 with: 0
]

"The code goes to a buffer first.  See code-memory.h for the reason."

DynamicARM64CodeGenerator generate: tree
[
    | _entry _size |
    { asm_pass= 0;  asm_pc= 0; }.
    self finaliseFrame.
    tree generate: self.
    { v__size= (oop)asm_pc; }.
    CompilerOptions verboseExec ifTrue: [{ printf("code size %ld bytes\n", (long)v__size); }].
    _entry := CodeMemory allocate_: _size.
    {
	asm_pass= 2;
	asm_base= asm_pc= (uintptr_t)v__entry;
	asm_buffer= malloc((size_t)v__size);
	if (!asm_buffer) asmFail("no memory");
    }.
    self relocateLabels_: _entry.
    tree generate: self.
    CompilerOptions verboseExec ifTrue: [{ printf("code start %p\n", (void *)v__entry); }].
    CodeMemory write_: _entry from_: self _asmBuffer size_: _size.
    { free(asm_buffer); }.
    ^Array with: _entry with: _size.
]

DynamicARM64CodeGenerator _asmBuffer	{ _return (oop)asm_buffer; }
