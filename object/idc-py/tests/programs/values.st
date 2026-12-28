"Prints one line for each kind of value that a change of word size can break."

{ import: st80 }

Object v: a ... [ | s x | s := a. [x := ...] whileTrue: [s := s + x]. ^s ]

P : Object (a)
P a: x		[ a := x ]
P get		[ self := P new. a := 7. ^[a] ]
P firstOver2: c	[ c do: [:e | e > 2 ifTrue: [^e]]. ^nil ]

[
  | m |
  "limits of SmallInteger, and the way to large integers"
  SmallInteger maxVal println.
  SmallInteger minVal println.
  (SmallInteger maxVal + 1) println.
  (SmallInteger minVal - 1) println.
  (1073741824 - 1) isSmallInteger println.
  1073741824 isSmallInteger println.
  "products that overflow 32 bits"
  (65536 * 65536) println.
  (-65536 * 65536) println.
  (46341 * 46341) println.
  (32768 * 32768) println.
  (-32768 * 32768) println.
  (123456789012345678901234567890 * 987654321) println.
  m := 1. 1 to: 20 do: [:i | m := m * i]. m println.
  "shifts"
  (1 << 29) println.
  (1 << 30) println.
  (1 bitShift: 31) println.
  (1 bitShift: 40) println.
  (-1 bitShift: 30) println.
  (-1 bitShift: 31) println.
  (-8 bitShift: -1) println.
  (1000 >> 3) println.
  "bits of negative integers"
  (-5 bitAnd: 255) println.
  (-5 bitOr: 2) println.
  (-5 bitXor: 3) println.
  "raw values in constructors"
  3.5 println.
  #{1 2 3000000000 1073741823} println.
  #[1 2 255] println.
  #(1 $a 'b' (c 1.5) 1073741824) println.
  "extra arguments: more than the registers hold"
  (P new v: 1) println.
  (P new v: 1 : 2 : 3) println.
  (P new v: 1 : 2 : 3 : 4 : 5 : 6 : 7 : 8 : 9 : 10 : 11 : 12) println.
  (P new perform: #v: with: 1 with: 2 with: 3) println.
  "closures, state vectors and non-local return"
  (P new perform: #get) value println.
  (P new firstOver2: #(1 2 3 4)) println.
  (P new firstOver2: #(1 2)) println.
  ([:a :b :c :d :e | a + b + c + d + e] value: 1 value: 2 value: 3 value: 4 value: 5) println.
]
