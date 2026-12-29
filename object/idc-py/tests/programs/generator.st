"Language features that the sources of idc1 do not use, and that affect the C code."

{ import: st80 }
T : Object ( x )
T v: a ... [ | s y | s := a. [y := ...] whileTrue: [s := s + y]. ^s ]
T u: a ... [ ^[:b | b] value: ... ]
U : T ()
U v: a ... [ ^super v: a : ... : ... : 3 ]
U w [ ^super v: 1 : 2 : 3 : 4 : 5 : 6 : 7 : 8 : 9 : 10 : 11 : 12 ]
U + a [ ^self v: a : 1 ]
_closure data [ ^data ]
T c [ ^_closure data ]
_closure _c [ ^_closure ]
T fl [ x := 3.25. ^#(1 -2 3000000000 $a 'q"\\' #{1 4294967295} #[1 255] (a b: + 2.5)) ]
T ar: a [ ^((((a + 1) - 2) * 3) // 4) \\ 5 ]
T bi: a [ ^((((a bitAnd: 7) bitOr: 8) bitXor: 3) << 2) >> 1 ]
T sh: a [ ^(a bitShift: 2) + (3 << a) + (a >> 2) + (2 bitShift: a) ]
T bl: a [ a do: [:e | [:f | e = f ifTrue: [^x := e]] value: a; value: 2]. ^nil ]
[ | t | t := U new. (t v: 1 : 2) println. t w println. (t + 4) println. t fl println. (t ar: 77) println. (t bi: 77) println. (t sh: 5) println. (t bl: #(1 2 3)) println. ]
