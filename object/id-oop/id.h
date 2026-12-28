/* id.h -- an Id runtime in which every message send is an ordinary C call.
 *
 * Three rules hold everywhere in this directory:
 *
 *   1. Every method is called through a pointer of exactly its own type.
 *      No method uses the C "..." convention, so the code is correct on
 *      ABIs (such as Apple arm64) that pass variadic arguments differently.
 *   2. There are no preprocessor macros.
 *   3. Every value that crosses a send is an oop: the receiver, the
 *      arguments, the hidden arguments and the answer.  Raw C values exist
 *      only inside object payloads and as arguments to C functions.
 *
 * An oop is nil (0), a tagged integer (low bit 1), or the address of a
 * payload.  The word before a payload holds the object's vtable.
 */

#pragma once

#include <setjmp.h>
#include <stddef.h>
#include <stdint.h>

/* struct t__object is never defined.  An integer or a C string is therefore
 * not convertible to an oop, and the compiler rejects it as an argument. */

typedef struct t__object *oop;

/* ---- methods ----
 *
 * closure  the _closure that holds this method (and its data)
 * state    the object whose payload the method uses
 * self     the object that receives messages sent to "self"
 */

typedef oop (*_method0_t)(oop closure, oop state, oop self);
typedef oop (*_method1_t)(oop closure, oop state, oop self, oop a);
typedef oop (*_method2_t)(oop closure, oop state, oop self, oop a, oop b);
typedef oop (*_method3_t)(oop closure, oop state, oop self, oop a, oop b, oop c);
typedef oop (*_method4_t)(oop closure, oop state, oop self, oop a, oop b, oop c, oop d);
typedef oop (*_method5_t)(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e);
typedef oop (*_method6_t)(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f);
typedef oop (*_method7_t)(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g);
typedef oop (*_method8_t)(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g, oop h);

/* Storage type for any of the above.  Never called without a cast back. */

typedef void (*_code_t)(void);

/* ---- payloads of the intrinsic objects ---- */

struct t__selector { size_t size;  char *elements; };		/* NUL-terminated; size excludes the NUL */
struct t__assoc    { oop key;  oop value; };
struct t__closure  { _code_t method;  oop data;  int arity; };	/* arity < 0: arguments arrive in one _vector */
struct t__vector   { size_t size;  oop elements[]; };
struct t__vtable   { size_t tally;  oop bindings;  oop delegate; };

/* ---- start-up ---- */

/* Optional; call before _libid_init().  Both functions answer zeroed memory
 * or 0.  "pointers" memory holds oops and "bytes" memory never does.  A
 * collector must accept pointers one word past the start of a block. */

void _libid_useAllocator(void *(*pointers)(size_t size), void *(*bytes)(size_t size));
void _libid_init(void);

/* ---- C values to objects, and back ---- */

oop	 _libid_integer(intptr_t value);
intptr_t _libid_integerValue(oop integer);
int	 _libid_isInteger(oop object);

oop _libid_intern(const char *string);				/* the unique _selector with this name */
oop _libid_vector(size_t size, const oop *elements);		/* elements may be 0: filled with nil */

oop _libid_closure0(_method0_t method, oop data);
oop _libid_closure1(_method1_t method, oop data);
oop _libid_closure2(_method2_t method, oop data);
oop _libid_closure3(_method3_t method, oop data);
oop _libid_closure4(_method4_t method, oop data);
oop _libid_closure5(_method5_t method, oop data);
oop _libid_closure6(_method6_t method, oop data);
oop _libid_closure7(_method7_t method, oop data);
oop _libid_closure8(_method8_t method, oop data);
oop _libid_collector(_method1_t method, oop data);		/* accepts any number of arguments, in a _vector */

/* ---- types and objects ---- */

oop   _libid_vtable(oop object);
oop   _libid_proto(oop base, size_t size);			/* new family delegating to base's (0: _object's) */
oop   _libid_alloc(oop type, size_t size);			/* new member of type's family */
void  _libid_method(oop type, oop selector, oop closure);
void *_libid_palloc(size_t size);
void *_libid_balloc(size_t size);

/* ---- global names and libraries ---- */

oop  _libid_export(const char *name, oop value);
oop  _libid_import(const char *name);
int  _libid_isExported(const char *name);
void _libid_load(const char *fileName, const char *initName);	/* run initName(), or __id__init__() in fileName.so */

/* ---- messaging ---- */

struct __lookup { oop closure;  oop state; };

oop		_libid_bind (oop selector, oop receiver);
struct __lookup _libid_bind2(oop selector, oop receiver);	/* also searches the receiver's _delegate chain */
void		_libid_flush(oop selector);			/* 0: flush everything */

oop _libid_send0(oop selector, oop receiver);
oop _libid_send1(oop selector, oop receiver, oop a);
oop _libid_send2(oop selector, oop receiver, oop a, oop b);
oop _libid_send3(oop selector, oop receiver, oop a, oop b, oop c);
oop _libid_send4(oop selector, oop receiver, oop a, oop b, oop c, oop d);
oop _libid_send5(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e);
oop _libid_send6(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e, oop f);
oop _libid_send7(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e, oop f, oop g);
oop _libid_send8(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e, oop f, oop g, oop h);

/* Call a closure that is already bound.  A send to super is
 *   _libid_call1(_libid_bind(selector, parentType), state, self, a) */

oop _libid_call0(oop closure, oop state, oop self);
oop _libid_call1(oop closure, oop state, oop self, oop a);
oop _libid_call2(oop closure, oop state, oop self, oop a, oop b);
oop _libid_call3(oop closure, oop state, oop self, oop a, oop b, oop c);
oop _libid_call4(oop closure, oop state, oop self, oop a, oop b, oop c, oop d);
oop _libid_call5(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e);
oop _libid_call6(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f);
oop _libid_call7(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g);
oop _libid_call8(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g, oop h);
oop _libid_apply(oop closure, oop state, oop self, oop arguments);	/* arguments is a _vector */

/* ---- non-local return ---- */

_Noreturn void _libid_nlreturn(jmp_buf *target, oop result);
oop	       _libid_nlresult(void);

/* ---- debugging ----
 *
 * A method that wants to appear in backtraces describes itself in a static
 * struct __methodinfo, and does this:
 *
 *   size_t frame= _libid_enter(&info);
 *   _libid_line(frame, 12);			before the code for each source line
 *   _libid_leave(frame);			before each return
 *
 * _libid_line() and _libid_leave() also discard the frames of any methods
 * that a non-local return has abandoned.  The method that receives such a
 * return must therefore call _libid_leave() before it returns, as usual.
 * libid prints a backtrace when it stops the program with an error. */

struct __methodinfo
{
  const char	       *name, *type, *file;
  int			line;		/* where the method starts */
  struct __methodinfo  *next;		/* the next method in the list, or 0 */
  void		       *meta;		/* for the use of a debugger or a profiler; initially 0 */
};

size_t _libid_enter(struct __methodinfo *info);
void   _libid_line (size_t frame, int line);
void   _libid_leave(size_t frame);

char *_libid_backtrace(void);					/* one line for each frame, newest first */
struct __methodinfo *_libid_methodAt(size_t offset);		/* offset 0: the newest frame.  0 if there is none */
int		     _libid_lineAt  (size_t offset);		/* -1 if there is none */

/* The list of all methods, for a debugger that must find a method that is
 * not running.  Each file links its own methods through "next", and its
 * initializer adds that chain to the list.  To add a chain again has no
 * effect, because an initializer runs once for each import. */

void		     _libid_infos(struct __methodinfo *first);
struct __methodinfo *_libid_infoList(void);			/* the first method, or 0 */

/* Hooks for a debugger or a profiler.  Any of them may be 0, and a hook may
 * call this function to change them.  Each hook runs while its frame is the
 * newest one, so _libid_methodAt(0) and _libid_lineAt(0) describe it:
 *
 *   enter   after a method enters
 *   line    after a method records a new line
 *   leave   before a frame is removed, also if a non-local return abandoned it
 *
 * A hook that sends messages runs again for the methods that it calls. */

void _libid_useDebugger(void (*enter)(size_t frame), void (*line)(size_t frame), void (*leave)(size_t frame));
