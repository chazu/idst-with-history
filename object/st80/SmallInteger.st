" SmallInteger.st -- support for fixed integer arithmetic

  Copyright (c) 2005, 2006 Ian Piumarta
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

  Last edited: 2008-06-20 14:38:24 by piumarta on emilia.local
"

{ import: Integer }

SmallInteger : Integer ()				{ pragma: type integer SmallInteger }

[ SmallInteger    _beTagType ]

SmallInteger isSmallInteger	[ ^true ]
Object isSmallInteger		[ ^false ]

SmallInteger hash		[ ^self bitAnd: 0x00FFFFFF ]
SmallInteger identityHash	[ ^self bitAnd: 0x00FFFFFF ]

"A SmallInteger has one bit less than a pointer.  The compiler writes two macros at the start of
 each C file: _isSmall(N) is true if N fits, and _small(N) is the SmallInteger N.
 A sum or a difference of two SmallIntegers cannot overflow a long long."

SmallInteger maxVal	{ return _small( _smallLimit - 1); }
SmallInteger minVal	{ return _small(-_smallLimit); }

SmallInteger digitLength
{
    unsigned long n= (long)self < 0 ? -(unsigned long)((long)self >> 1) : (unsigned long)self >> 1;
    int length= 1;
    while (n >>= 8) ++length;
    return _small(length);
}

SmallInteger digitAt: index
{
    unsigned long n= (long)self < 0 ? -(unsigned long)((long)self >> 1) : (unsigned long)self >> 1;
    long i= (long)v_index >> 1;
    return (i < 1 || i > (long)sizeof(long)) ? _small(0) : _small(n >> ((i - 1) * 8) & 255);
}

SmallInteger + aNumber
[
    { if ((long)v_aNumber & 1) {
	long long n= (long long)((long)v_self >> 1) + ((long)v_aNumber >> 1);
	if (_isSmall(n)) return _small(n);
    } }.
    ^super + aNumber
]

SmallInteger - aNumber
[
    { if ((long)v_aNumber & 1) {
	long long n= (long long)((long)v_self >> 1) - ((long)v_aNumber >> 1);
	if (_isSmall(n)) return _small(n);
    } }.
    ^super - aNumber
]

SmallInteger * aNumber
[
    { if ((long)v_aNumber & 1) {
	long long n;
	if (!__builtin_mul_overflow((long)v_self >> 1, (long)v_aNumber >> 1, &n) && _isSmall(n)) return _small(n);
    } }.
    ^super * aNumber
]

SmallInteger / aNumber
[
    { if (((long)v_aNumber & 1) && ((long)v_aNumber != 1)) {
	long long l= (long)v_self >> 1, r= (long)v_aNumber >> 1, n= l / r;
	if (n * r == l && _isSmall(n)) return _small(n);
    } }.
    aNumber = 0 ifTrue: [^self errorDivisionByZero].
    ^aNumber isSmallInteger
	ifTrue:  [(Fraction numerator: self denominator: aNumber) reduced]
	ifFalse: [super / aNumber]
]

SmallInteger // aNumber
[
    { if (((long)v_aNumber & 1) && ((long)v_aNumber != 1)) {
        long long rcvr= (long)v_self >> 1, arg= (long)v_aNumber >> 1, result;
	if (rcvr > 0) {
	  if (arg > 0) {
	    result= rcvr / arg;
	  } else {
	    arg= 0 - arg;
	    result= 0 - ((rcvr + (arg - 1)) / arg);
	  }
	} else {
	  rcvr= 0 - rcvr;
	  if (arg > 0) {
	    result= 0 - ((rcvr + (arg - 1)) / arg);
	  } else {
	    arg= 0 - arg;
	    result= rcvr / arg;
	  }
	}
	if (_isSmall(result)) return _small(result);
    } }.
    ^super // aNumber
]

SmallInteger \\ aNumber
[
    { if (((long)v_aNumber & 1) && ((long)v_aNumber != 1)) {
	long rem= ((long)v_self >> 1) % ((long)v_aNumber >> 1);
	if ((long)v_aNumber < 0) {
	  if (rem > 0) rem += ((long)v_aNumber >> 1);
	} else {
	  if (rem < 0) rem += ((long)v_aNumber >> 1);
	}
	return _small(rem);
    } }.
    ^super \\ aNumber
]

SmallInteger quo: aNumber 
[
    {
      if (((long)v_aNumber & 1) && ((long)v_aNumber != 1))
        {
	  long long result= (long long)((long)v_self >> 1) / ((long)v_aNumber >> 1);
	  if (_isSmall(result)) return _small(result);
        }
    }.
    aNumber = 0 ifTrue: [self errorZeroDivide].
    (aNumber isSmallInteger) ifFalse: [^super quo: aNumber].
    (aNumber == -1 and: [self == self minVal]) ifTrue: [^self negated].
    ^self primitiveFailed
]

SmallInteger bitAnd: anInteger
[
    { if ((long)v_anInteger & 1) return (oop)((long)v_self & (long)v_anInteger); }.
    self >= 0 ifTrue: [^anInteger bitAnd: self].
    ^(self bitInvert bitOr: anInteger bitInvert) bitInvert
]

SmallInteger bitOr: anInteger
[
    { if ((long)v_anInteger & 1) return (oop)((long)v_self | (long)v_anInteger); }.
    self >= 0 ifTrue: [^anInteger bitOr: self].
    ^anInteger < 0
	ifTrue:  [(self bitInvert bitAnd: anInteger bitInvert) bitInvert]
	ifFalse: [(self bitInvert bitClear: anInteger) bitInvert]
]

SmallInteger bitXor: anInteger
[
    { if ((long)v_anInteger & 1) return (oop)(((long)v_self ^ (long)v_anInteger) | 1); }.
    self >= 0 ifTrue: [^anInteger bitXor: self].
    ^anInteger < 0
	ifTrue:  [self bitInvert bitXor: anInteger bitInvert]
	ifFalse: [(self bitInvert bitXor: anInteger) bitInvert]
]

SmallInteger bitShift: displacement
[
    displacement isSmallInteger ifFalse: [^self error: 'non-Integer displacement'].
    { long long l= (long)v_self >> 1, r= (long)v_displacement >> 1, n;
      if (r < 0) return _small(l >> (r < -63 ? 63 : -r));
      if (r <= 62 && !__builtin_mul_overflow(l, 1LL << r, &n) && _isSmall(n)) return _small(n);
    }.
    ^super bitShift: displacement
]

SmallInteger << displacement
[
    { if ((long)v_displacement & 1) {
	long long l= (long)v_self >> 1, r= (long)v_displacement >> 1, n;
	if (r >= 0 && r <= 62 && !__builtin_mul_overflow(l, 1LL << r, &n) && _isSmall(n)) return _small(n);
    } }.
    ^super << displacement
]

SmallInteger >> displacement
[
    { if ((long)v_displacement & 1) {
	long long l= (long)v_self >> 1, r= (long)v_displacement >> 1;
	if (r >= 0) return _small(l >> (r > 63 ? 63 : r));
    } }.
    ^super >> displacement
]

SmallInteger < aNumber
[
    { if ((long)v_aNumber & 1) return ((long)v_self < (long)v_aNumber) ? v_true : v_false; }.
    ^super < aNumber
]

SmallInteger <= aNumber
[
    { if ((long)v_aNumber & 1) return ((long)v_self <= (long)v_aNumber) ? v_true : v_false; }.
    ^super <= aNumber
]

SmallInteger = aNumber
[
    { if ((long)v_aNumber & 1) return ((long)v_self == (long)v_aNumber) ? v_true : v_false; }.
    ^super = aNumber
]

SmallInteger ~= aNumber
[
    { if ((long)v_aNumber & 1) return ((long)v_self != (long)v_aNumber) ? v_true : v_false; }.
    ^super ~= aNumber
]

SmallInteger >= aNumber
[
    { if ((long)v_aNumber & 1) return ((long)v_self >= (long)v_aNumber) ? v_true : v_false; }.
    ^super >= aNumber
]

SmallInteger > aNumber
[
    { if ((long)v_aNumber & 1) return ((long)v_self > (long)v_aNumber) ? v_true : v_false; }.
    ^super > aNumber
]

SmallInteger highBitOfMagnitude
{
    unsigned long n= (long)self < 0 ? -(unsigned long)((long)self >> 1) : (unsigned long)self >> 1;
    int bits= 0;
    for (;  n;  n >>= 1) ++bits;
    return _small(bits);
}

SmallInteger highBitOfPositiveReceiver
[
    | shifted bitNo |
    shifted := self.
    bitNo := 0.
    [shifted < 16]
	whileFalse: 
	   [shifted := shifted >> 4.
	    bitNo := bitNo + 4].
    [shifted = 0]
	whileFalse: 
	   [shifted := shifted >> 1.
	    bitNo := bitNo + 1].
    ^bitNo
]

SmallInteger gcd: anInteger
[
    | n m |
    n := self.
    m := anInteger.
    [n = 0] whileFalse: [n := m \\ (m := n)].
    ^m abs
]




SmallInteger to: anInteger do: unaryBlock
[
    | index |
    index := self.
    [index <= anInteger]
	whileTrue:
	   [unaryBlock value: index.
	    index := index + 1].
]

SmallInteger downTo: anInteger do: unaryBlock
[
    | index |
    index := self.
    [index >= anInteger]
	whileTrue:
	   [unaryBlock value: index.
	    index := index - 1].
]

SmallInteger to: anInteger by: stepInteger do: unaryBlock
[
    stepInteger < 0
	ifTrue:  [self downTo: anInteger by: stepInteger do: unaryBlock]
	ifFalse: [self   upTo: anInteger by: stepInteger do: unaryBlock]
]

SmallInteger upTo: anInteger by: stepInteger do: unaryBlock
[
    | index |
    index := self.
    [index <= anInteger]
	whileTrue:
	   [unaryBlock value: index.
	    index := index + stepInteger].
]

SmallInteger downTo: anInteger by: stepInteger do: unaryBlock
[
    | index |
    index := self.
    [index >= anInteger]
	whileTrue:
	   [unaryBlock value: index.
	    index := index + stepInteger].
]

SmallInteger timesRepeat: aBlock
[
    | count |
    count := self.
    [(count := count - 1) < 0] whileFalse: [aBlock value].
]
