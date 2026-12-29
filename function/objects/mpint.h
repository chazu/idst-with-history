#define XMALLOC		GC_MALLOC
#define XCALLOC		GC_CALLOC
#define XREALLOC	GC_REALLOC
#define XFREE		GC_FREE

#include "tommath.h"

/* mp_set_int() and mp_get_int() use only 32 bits */

static void mp_init_set_long(mp_int *mp, unsigned long value)
{
  mp_int low;
  mp_init_set_int(mp, (value >> 16 >> 16) & 0xffffffffUL);
  mp_mul_2d(mp, 32, mp);
  mp_init_set_int(&low, value & 0xffffffffUL);
  mp_add(mp, &low, mp);
  mp_clear(&low);
}

static unsigned long mp_get_long(mp_int *mp)
{
  unsigned long value= 0;
  int i= mp->used;
  while (i--) value= (value << DIGIT_BIT) | mp->dp[i];
  return value;
}
