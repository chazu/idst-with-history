" WordArray.st -- arrayed collections of words

  Copyright (c) 2005 Ian Piumarta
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

  Last edited: 2008-06-20 15:52:25 by piumarta on emilia
"

{ import: ArrayedCollection }

WordArray : ArrayedCollection ( _words )

WordArray species	[ ^WordArray ]

Object     isWordArray	[ ^false ]
WordArray  isWordArray	[ ^true ]

WordArray initialize: anInteger
[
    super initialize: anInteger.
    _words := self _newWords: anInteger
]

WordArray _words	[ ^_words ]
WordArray _elements	[ ^_words ]

WordArray at: anInteger
[
    | _w |
    { long long w;
      if (((long)v_anInteger & 1) && ((long)v_anInteger > 1) && ((long)v_anInteger <= (long)self->v_size))
        w= (((unsigned int *)self->v__words)[((long)v_anInteger >> 1) - 1]);
      else
#ifdef _sendv
	return _sendv(s_primitiveFailed, 1, v_self);
#else
	return _send(s_primitiveFailed, v_self);
#endif
      if (_isSmall(w)) return _small(w);
      v__w= (oop)(unsigned long)w;
    }.
    ^LargePositiveInteger value_: _w
]

"An element has 32 bits.  It can be any integer from -(1 << 31) to (1 << 32) - 1.
 at: answers the element without a sign, and integerAt: answers it with a sign."

WordArray at: anInteger put: aWord
[
    | _w |
    {
      if (((long)v_anInteger & 1) && ((long)v_anInteger > 1) && ((long)v_anInteger <= (long)self->v_size) && ((long)v_aWord & 1))
        {
	  long long w= (long)v_aWord >> 1;
	  if (w >= -(1LL << 31) && w < (1LL << 32))
	    {
	      ((unsigned int *)self->v__words)[((long)v_anInteger >> 1) - 1]= (unsigned int)w;
	      return v_aWord;
	    }
        }
    }.
    (anInteger isSmallInteger and: [anInteger > 0 and: [anInteger <= size]]) ifFalse: [^self primitiveFailed].
    (aWord isInteger and: [(aWord bitShift: -31) between: -1 and: 1]) ifFalse: [^self primitiveFailed].
    _w := aWord _integerValue.	"only a pointer of 32 bits needs a LargeInteger here"
    { ((unsigned int *)self->v__words)[((long)v_anInteger >> 1) - 1]= (unsigned int)(long)v__w; }.
    ^aWord
]

WordArray integerAt: anInteger
[
    { if (((long)v_anInteger & 1) && ((long)v_anInteger > 1) && ((long)v_anInteger <= (long)self->v_size)) {
        long long w= ((int *)self->v__words)[((long)v_anInteger >> 1) - 1];
        if (_isSmall(w)) return _small(w); } }.
    ^self primitiveFailed
]

WordArray _at: anInteger
[
    { if (((long)v_anInteger & 1) && ((long)v_anInteger > 1) && ((long)v_anInteger <= (long)self->v_size))
        return (oop)(long)(((unsigned int *)self->v__words)[((long)v_anInteger >> 1) - 1]); }.
    ^self primitiveFailed
]

WordArray _at: anInteger put_: _word
[
    {
      if (((long)v_anInteger & 1) && ((long)v_anInteger > 1) && ((long)v_anInteger <= (long)self->v_size))
        {
          ((unsigned int *)self->v__words)[((long)v_anInteger >> 1) - 1]= (unsigned int)(long)v__word;
          return v__word;
        }
    }.
    ^self primitiveFailed
]

WordArray elementSize
{
    return (oop)(long)(sizeof(unsigned int) << 1 | 1);
}


WordArray replaceFrom: first to: last with: words startingAt: offset
[
    | count |
    count := last - first + 1.
    (words isWordArray
		and: [1 <= first
		and: [first <= last
		and: [last <= self size
		and: [1 <= offset
		and: [offset + count - 1 <= words size]]]]])
	ifFalse: [^super replaceFrom: first to: last with: words startingAt: offset].
    self replaceFrom_: first  _integerValue
	 for_:	       count  _integerValue
	 with_:	       words  _words
	 startingAt_:  offset _integerValue
]

WordArray replaceFrom_: _first for_: _count with_: _source startingAt_: _offset
{
    memcpy((char *)self->v__words + sizeof(unsigned int) * ((long)v__first - 1),
	   (char *)v__source + sizeof(unsigned int) * ((long)v__offset - 1),
	   sizeof(unsigned int) * (long)v__count);
}


ImmutableWordArray : WordArray ()			{ pragma: type wordArray ImmutableWordArray }

ImmutableWordArray size_: _size value_: _value		"constructor"
[
    self := self _clone.
    size := SmallInteger value_: _size.
    _words := _value.
]

ImmutableWordArray at: anInteger put: aWord
[
    ^self errorImmutable
]

ImmutableWordArray replaceFrom: first to: last with: aCollection startingAt: offset
[
    ^self errorImmutable
]
