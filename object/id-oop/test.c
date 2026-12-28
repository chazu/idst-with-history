/* test.c -- tests for libid.  Exits with status 0 if all of them pass. */

#include "id.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static int passed, failed;

static void check(int condition, const char *name)
{
  if (condition) { ++passed;  return; }
  ++failed;
  printf("FAIL: %s\n", name);
}

static oop	n(intptr_t value)		{ return _libid_integer(value); }
static intptr_t value(oop integer)		{ return _libid_integerValue(integer); }
static oop	s(const char *name)		{ return _libid_intern(name); }
static oop	at(oop vector, size_t index)	{ return ((struct t__vector *)vector)->elements[index]; }
static size_t	size(oop vector)		{ return ((struct t__vector *)vector)->size; }

/* Run a function in a child process that must stop with status 1 and this message. */

static void checkFatal(void (*function)(void), const char *message, const char *name)
{
  char text[1024];
  size_t length= 0;
  ssize_t count= 0;
  int status= 0, fds[2];
  pid_t child;
  fflush(stdout);
  if (pipe(fds)) { perror("pipe");  exit(2); }
  child= fork();
  if (child < 0) { perror("fork");  exit(2); }
  if (!child)
    {
      dup2(fds[1], 2);
      close(fds[0]);
      function();
      _exit(0);
    }
  close(fds[1]);
  while (length < sizeof(text) - 1 && (count= read(fds[0], text + length, sizeof(text) - 1 - length)) > 0) length += (size_t)count;
  text[length]= '\0';
  close(fds[0]);
  waitpid(child, &status, 0);
  check(WIFEXITED(status) && WEXITSTATUS(status) == 1 && strstr(text, message), name);
  if (!strstr(text, message)) printf("  message was: %s\n", text);
}

/* ---- arguments: each method builds a number whose digits are its arguments ---- */

static oop digits(int count, const oop *arguments)
{
  intptr_t result= 0;
  int i;
  for (i= 0;  i < count;  ++i) result= result * 10 + value(arguments[i]);
  return n(result);
}

static oop take0(oop closure, oop state, oop self)							{ return n(0); }
static oop take1(oop closure, oop state, oop self, oop a)						{ return digits(1, (oop[]){ a }); }
static oop take2(oop closure, oop state, oop self, oop a, oop b)					{ return digits(2, (oop[]){ a, b }); }
static oop take3(oop closure, oop state, oop self, oop a, oop b, oop c)					{ return digits(3, (oop[]){ a, b, c }); }
static oop take4(oop closure, oop state, oop self, oop a, oop b, oop c, oop d)				{ return digits(4, (oop[]){ a, b, c, d }); }
static oop take5(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e)			{ return digits(5, (oop[]){ a, b, c, d, e }); }
static oop take6(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f)		{ return digits(6, (oop[]){ a, b, c, d, e, f }); }
static oop take7(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g)	{ return digits(7, (oop[]){ a, b, c, d, e, f, g }); }
static oop take8(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g, oop h) { return digits(8, (oop[]){ a, b, c, d, e, f, g, h }); }

static oop sum(oop closure, oop state, oop self, oop arguments)
{
  intptr_t total= 0;
  size_t i;
  for (i= 0;  i < size(arguments);  ++i) total += value(at(arguments, i));
  return n(total);
}

static oop hidden(oop closure, oop state, oop self)
{
  return _libid_vector(3, (oop[]){ ((struct t__closure *)closure)->data, state, self });
}

static oop Foo;

static void testArguments(void)
{
  oop many[20], v= 0;
  int i;
  Foo= _libid_proto(0, 0);
  _libid_export("Foo", Foo);
  _libid_method(Foo, s("take0"), _libid_closure0(take0, 0));
  _libid_method(Foo, s("take1"), _libid_closure1(take1, 0));
  _libid_method(Foo, s("take2"), _libid_closure2(take2, 0));
  _libid_method(Foo, s("take3"), _libid_closure3(take3, 0));
  _libid_method(Foo, s("take4"), _libid_closure4(take4, 0));
  _libid_method(Foo, s("take5"), _libid_closure5(take5, 0));
  _libid_method(Foo, s("take6"), _libid_closure6(take6, 0));
  _libid_method(Foo, s("take7"), _libid_closure7(take7, 0));
  _libid_method(Foo, s("take8"), _libid_closure8(take8, 0));
  _libid_method(Foo, s("sum"),   _libid_collector(sum, 0));
  _libid_method(Foo, s("hidden"), _libid_closure0(hidden, n(99)));

  check(value(_libid_send0(s("take0"), Foo)) == 0, "send0");
  check(value(_libid_send1(s("take1"), Foo, n(1))) == 1, "send1");
  check(value(_libid_send2(s("take2"), Foo, n(1), n(2))) == 12, "send2");
  check(value(_libid_send3(s("take3"), Foo, n(1), n(2), n(3))) == 123, "send3");
  check(value(_libid_send4(s("take4"), Foo, n(1), n(2), n(3), n(4))) == 1234, "send4");
  check(value(_libid_send5(s("take5"), Foo, n(1), n(2), n(3), n(4), n(5))) == 12345, "send5");
  check(value(_libid_send6(s("take6"), Foo, n(1), n(2), n(3), n(4), n(5), n(6))) == 123456, "send6");
  check(value(_libid_send7(s("take7"), Foo, n(1), n(2), n(3), n(4), n(5), n(6), n(7))) == 1234567, "send7");
  check(value(_libid_send8(s("take8"), Foo, n(1), n(2), n(3), n(4), n(5), n(6), n(7), n(8))) == 12345678, "send8");

  check(value(_libid_send0(s("sum"), Foo)) == 0, "collector, 0 arguments");
  check(value(_libid_send1(s("sum"), Foo, n(1))) == 1, "collector, 1 argument");
  check(value(_libid_send2(s("sum"), Foo, n(1), n(2))) == 3, "collector, 2 arguments");
  check(value(_libid_send3(s("sum"), Foo, n(1), n(2), n(3))) == 6, "collector, 3 arguments");
  check(value(_libid_send4(s("sum"), Foo, n(1), n(2), n(3), n(4))) == 10, "collector, 4 arguments");
  check(value(_libid_send5(s("sum"), Foo, n(1), n(2), n(3), n(4), n(5))) == 15, "collector, 5 arguments");
  check(value(_libid_send6(s("sum"), Foo, n(1), n(2), n(3), n(4), n(5), n(6))) == 21, "collector, 6 arguments");
  check(value(_libid_send7(s("sum"), Foo, n(1), n(2), n(3), n(4), n(5), n(6), n(7))) == 28, "collector, 7 arguments");
  check(value(_libid_send8(s("sum"), Foo, n(1), n(2), n(3), n(4), n(5), n(6), n(7), n(8))) == 36, "collector, 8 arguments");

  for (i= 0;  i < 20;  ++i) many[i]= n(i + 1);
  check(value(_libid_apply(_libid_bind(s("sum"), Foo), Foo, Foo, _libid_vector(20, many))) == 210, "apply a collector to 20 arguments");
  for (i= 0;  i <= 8;  ++i)
    {
      char name[]= "take0";
      name[4]= (char)('0' + i);
      check(value(_libid_apply(_libid_bind(s(name), Foo), Foo, Foo, _libid_vector((size_t)i, many))) == value(digits(i, many)), "apply a fixed method");
    }

  v= _libid_send0(s("hidden"), Foo);
  check(at(v, 0) == n(99) && at(v, 1) == Foo && at(v, 2) == Foo, "closure data, state and self");
}

/* ---- types ---- */

struct point { oop x, y; };

static oop getX(oop closure, oop state, oop self)		{ return ((struct point *)state)->x; }
static oop setX(oop closure, oop state, oop self, oop x)	{ ((struct point *)state)->x= x;  return self; }
static oop getX3(oop closure, oop state, oop self)
{
  oop x= _libid_call0(_libid_bind(s("x"), _libid_import("Point")), state, self);
  return n(value(x) * 3);
}

static void testTypes(void)
{
  oop Point=  _libid_export("Point", _libid_proto(0, sizeof(struct point)));
  oop Point3= _libid_proto(Point, sizeof(struct point) + sizeof(oop));
  oop p= 0, q= 0;
  _libid_method(Point, s("x"),  _libid_closure0(getX, 0));
  _libid_method(Point, s("x:"), _libid_closure1(setX, 0));
  p= _libid_alloc(Point, sizeof(struct point));
  q= _libid_send1(s("_alloc:"), _libid_vtable(Point3), n(sizeof(struct point) + sizeof(oop)));
  check(_libid_send0(s("x"), p) == 0, "new payload is zero");
  _libid_send1(s("x:"), p, n(5));
  _libid_send1(s("x:"), q, n(7));
  check(value(_libid_send0(s("x"), p)) == 5, "slot access");
  check(value(_libid_send0(s("x"), q)) == 7, "inherited method");
  _libid_method(Point3, s("x"), _libid_closure0(getX3, 0));
  check(value(_libid_send0(s("x"), q)) == 21, "override replaces a cached method and calls super");
  check(value(_libid_send0(s("x"), p)) == 5, "override does not affect the parent");
  check(_libid_send0(s("_vtable"), p) == _libid_vtable(Point), "_vtable");
  check(_libid_vtable(_libid_send0(s("_delegated"), p)) != _libid_vtable(p), "_delegated makes a new family");
  check(!!_libid_send1(s("findKeyOrNil:"), _libid_vtable(Point), s("x")), "findKeyOrNil: finds");
  check(!_libid_send1(s("findKeyOrNil:"), _libid_vtable(Point), s("nope")), "findKeyOrNil: answers nil");
}

/* ---- nil and integers ---- */

static oop plus(oop closure, oop state, oop self, oop a)	{ return n(value(self) + value(a)); }
static oop isNil(oop closure, oop state, oop self)		{ return n(!self); }

static void testUntagged(void)	{ _libid_send0(s("isNil"), 0); }

static void testImmediates(void)
{
  oop Integer= _libid_proto(0, 0), Undefined= _libid_proto(0, 0);
  checkFatal(testUntagged, "nil has no vtable; cannot send isNil", "send to nil before _beNilType");
  _libid_send0(s("_beTagType"), Integer);
  _libid_send0(s("_beNilType"), Undefined);
  _libid_method(Integer,   s("+"), _libid_closure1(plus, 0));
  _libid_method(Undefined, s("isNil"), _libid_closure0(isNil, 0));
  check(value(_libid_send1(s("+"), n(40), n(2))) == 42, "send to an integer");
  check(value(_libid_send0(s("isNil"), 0)) == 1, "send to nil");
  check(value(n(-1)) == -1 && value(n(0)) == 0, "small integers");
  check(value(n(INTPTR_MAX / 2)) == INTPTR_MAX / 2, "largest integer");
  check(value(n(INTPTR_MIN / 2)) == INTPTR_MIN / 2, "smallest integer");
}

/* ---- doesNotUnderstand: ---- */

static oop echo(oop closure, oop state, oop self, oop arguments)
{
  return _libid_vector(2, (oop[]){ ((struct t__closure *)closure)->data, arguments });
}

static oop proxyDnu(oop closure, oop state, oop self, oop selector)	{ return _libid_collector(echo, selector); }

static void unknownMessage(void)	{ _libid_send2(s("bar:with:"), Foo, n(1), n(2)); }

static void testDoesNotUnderstand(void)
{
  oop Proxy= _libid_proto(0, 0), v= 0;
  checkFatal(unknownMessage, "Foo does not understand bar:with:", "default doesNotUnderstand:");
  _libid_method(Proxy, s("doesNotUnderstand:"), _libid_closure1(proxyDnu, 0));
  v= _libid_send3(s("a:b:c:"), Proxy, n(1), n(2), n(3));
  check(at(v, 0) == s("a:b:c:"), "a proxy receives the selector");
  check(size(at(v, 1)) == 3 && at(at(v, 1), 0) == n(1) && at(at(v, 1), 2) == n(3), "a proxy receives the arguments");
}

/* ---- a family with its own lookup: ---- */

static int lookups;

static oop countLookup(oop closure, oop state, oop self, oop selector)
{
  ++lookups;
  return _libid_call1(_libid_bind(s("lookup:"), _libid_import("_vtable")), state, self, selector);
}

static oop badLookup(oop closure, oop state, oop self, oop selector)	{ return n(1); }

static oop customObject(oop lookup)
{
  oop Vtable= _libid_proto(_libid_import("_vtable"), sizeof(struct t__vtable));
  oop vtable= _libid_alloc(Vtable, sizeof(struct t__vtable));
  _libid_send0(s("init"), vtable);
  ((struct t__vtable *)vtable)->delegate= _libid_vtable(Foo);
  _libid_method(Vtable, s("lookup:"), lookup);
  return _libid_send1(s("_alloc:"), vtable, n(0));
}

static void useBadLookup(void)	{ _libid_send0(s("take0"), customObject(_libid_closure1(badLookup, 0))); }

static void testLookup(void)
{
  oop object= customObject(_libid_closure1(countLookup, 0));
  check(value(_libid_send2(s("take2"), object, n(4), n(2))) == 42, "custom lookup: finds the method");
  check(lookups == 1, "custom lookup: runs on a cache miss");
  _libid_send2(s("take2"), object, n(4), n(2));
  check(lookups == 1, "cache hit does not run lookup:");
  _libid_send0(s("flush"), _libid_vtable(object));
  _libid_send2(s("take2"), object, n(4), n(2));
  check(lookups == 2, "flush empties the cache");
  checkFatal(useBadLookup, "lookup: must answer an _assoc or nil", "a bad answer from lookup: is reported");
}

/* ---- delegation between objects: state differs from self ---- */

struct holder { oop target; };

static oop getTarget(oop closure, oop state, oop self)	{ return ((struct holder *)state)->target; }

static void testDelegation(void)
{
  oop Holder= _libid_proto(0, sizeof(struct holder));
  oop holder= _libid_alloc(Holder, sizeof(struct holder)), v= 0;
  struct __lookup lookup;
  ((struct holder *)holder)->target= Foo;
  _libid_method(Holder, s("_delegate"), _libid_closure0(getTarget, 0));
  lookup= _libid_bind2(s("hidden"), holder);
  v= _libid_call0(lookup.closure, lookup.state, holder);
  check(at(v, 1) == Foo && at(v, 2) == holder, "bind2: state is the delegate, self is the receiver");
  lookup= _libid_bind2(s("_vtable"), holder);
  check(lookup.state == holder, "bind2: finds the receiver's own method first");
}

/* ---- names, libraries, non-local return ---- */

static void importUnknown(void)	{ _libid_import("Nope"); }
static void loadUnknown(void)	{ _libid_send2(s("_import:initName:"), Foo, s("no-such-library"), s("no_such_init")); }

static void testNames(const char *library)
{
  char name[32];
  int i, unique= 1;
  oop first= s("name0");
  for (i= 0;  i < 1000;  ++i)
    {
      snprintf(name, sizeof(name), "name%d", (i * 7919) % 1000);
      unique= unique && s(name) == s(name) && !strcmp(((struct t__selector *)s(name))->elements, name);
    }
  check(unique && s("name0") == first && s("name1") != first, "selectors are unique");
  check(!_libid_isExported("Answer"), "isExported, before");
  _libid_export("Answer", n(41));
  _libid_export("Answer", n(42));
  check(_libid_isExported("Answer") && value(_libid_import("Answer")) == 42, "export replaces a value");
  checkFatal(importUnknown, "undefined name: Nope", "import of an unknown name");
  checkFatal(loadUnknown, "cannot load library: no-such-library", "load of an unknown library");
  _libid_send2(s("_import:initName:"), Foo, s(library), s("__id__init__testlib"));
  check(value(_libid_send1(s("twice:"), _libid_import("Library"), n(21))) == 42, "send to an object from a loaded library");
}

static oop returnNow(oop closure, oop state, oop self, oop target)
{
  _libid_nlreturn(*(jmp_buf **)target, n(123));
}

static void testNonLocalReturn(void)
{
  jmp_buf target;
  oop box= _libid_alloc(Foo, sizeof(jmp_buf *));		/* the raw address stays in a payload */
  *(jmp_buf **)box= &target;
  _libid_method(Foo, s("return:"), _libid_closure1(returnNow, 0));
  if (!setjmp(target))
    {
      _libid_send1(s("return:"), Foo, box);
      check(0, "nlreturn does not come back");
    }
  else
    check(value(_libid_nlresult()) == 123, "nlreturn");
}

/* ---- backtraces ---- */

static struct __methodinfo outerInfo=  { "outer:",  "Tracer", "src/dir/tracer.st", 10,  0, 0 };
static struct __methodinfo innerInfo=  { "inner:",  "Tracer", "src/dir/tracer.st", 200, &outerInfo, 0 };
static struct __methodinfo returnInfo= { "return:", "Tracer", "long-name.st",	  7,   &innerInfo, 0 };
static struct __methodinfo catchInfo=  { "catch",   "Tracer", "tracer.st",	  30,  &returnInfo, 0 };
static struct __methodinfo recurInfo=  { "recur:",  "Tracer", "tracer.st",	  40,  &catchInfo, 0 };

static char *trace;

static oop inner_(oop closure, oop state, oop self, oop selector)
{
  size_t frame= _libid_enter(&innerInfo);
  _libid_line(frame, 201);
  trace= _libid_backtrace();
  if (selector) _libid_send0(selector, self);
  _libid_leave(frame);
  return self;
}

static oop outer_(oop closure, oop state, oop self, oop selector)
{
  size_t frame= _libid_enter(&outerInfo);
  _libid_line(frame, 11);
  _libid_send1(s("inner:"), self, 0);
  _libid_line(frame, 12);
  _libid_send1(s("inner:"), self, selector);
  _libid_leave(frame);
  return self;
}

static oop tracedReturn_(oop closure, oop state, oop self, oop target)
{
  _libid_enter(&returnInfo);
  _libid_nlreturn(*(jmp_buf **)target, self);
}

/* The two ways to continue after a non-local return: go on, or return at once. */

static oop catchAndContinue(oop closure, oop state, oop self)
{
  size_t frame= _libid_enter(&catchInfo);
  jmp_buf target;
  oop box= _libid_alloc(self, sizeof(jmp_buf *));
  *(jmp_buf **)box= &target;
  if (!setjmp(target)) _libid_send1(s("return:"), self, box);
  check(_libid_methodAt(0) == &returnInfo, "a non-local return leaves the abandoned frame");
  _libid_line(frame, 31);
  check(_libid_methodAt(0) == &catchInfo && _libid_lineAt(0) == 31, "line discards the abandoned frame");
  _libid_leave(frame);
  return self;
}

static oop catchAndLeave(oop closure, oop state, oop self)
{
  size_t frame= _libid_enter(&catchInfo);
  jmp_buf target;
  oop box= _libid_alloc(self, sizeof(jmp_buf *));
  *(jmp_buf **)box= &target;
  if (!setjmp(target)) _libid_send1(s("return:"), self, box);
  _libid_leave(frame);
  return _libid_nlresult();
}

static oop recur_(oop closure, oop state, oop self, oop count)
{
  size_t frame= _libid_enter(&recurInfo);
  oop result= count;
  _libid_line(frame, (int)value(count));
  if (value(count))
    result= _libid_send1(s("recur:"), self, n(value(count) - 1));
  else
    check(_libid_lineAt(0) == 0 && _libid_lineAt(1000) == 1000 && _libid_lineAt(1001) == -1, "1001 frames keep their lines");
  _libid_leave(frame);
  return result;
}

static void traceUnknown(void)	{ _libid_send1(s("outer:"), _libid_import("Tracer"), s("missing")); }
static void *noMemory(size_t size)	{ return 0; }

static void traceNoMemory(void)
{
  _libid_enter(&outerInfo);
  _libid_useAllocator(noMemory, noMemory);
  _libid_alloc(Foo, 8);
}

static void testBacktrace(void)
{
  oop Tracer= _libid_export("Tracer", _libid_proto(0, 0));
  _libid_method(Tracer, s("outer:"),  _libid_closure1(outer_, 0));
  _libid_method(Tracer, s("inner:"),  _libid_closure1(inner_, 0));
  _libid_method(Tracer, s("return:"), _libid_closure1(tracedReturn_, 0));
  _libid_method(Tracer, s("catchAndContinue"), _libid_closure0(catchAndContinue, 0));
  _libid_method(Tracer, s("catchAndLeave"),    _libid_closure0(catchAndLeave, 0));
  _libid_method(Tracer, s("recur:"),  _libid_closure1(recur_, 0));

  check(!strcmp(_libid_backtrace(), ""), "no frames: empty backtrace");
  check(!_libid_methodAt(0) && _libid_lineAt(0) == -1, "no frames: methodAt and lineAt");
  _libid_send1(s("outer:"), Tracer, 0);
  check(!strcmp(trace, "  tracer.st:201  Tracer inner:\n"
		       "  tracer.st:12   Tracer outer:\n"), "backtrace text");
  check(!_libid_methodAt(0), "each method leaves its frame");
  _libid_send0(s("catchAndContinue"), Tracer);
  check(_libid_send0(s("catchAndLeave"), Tracer) == Tracer && !_libid_methodAt(0), "leave discards the abandoned frame");
  _libid_send1(s("recur:"), Tracer, n(1000));
  checkFatal(traceUnknown, "libid: Tracer does not understand missing\n"
			   "  tracer.st:201  Tracer inner:\n"
			   "  tracer.st:12   Tracer outer:\n", "an error prints a backtrace");
  checkFatal(traceNoMemory, "libid: out of memory\n  tracer.st:10  Tracer outer:\n", "out of memory prints a backtrace");
}

/* ---- the list of all methods ---- */

static struct __methodinfo *findInfo(const char *type, const char *name)
{
  struct __methodinfo *info= _libid_infoList();
  while (info && (strcmp(info->type, type) || strcmp(info->name, name))) info= info->next;
  return info;
}

static int countInfos(void)
{
  struct __methodinfo *info;
  int count= 0;
  for (info= _libid_infoList();  info && count < 100;  info= info->next) ++count;	/* the limit stops a loop */
  return count;
}

static void *metaSeen;

static oop readMeta(oop closure, oop state, oop self)
{
  size_t frame= _libid_enter(&catchInfo);
  metaSeen= _libid_methodAt(0)->meta;
  _libid_leave(frame);
  return self;
}

static void testMethodList(const char *library)
{
  struct __methodinfo *info= findInfo("Library", "twice:");
  int mark= 0;
  check(countInfos() == 2 && info && !strcmp(info->file, "testlib.c"), "a loaded library adds its methods");
  _libid_infos(&recurInfo);
  check(countInfos() == 7, "a second chain follows the first");
  check(findInfo("Library", "twice:") == info && findInfo("Tracer", "outer:") == &outerInfo, "the list finds the methods of both chains");
  check(!findInfo("Tracer", "nope"), "the list ends");
  _libid_infos(&recurInfo);
  _libid_send2(s("_import:initName:"), Foo, s(library), s("__id__init__testlib"));
  check(countInfos() == 7, "to add a chain again has no effect");
  findInfo("Tracer", "catch")->meta= &mark;
  _libid_method(Foo, s("readMeta"), _libid_closure0(readMeta, 0));
  _libid_send0(s("readMeta"), Foo);
  check(metaSeen == &mark, "a running method sees the meta value that was set through the list");
}

/* ---- a small debugger: breakpoints and single steps, recorded in a log ---- */

static char events[1024];
static int stepping;

static void logEvent(const char *event)
{
  size_t length= strlen(events);
  snprintf(events + length, sizeof(events) - length, "%s %s %d\n", event, _libid_methodAt(0)->name, _libid_lineAt(0));
}

static void stopAtMethod(size_t frame)	{ if (stepping || _libid_methodAt(0)->meta) logEvent("enter"); }
static void stopAtLine  (size_t frame)	{ if (stepping) logEvent("line"); }
static void logLeave    (size_t frame)	{ logEvent("leave"); }

static void stopOnce(size_t frame)
{
  logEvent("once");
  _libid_useDebugger(0, 0, 0);
}

static size_t entered[8];
static int balance, balanced= 1;

static void countEnter(size_t frame)	{ entered[balance++]= frame; }
static void countLeave(size_t frame)	{ balanced= balanced && balance > 0 && entered[--balance] == frame; }

static int logIs(const char *expected)
{
  int same= !strcmp(events, expected);
  if (!same) printf("  log was:\n%s", events);
  events[0]= '\0';
  return same;
}

static void testDebugger(void)
{
  oop Tracer= _libid_import("Tracer");
  struct __methodinfo *info= findInfo("Tracer", "inner:");
  int mark= 0;

  _libid_useDebugger(stopAtMethod, stopAtLine, 0);
  _libid_send1(s("outer:"), Tracer, 0);
  check(logIs(""), "no breakpoint: no stop");

  info->meta= &mark;
  _libid_send1(s("outer:"), Tracer, 0);
  check(logIs("enter inner: 200\n" "enter inner: 200\n"), "a breakpoint stops at each call of its method only");
  check(!strcmp(trace, "  tracer.st:201  Tracer inner:\n"
		       "  tracer.st:12   Tracer outer:\n"), "lines are recorded while a breakpoint is set");
  info->meta= 0;
  _libid_send1(s("outer:"), Tracer, 0);
  check(logIs(""), "a cleared breakpoint does not stop");

  stepping= 1;
  _libid_useDebugger(stopAtMethod, stopAtLine, logLeave);
  _libid_send1(s("outer:"), Tracer, 0);
  check(logIs("enter outer: 10\n" "line outer: 11\n"
	      "enter inner: 200\n" "line inner: 201\n" "leave inner: 201\n"
	      "line outer: 12\n"
	      "enter inner: 200\n" "line inner: 201\n" "leave inner: 201\n"
	      "leave outer: 12\n"), "single steps show each method and line in order");
  stepping= 0;

  _libid_useDebugger(stopOnce, 0, 0);
  _libid_send1(s("outer:"), Tracer, 0);
  check(logIs("once outer: 10\n"), "a hook can remove the hooks");

  _libid_useDebugger(countEnter, 0, countLeave);
  _libid_send0(s("catchAndLeave"), Tracer);
  check(balanced && !balance, "leave runs for a frame that a non-local return abandoned");
  _libid_useDebugger(0, 0, logLeave);
  _libid_send0(s("catchAndLeave"), Tracer);
  check(logIs("leave return: 7\n" "leave catch 30\n"), "abandoned frames leave newest first");
  _libid_useDebugger(0, 0, 0);
}

/* ---- misuse ---- */

static void tooFew(void)	{ _libid_send1(s("take2"), Foo, n(1)); }
static void tooMany(void)	{ _libid_apply(_libid_bind(s("take2"), Foo), Foo, Foo, _libid_vector(9, 0)); }
static void notClosure(void)	{ _libid_method(Foo, s("bad"), n(3)); }
static void notSelector(void)	{ _libid_method(Foo, Foo, _libid_closure0(take0, 0)); }
static void notInteger(void)	{ _libid_send1(s("_alloc:"), _libid_vtable(Foo), Foo); }
static void negativeSize(void)	{ _libid_send1(s("_alloc:"), _libid_vtable(Foo), n(-1)); }
static void bigInteger(void)	{ _libid_integer(INTPTR_MAX); }

static void testMisuse(void)
{
  checkFatal(tooFew, "wrong number of arguments for a method of Foo", "too few arguments");
  checkFatal(tooMany, "wrong number of arguments for a method of Foo", "too many arguments");
  checkFatal(notClosure, "expected a _closure", "methodAt:put: rejects a non-closure");
  checkFatal(notSelector, "expected a _selector", "methodAt:put: rejects a non-selector");
  checkFatal(notInteger, "expected an integer, not Foo", "_alloc: rejects a non-integer");
  checkFatal(negativeSize, "negative size", "_alloc: rejects a negative size");
  checkFatal(bigInteger, "too large", "integer overflow");
}

static size_t pointerBlocks, byteBlocks;

static void *countPointers(size_t size)	{ ++pointerBlocks;  return calloc(1, size); }
static void *countBytes   (size_t size)	{ ++byteBlocks;     return calloc(1, size); }

int main(int argc, char *argv[])
{
  _libid_useAllocator(countPointers, countBytes);
  _libid_init();
  check(pointerBlocks > 0 && byteBlocks > 0, "useAllocator");
  check(!_libid_infoList(), "the list of methods is empty at first");
  testArguments();
  testTypes();
  testImmediates();
  testDoesNotUnderstand();
  testLookup();
  testDelegation();
  testNames(argc > 1 ? argv[1] : "testlib");
  testNonLocalReturn();
  testBacktrace();
  testMethodList(argc > 1 ? argv[1] : "testlib");
  testDebugger();
  testMisuse();
  printf("%d passed, %d failed\n", passed, failed);
  return !!failed;
}
