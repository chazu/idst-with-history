"This works also in a program that has no collector."

{ import: st80 }
{ import: WeakArray }

[
  | weak |
  weak := WeakArray new: 4.
  weak at: 1 put: 1; at: 3 put: 'x'; at: 3 put: 'c'; at: 4 put: 'd'.
  1 to: 4 do: [:i | (weak at: i) println].
]
