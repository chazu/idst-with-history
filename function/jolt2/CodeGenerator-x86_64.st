" CodeGenerator-x86_64.st -- translate abstract Instructions to 64-bit x86 machine instructions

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

{ include "asm-x86_64.h" }

"
  Values are in r10, r11 (a call destroys them) and rbx, r12-r15 (saved by the
  callee).  They are never in the argument registers.  Therefore the moves to
  the argument registers cannot destroy a value.

  rax, rcx, and rdx are scratch registers: division, shifts, and comparisons
  need them.
"

Intel64CodeGenerator : CodeGenerator ( argumentRegisters rax rcx rdx fp sp localsSize )

Intel64CodeGenerator wordSize	[ ^8 ]

Intel64CodeGenerator new
[
    self := super new.
    rax := Register withClass: I4 name: '%rax' encoding: 0.
    rcx := Register withClass: I4 name: '%rcx' encoding: 1.
    rdx := Register withClass: I4 name: '%rdx' encoding: 2.
    sp  := Register withClass: P4 name: '%rsp' encoding: 4.
    fp  := Register withClass: P4 name: '%rbp' encoding: 5.
    argumentRegisters := OrderedCollection new.
    argumentRegisters
	addLast: (Register withClass: I4 name: '%rdi' encoding: 7);
	addLast: (Register withClass: I4 name: '%rsi' encoding: 6);
	addLast: rdx;
	addLast: rcx;
	addLast: (Register withClass: I4 name: '%r8' encoding: 8);
	addLast: (Register withClass: I4 name: '%r9' encoding: 9).
    10 to: 11 do: [:i | ccrs add: (self registerNumber: i)].
    csrs add: (Register withClass: I4 name: '%rbx' encoding: 3).
    12 to: 15 do: [:i | csrs add: (self registerNumber: i)].
]

Intel64CodeGenerator registerNumber: i	[ ^Register withClass: I4 name: '%r' , i printString encoding: i ]

Intel64CodeGenerator rax	[ ^rax ]
Intel64CodeGenerator fp		[ ^fp ]

Intel64CodeGenerator clobberRegisters: insn	[ insn clobberIntel64: self ]

Instruction clobberIntel64: gen	[]
Call	    clobberIntel64: gen	[ gen clobberCall: self ]

Intel64CodeGenerator clobberCall: insn	[ ccrs do: [:ccr | self clobberRegister: ccr] ]

"finaliseFrame sets the offsets"

Intel64CodeGenerator allocateParam: insn
[
    ^(params add: (Temporary withBase: sp offset: 0)) allocate
]

Intel64CodeGenerator allocateSpill: insn
[
    spills do: [:temp | temp live ifFalse: [^temp allocate]].
    ^(spills add: (Temporary withBase: sp offset: 0)) allocate
]

Intel64CodeGenerator allocateTemp: insn
[
    temps do: [:temp | temp live ifFalse: [^temp allocate]].
    ^(temps add: (Temporary withBase: sp offset: 0)) allocate
]

"
  | in args 6...	  |
  |-----------------------| <- FP + 16
  | saved FP, PC	  | <- FP
  | saved registers	  |
  | in args 0-5		  |
  | temps, spills	  |
  | out args 6...	  | <- SP
"

Intel64CodeGenerator finaliseFrame
[
    | offset |
    offset := parametersSize.
    spills do: [:temp | temp offset: offset.  offset := offset + 8].
    temps  do: [:temp | temp offset: offset.  offset := offset + 8].
    params doWithIndex: [:param :index |
	index < 6
	    ifTrue:  [param offset: offset.  offset := offset + 8]
	    ifFalse: [param base: fp; offset: index - 6 * 8 + 16]].
    localsSize := offset.
    csrs do: [:reg | reg used ifTrue: [offset := offset + 8]].
    frameSize := offset + 15 // 16 * 16.
]

Intel64CodeGenerator emitPrologue
[
    self enter.
    frameSize == 0 ifFalse: [self leaR: sp Mb: sp d: 0 - frameSize].
    self saveRegisters: [:reg :offset | self storeR: reg Mb: sp d: offset].
    params doWithIndex: [:param :index |
	index < 6 ifTrue: [self storeR: (argumentRegisters at: index) Mb: param base d: param offset]].
]

Intel64CodeGenerator emitEpilogue
[
    self saveRegisters: [:reg :offset | self loadR: reg Mb: sp d: offset].
    self leave.
]

Intel64CodeGenerator saveRegisters: aBlock
[
    | offset |
    offset := localsSize.
    csrs do: [:reg | reg used ifTrue: [aBlock value: reg value: offset.  offset := offset + 8]].
]

Intel64CodeGenerator noteCall: call
[
    parametersSize := parametersSize max: call arity - 6 * 8.
]

"A variadic function needs the number of its floating-point arguments in al."

Intel64CodeGenerator calli4: call
[
    | func |
    call arity - 1 downTo: 0 do: [:index | self emit: call argumentAt: index].
    (func := call function) reload: self.
    self movR: rax I_: 0 _integerValue; callR: func output; movR: call output R: rax.
]

Intel64CodeGenerator emit: call argumentAt: index
[
    | insn |
    (insn := call argumentAt: index) reload: self.
    index < 6
	ifTrue:  [self movR: (argumentRegisters at: index) R: insn output]
	ifFalse: [self storeR: insn output Mb: sp d: index - 6 * 8]
]

Intel64CodeGenerator spilli4:  reg to:   tmp	[ self storeR: reg Mb: tmp base d: tmp offset ]
Intel64CodeGenerator reloadi4: reg from: tmp	[ self loadR: reg Mb: tmp base d: tmp offset ]

"----------------------------------------------------------------"

"An instruction has two operands, and the result replaces the first one.  If the
 result has the register of the second operand, the operation uses rax."

Intel64CodeGenerator target: d operand: b	[ ^d encoding == b encoding ifTrue: [rax] ifFalse: [d] ]

Intel64CodeGenerator addR: d R: a R: b	[ | t | t := self target: d operand: b.  self movR: t R: a; addR: t R: b; movR: d R: t ]
Intel64CodeGenerator subR: d R: a R: b	[ | t | t := self target: d operand: b.  self movR: t R: a; subR: t R: b; movR: d R: t ]
Intel64CodeGenerator andR: d R: a R: b	[ | t | t := self target: d operand: b.  self movR: t R: a; andR: t R: b; movR: d R: t ]
Intel64CodeGenerator orR: d R: a R: b	[ | t | t := self target: d operand: b.  self movR: t R: a; orR: t R: b; movR: d R: t ]
Intel64CodeGenerator xorR: d R: a R: b	[ | t | t := self target: d operand: b.  self movR: t R: a; xorR: t R: b; movR: d R: t ]
Intel64CodeGenerator imulR: d R: a R: b	[ | t | t := self target: d operand: b.  self movR: t R: a; imulR: t R: b; movR: d R: t ]

Intel64CodeGenerator shlR: d R: a R: b	[ self movR: rcx R: b; movR: d R: a; shlR: d ]
Intel64CodeGenerator shrR: d R: a R: b	[ self movR: rcx R: b; movR: d R: a; shrR: d ]
Intel64CodeGenerator sarR: d R: a R: b	[ self movR: rcx R: b; movR: d R: a; sarR: d ]

Intel64CodeGenerator ltR: d R: a R: b	[ self cmpR: a R: b; setltR: d ]
Intel64CodeGenerator leR: d R: a R: b	[ self cmpR: a R: b; setleR: d ]
Intel64CodeGenerator eqR: d R: a R: b	[ self cmpR: a R: b; seteqR: d ]
Intel64CodeGenerator neR: d R: a R: b	[ self cmpR: a R: b; setneR: d ]
Intel64CodeGenerator geR: d R: a R: b	[ self cmpR: a R: b; setgeR: d ]
Intel64CodeGenerator gtR: d R: a R: b	[ self cmpR: a R: b; setgtR: d ]

Intel64CodeGenerator divR: d R: a R: b	[ self movR: rax R: a; cqo; idivR: b; movR: d R: rax ]
Intel64CodeGenerator modR: d R: a R: b	[ self movR: rax R: a; cqo; idivR: b; movR: d R: rdx ]
Intel64CodeGenerator notR: d R: a	[ self testR: a; seteqR: d ]
Intel64CodeGenerator comR: d R: a	[ self movR: d R: a; comR: d ]
Intel64CodeGenerator negR: d R: a	[ self movR: d R: a; negR: d ]

"----------------------------------------------------------------"

StaticIntel64CodeGenerator : Intel64CodeGenerator ()

StaticIntel64CodeGenerator print: op				[ StdOut tab; nextPutAll: op; tab ]
StaticIntel64CodeGenerator print: op with: a			[ self print: op.  StdOut print: a; cr ]
StaticIntel64CodeGenerator print: op indirect: a		[ self print: op.  StdOut nextPut: $*; print: a; cr ]
StaticIntel64CodeGenerator print: op from: s to: d		[ self print: op.  StdOut print: s; nextPutAll: ', '; print: d; cr ]
StaticIntel64CodeGenerator print: op set: d			[ self print: op.  StdOut nextPutAll: '%al\n	movzbq	%al, '; print: d; cr ]
StaticIntel64CodeGenerator print: op label: l			[ self print: op.  StdOut nextPut: $L; print: l ordinal; cr ]
StaticIntel64CodeGenerator print: op base: b offset: o to: d	[ self print: op.  StdOut print: o; nextPut: $(; print: b; nextPutAll: '), '; print: d; cr ]
StaticIntel64CodeGenerator print: op from: name base: b offset: o
[
    self print: op.
    StdOut nextPutAll: name; nextPutAll: ', '; print: o; nextPut: $(; print: b; nextPut: $); cr.
]

"the names of the low parts of rbx and r8-r15"

Register longName	[ ^self encoding == 3 ifTrue: ['%ebx'] ifFalse: [name , 'd'] ]
Register shortName	[ ^self encoding == 3 ifTrue: ['%bx' ] ifFalse: [name , 'w'] ]
Register byteName	[ ^self encoding == 3 ifTrue: ['%bl' ] ifFalse: [name , 'b'] ]

StaticIntel64CodeGenerator define: l	[ StdOut nextPut: $L; print: l ordinal; nextPut: $:; cr ]

StaticIntel64CodeGenerator addR: d R: s	[ self print: 'addq' from: s to: d ]
StaticIntel64CodeGenerator addR: d R: s I_: _i	[ self print: 'leaq' base: s offset: (Integer value_: _i) to: d ]
StaticIntel64CodeGenerator subR: d R: s	[ self print: 'subq' from: s to: d ]
StaticIntel64CodeGenerator andR: d R: s	[ self print: 'andq' from: s to: d ]
StaticIntel64CodeGenerator orR: d R: s	[ self print: 'orq' from: s to: d ]
StaticIntel64CodeGenerator xorR: d R: s	[ self print: 'xorq' from: s to: d ]
StaticIntel64CodeGenerator imulR: d R: s	[ self print: 'imulq' from: s to: d ]
StaticIntel64CodeGenerator shlR: d	[ self print: 'shlq'.  StdOut nextPutAll: '%cl, '; print: d; cr ]
StaticIntel64CodeGenerator shrR: d	[ self print: 'shrq'.  StdOut nextPutAll: '%cl, '; print: d; cr ]
StaticIntel64CodeGenerator sarR: d	[ self print: 'sarq'.  StdOut nextPutAll: '%cl, '; print: d; cr ]
StaticIntel64CodeGenerator comR: d	[ self print: 'notq' with: d ]
StaticIntel64CodeGenerator negR: d	[ self print: 'negq' with: d ]
StaticIntel64CodeGenerator idivR: s	[ self print: 'idivq' with: s ]
StaticIntel64CodeGenerator cqo	[ self print: 'cqto'.  StdOut cr ]
StaticIntel64CodeGenerator cmpR: a R: b	[ self print: 'cmpq' from: b to: a ]
StaticIntel64CodeGenerator testR: a	[ self print: 'testq' from: a to: a ]
StaticIntel64CodeGenerator seteqR: d	[ self print: 'sete' set: d ]
StaticIntel64CodeGenerator setneR: d	[ self print: 'setne' set: d ]
StaticIntel64CodeGenerator setltR: d	[ self print: 'setl' set: d ]
StaticIntel64CodeGenerator setleR: d	[ self print: 'setle' set: d ]
StaticIntel64CodeGenerator setgtR: d	[ self print: 'setg' set: d ]
StaticIntel64CodeGenerator setgeR: d	[ self print: 'setge' set: d ]
StaticIntel64CodeGenerator movR: d R: s	[ d encoding == s encoding ifFalse: [self print: 'movq' from: s to: d] ]
StaticIntel64CodeGenerator movR: d I_: _i	[ self print: 'movabsq'.  StdOut nextPut: $$; print: (Integer value_: _i); nextPutAll: ', '; print: d; cr ]
StaticIntel64CodeGenerator movR: d L: l	[ self print: 'leaq'.  StdOut nextPut: $L; print: l ordinal; nextPutAll: '(%rip), '; print: d; cr ]
StaticIntel64CodeGenerator jmpL: l	[ self print: 'jmp' label: l ]
StaticIntel64CodeGenerator jzL: l	[ self print: 'jz' label: l ]
StaticIntel64CodeGenerator jnzL: l	[ self print: 'jnz' label: l ]
StaticIntel64CodeGenerator jmpR: r	[ self print: 'jmp' indirect: r ]
StaticIntel64CodeGenerator callR: r	[ self print: 'call' indirect: r ]
StaticIntel64CodeGenerator leaR: r Mb: b d: d	[ self print: 'leaq' base: b offset: d to: r ]
StaticIntel64CodeGenerator loadR: r Mb: b d: d	[ self print: 'movq' base: b offset: d to: r ]
StaticIntel64CodeGenerator loadlR: r Mb: b d: d	[ self print: 'movslq' base: b offset: d to: r ]
StaticIntel64CodeGenerator loadwR: r Mb: b d: d	[ self print: 'movswq' base: b offset: d to: r ]
StaticIntel64CodeGenerator loadbR: r Mb: b d: d	[ self print: 'movsbq' base: b offset: d to: r ]
StaticIntel64CodeGenerator storeR: r Mb: b d: d	[ self print: 'movq' from: r printString base: b offset: d ]
StaticIntel64CodeGenerator storelR: r Mb: b d: d	[ self print: 'movl' from: r longName base: b offset: d ]
StaticIntel64CodeGenerator storewR: r Mb: b d: d	[ self print: 'movw' from: r shortName base: b offset: d ]
StaticIntel64CodeGenerator storebR: r Mb: b d: d	[ self print: 'movb' from: r byteName base: b offset: d ]
StaticIntel64CodeGenerator enter	[ StdOut nextPutAll: '	pushq	%rbp\n	movq	%rsp, %rbp\n' ]
StaticIntel64CodeGenerator leave	[ StdOut nextPutAll: '	leave\n	ret\n' ]

"----------------------------------------------------------------"

DynamicIntel64CodeGenerator : Intel64CodeGenerator ()

DynamicIntel64CodeGenerator asmPass	{ _return (oop)(((long)asm_pass << 1) | 1); }
DynamicIntel64CodeGenerator _asmPC	{ _return (oop)asm_pc; }

DynamicIntel64CodeGenerator define: l
[
    self asmPass == 0
	ifTrue:  [l address_: self _asmPC]
	ifFalse: [l phaseCheck_: self _asmPC]
]

DynamicIntel64CodeGenerator _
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

DynamicIntel64CodeGenerator addR: d R: s	{ ADDrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator addR: d R: s I_: _i	{ LEArm(_R(d), _R(s), _P(i)); }
DynamicIntel64CodeGenerator subR: d R: s	{ SUBrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator andR: d R: s	{ ANDrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator orR: d R: s	{ ORrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator xorR: d R: s	{ XORrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator imulR: d R: s	{ IMULrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator shlR: d	{ SHLr(_R(d)); }
DynamicIntel64CodeGenerator shrR: d	{ SHRr(_R(d)); }
DynamicIntel64CodeGenerator sarR: d	{ SARr(_R(d)); }
DynamicIntel64CodeGenerator comR: d	{ NOTr(_R(d)); }
DynamicIntel64CodeGenerator negR: d	{ NEGr(_R(d)); }
DynamicIntel64CodeGenerator idivR: s	{ IDIVr(_R(s)); }
DynamicIntel64CodeGenerator cqo	{ CQO(); }
DynamicIntel64CodeGenerator cmpR: a R: b	{ CMPrr(_R(a), _R(b)); }
DynamicIntel64CodeGenerator testR: a	{ TESTrr(_R(a), _R(a)); }
DynamicIntel64CodeGenerator seteqR: d	{ SETr(_R(d), EQ); }
DynamicIntel64CodeGenerator setneR: d	{ SETr(_R(d), NE); }
DynamicIntel64CodeGenerator setltR: d	{ SETr(_R(d), LT); }
DynamicIntel64CodeGenerator setleR: d	{ SETr(_R(d), LE); }
DynamicIntel64CodeGenerator setgtR: d	{ SETr(_R(d), GT); }
DynamicIntel64CodeGenerator setgeR: d	{ SETr(_R(d), GE); }
DynamicIntel64CodeGenerator movR: d R: s	{ if (_R(d) != _R(s)) MOVrr(_R(d), _R(s)); }
DynamicIntel64CodeGenerator movR: d I_: _i	{ MOVri(_R(d), (unsigned long)_P(i)); }
DynamicIntel64CodeGenerator movR: d L: l	{ LEArl(_R(d), _A(l)); }
DynamicIntel64CodeGenerator jmpL: l	{ JMPl(_A(l)); }
DynamicIntel64CodeGenerator jzL: l	{ Jl(EQ, _A(l)); }
DynamicIntel64CodeGenerator jnzL: l	{ Jl(NE, _A(l)); }
DynamicIntel64CodeGenerator jmpR: r	{ JMPr(_R(r)); }
DynamicIntel64CodeGenerator callR: r	{ CALLr(_R(r)); }
DynamicIntel64CodeGenerator leaR: r Mb: b d: d	{ LEArm(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator loadR: r Mb: b d: d	{ MOVrm(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator loadlR: r Mb: b d: d	{ MOVSLrm(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator loadwR: r Mb: b d: d	{ MOVSWrm(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator loadbR: r Mb: b d: d	{ MOVSBrm(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator storeR: r Mb: b d: d	{ MOVmr(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator storelR: r Mb: b d: d	{ MOVLmr(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator storewR: r Mb: b d: d	{ MOVWmr(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator storebR: r Mb: b d: d	{ MOVBmr(_R(r), _R(b), _I(d)); }
DynamicIntel64CodeGenerator enter	{ asmEnter(); }
DynamicIntel64CodeGenerator leave	{ asmLeave(); }

"----------------------------------------------------------------"

CodeGenerator versionString	[ ^self default versionString ]

CodeGenerator default		[ ^Intel64CodeGenerator ]

Intel64CodeGenerator static	[ ^StaticIntel64CodeGenerator ]
Intel64CodeGenerator dynamic	[ ^DynamicIntel64CodeGenerator ]

Intel64CodeGenerator versionString
[
    ^'Intel64 1.0'
]

"----------------------------------------------------------------"

CodeGenerator		  isStatic	[ ^false ]
StaticIntel64CodeGenerator  isStatic	[ ^true ]

CodeGenerator		  isDynamic	[ ^false ]
DynamicIntel64CodeGenerator isDynamic	[ ^true ]

StaticIntel64CodeGenerator defineVariable: name
[
    StdOut nextPutAll: '	.data\n'.
    StdOut nextPutAll: name; nextPutAll: ':	.quad	_'; nextPutAll: name; cr.
    StdOut nextPutAll: '	.text\n'.
]

DynamicIntel64CodeGenerator defineVariable: name
[
]

"----------------------------------------------------------------"

{ import: ReductionGrammar }

"The names of the instructions are those of the 32-bit machines, but a value
 has 64 bits.  Only the instructions that use memory have a size: indiri4 and
 asgni4 use 4 bytes, indiri8 and asgni8 use a word."

Intel64CodeGenerator offsetIsSmall: insn	{ _return ((long)((struct t_Leaf *)v_insn)->v_arg == (int)(long)((struct t_Leaf *)v_insn)->v_arg) ? v_insn : 0; }

Intel64Grammar := [
    ReductionGrammar new
	"-------------------------------- baseline --------------------------------"

	at: #VOID add: #REG			"discard";
	at: #VOID add: #(label		)	do: [:op :gen | gen define: op];
	at: #VOID add: #(enter		)	do: [:op :gen | gen emitPrologue];
	at: #VOID add: #(retv		)	do: [:op :gen | gen emitEpilogue];
	at: #VOID add: #(reti4 	 REG	)	do: [:op :gen | gen movR:    gen rax	 R: op lhs output;  emitEpilogue];
	at: #VOID add: #(drop  	 REG	)	do: [:op :gen | ];
	at: #VOID add: #(brz   	 REG	)	do: [:op :gen | gen testR:   op lhs output; jzL: op destination];
	at: #VOID add: #(brnz  	 REG	)	do: [:op :gen | gen testR:   op lhs output; jnzL: op destination];
	at: #VOID add: #(bri  	 REG	)	do: [:op :gen | gen jmpR:    op lhs output];
	at: #VOID add: #(bra		)	do: [:op :gen | gen jmpL:    op destination];
	at: #REG  add: #(cnsti4	 	)	do: [:op :gen | gen movR:    op output I_: op arg];
	at: #REG  add: #(cnstp4	 	)	do: [:op :gen | gen movR:    op output I_: op arg];
	at: #REG  add: #(parami4 	)	do: [:op :gen | ];
	at: #REG  add: #(addrfp4 	)	do: [:op :gen | gen movR:    op output	 R: gen fp];
	at: #REG  add: #(addrgp4 	)	do: [:op :gen | gen movR:    op output I_: op arg _address];
	at: #REG  add: #(addrjp4 	)	do: [:op :gen | gen movR:    op output	 L: op arg];
	at: #REG  add: #(addrlp4 	)	do: [:op :gen | gen leaR:    op output	Mb: op arg base d: op arg offset];
	at: #REG  add: #(indiri1 REG	)	do: [:op :gen | gen loadbR:  op output	Mb: op lhs output d: 0];
	at: #REG  add: #(indiri2 REG	)	do: [:op :gen | gen loadwR:  op output	Mb: op lhs output d: 0];
	at: #REG  add: #(indiri4 REG	)	do: [:op :gen | gen loadlR:  op output	Mb: op lhs output d: 0];
	at: #REG  add: #(indiri8 REG	)	do: [:op :gen | gen loadR:   op output	Mb: op lhs output d: 0];
	at: #REG  add: #(noti4 	 REG	)	do: [:op :gen | gen notR:    op output	 R: op lhs output];
	at: #REG  add: #(comi4 	 REG	)	do: [:op :gen | gen comR:    op output	 R: op lhs output];
	at: #REG  add: #(negi4 	 REG	)	do: [:op :gen | gen negR:    op output	 R: op lhs output];
	at: #REG  add: #(calli4	 REG	)	do: [:op :gen | gen calli4:  op];
	at: #REG  add: #(asgni1  REG REG)	do: [:op :gen | gen storebR: op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(asgni2  REG REG)	do: [:op :gen | gen storewR: op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(asgni4  REG REG)	do: [:op :gen | gen storelR: op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(asgni8  REG REG)	do: [:op :gen | gen storeR:  op lhs output Mb: op rhs output d: 0];
	at: #REG  add: #(andi4   REG REG)	do: [:op :gen | gen andR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(ori4    REG REG)	do: [:op :gen | gen orR:     op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(xori4 	 REG REG)	do: [:op :gen | gen xorR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(addi4 	 REG REG)	do: [:op :gen | gen addR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(subi4 	 REG REG)	do: [:op :gen | gen subR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(muli4 	 REG REG)	do: [:op :gen | gen imulR:   op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(divi4 	 REG REG)	do: [:op :gen | gen divR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(modi4 	 REG REG)	do: [:op :gen | gen modR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shli4 	 REG REG)	do: [:op :gen | gen shlR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shlu4 	 REG REG)	do: [:op :gen | gen shlR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shri4 	 REG REG)	do: [:op :gen | gen sarR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(shru4 	 REG REG)	do: [:op :gen | gen shrR:    op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(lti4 	 REG REG)	do: [:op :gen | gen ltR:     op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(lei4 	 REG REG)	do: [:op :gen | gen leR:     op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(eqi4 	 REG REG)	do: [:op :gen | gen eqR:     op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(nei4 	 REG REG)	do: [:op :gen | gen neR:     op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(gei4 	 REG REG)	do: [:op :gen | gen geR:     op output	 R: op lhs output R: op rhs output];
	at: #REG  add: #(gti4 	 REG REG)	do: [:op :gen | gen gtR:     op output	 R: op lhs output R: op rhs output];

	"-------------------------------- optimisations --------------------------------"

	at: #REG  add: #(indiri8 (addrlp4))	do: [:op :gen | gen loadR:   op output	Mb: op lhs arg base d: op lhs arg offset];
	at: #REG  add: #(addi4 REG (cnsti4))
		  if: [:op | Intel64CodeGenerator offsetIsSmall: op rhs]
						do: [:op :gen | gen addR:    op output	 R: op lhs output I_: op rhs arg];

	yourself
]

"----------------------------------------------------------------"

Intel64RegisterFilter    : RegisterAllocator ()
Intel64RegisterAllocator : RegisterAllocator ()

Intel64RegisterFilter    REG  :insn	[ ^true ]
Intel64RegisterAllocator REG  :insn	[ ^codeGenerator allocateRegister: insn ]

Intel64CodeGenerator grammar		[ ^Intel64Grammar ]
Intel64CodeGenerator registerFilter	[ ^Intel64RegisterFilter   "on: self"]
Intel64CodeGenerator registerAllocator	[ ^Intel64RegisterAllocator on: self ]

"----------------------------------------------------------------"

StaticIntel64CodeGenerator generate: tree
[
    self finaliseFrame.
    tree generate: self.
    ^Array with: 0 with: 0
]

"The code goes to a buffer first.  See code-memory.h for the reason."

DynamicIntel64CodeGenerator generate: tree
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

DynamicIntel64CodeGenerator _asmBuffer	{ _return (oop)asm_buffer; }
