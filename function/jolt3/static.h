/* static.h -- support for the C code that StaticCompiler.st writes
 *
 * This file does not need libid.  Only quoted objects and message sends do, and
 * they find the functions of libid with dlsym().
 */

#ifndef __static_h
#define __static_h

#ifndef _GNU_SOURCE
# define _GNU_SOURCE 1		/* RTLD_DEFAULT */
#endif

#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdarg.h>
#include <limits.h>

/* the C code can have temporaries, labels and functions that nothing uses */

#pragma GCC diagnostic ignored "-Wunused-but-set-variable"
#pragma GCC diagnostic ignored "-Wunused-label"
#pragma GCC diagnostic ignored "-Wunused-function"

#define JOLT_DLSYM	dlsym
#include "../jolt2/dlsym.h"

typedef intptr_t	word;
typedef uintptr_t	uword;

typedef word		mem_word __attribute__((may_alias));
typedef signed char	mem_1;
typedef int16_t		mem_2	 __attribute__((may_alias));
typedef int32_t		mem_4	 __attribute__((may_alias));

#define MEM(TYPE, A)	(*(TYPE *)(A))
#define ADDR(X)		((word)&(X))

/* arithmetic drops the bits that do not fit, and a shift uses the low bits of the count */

#define ADD(A, B)	((word)((uword)(A) + (uword)(B)))
#define SUB(A, B)	((word)((uword)(A) - (uword)(B)))
#define MUL(A, B)	((word)((uword)(A) * (uword)(B)))
#define NEG(A)		((word)(0 - (uword)(A)))
#define COUNT(N)	((N) & (word)(sizeof(word) * CHAR_BIT - 1))
#define SHL(A, N)	((word)((uword)(A) << COUNT(N)))
#define SHR(A, N)	((word)(A) >> COUNT(N))
#define SHRU(A, N)	((word)((uword)(A) >> COUNT(N)))

/* The called function can have "...".  On Apple arm64 such a function has another
 * calling convention, and jolt_dlsym() answers a replacement for it.
 */

#if defined(__APPLE__) && defined(__aarch64__)
# define CALL(F, TYPES, ARGS)	(((word (*)TYPES)(F))ARGS)
#else
# define CALL(F, TYPES, ARGS)	(((word (*)(word, ...))(F))ARGS)
#endif
#define CALL0(F)		(((word (*)(void))(F))())

/* the name of an entry in the object file */

#define JOLT_STRING_(X)	#X
#define JOLT_STRING(X)	JOLT_STRING_(X)
#define SYMBOL(NAME)	__asm__(JOLT_STRING(__USER_LABEL_PREFIX__) NAME)

/* the initialisation runs once: before the first call of an entry, or when libid imports the module */

static void jolt_start(void);

static inline void jolt_enter(void)
{
  static int started= 0;
  if (!started)
    {
      started= 1;
      jolt_start();
    }
}

#ifndef JOLT_INIT
# define JOLT_INIT	__id__init__
#endif

void JOLT_INIT(void *libid) __attribute__((weak));
void JOLT_INIT(void *libid)	{ jolt_enter(); }

/* objects */

#define JOLT_UNUSED	__attribute__((unused))
#define SMALL(N)	((word)((uword)(N) << 1 | 1))

static word jolt_libid(const char *name)
{
  word address= (word)dlsym(RTLD_DEFAULT, name);
  if (!address)
    {
      fprintf(stderr, "%s: symbol lookup failed: this code needs libid\n", name);
      exit(1);
    }
  return address;
}

static JOLT_UNUSED void jolt_roots(void *start, size_t size)
{
  void *addRoots= dlsym(RTLD_DEFAULT, "GC_add_roots");
  if (addRoots) ((void (*)(void *, void *))addRoots)(start, (char *)start + size);
}

static JOLT_UNUSED word jolt_symbol(const char *name)
{
  return ((word (*)(const char *))jolt_libid("_libid_intern"))(name);
}

static JOLT_UNUSED word jolt_type(const char *name)
{
  return ((word (*)(const char *))jolt_libid("_libid_import"))(name);
}

static JOLT_UNUSED int jolt_exported(const char *name)
{
  return ((int (*)(const char *))jolt_libid("_libid_isExported"))(name);
}

static JOLT_UNUSED word jolt_send(word receiver, const char *selector, word a, word b)
{
  word *closure= ((word *(*)(word, word))jolt_libid("_libid_bind"))(jolt_symbol(selector), receiver);
  return ((word (*)(word, word, word, word, word))closure[0])((word)closure, receiver, receiver, a, b);
}

static JOLT_UNUSED word jolt_string(const char *chars, word size)
{
  return jolt_send(jolt_type("String"), "size:value_:", SMALL(size), (word)chars);
}

static JOLT_UNUSED word jolt_float(const char *digits, word size)
{
  return jolt_send(jolt_type("Float"), "fromString:", jolt_string(digits, size), 0);
}

static JOLT_UNUSED word jolt_integer(const char *digits, word size)
{
  int  negative= '-' == *digits;
  word integer=  jolt_send(jolt_type("Integer"), "fromString:base:", jolt_string(digits + negative, size - negative), SMALL(10));
  return negative ? jolt_send(integer, "negated", 0, 0) : integer;
}

static JOLT_UNUSED word jolt_list(word size, ...)
{
  word    list= jolt_send(jolt_type(jolt_exported("Expression") ? "Expression" : "Array"), "new:", SMALL(size), 0), i;
  va_list ap;
  va_start(ap, size);
  for (i= 0;  i < size;  ++i) jolt_send(list, "at:put:", SMALL(i), va_arg(ap, word));
  va_end(ap);
  return list;
}

#endif /* __static_h */
