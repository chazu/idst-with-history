/* libid.c -- see id.h for the rules that this file obeys. */

#include "id.h"

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { cacheSize= 1024, collects= -1, initialBindings= 4 };

static oop objectVtable, selectorVtable, assocVtable, closureVtable, vectorVtable, vtableVtable;
static oop tagVtable, nilVtable;

static oop _object;

static oop s_lookup_, s_methodAt_put_, s_doesNotUnderstand_, s__delegate, s__delegated_;

static oop selectorTable;	/* a vtable whose bindings are selectors, sorted by name */
static oop objectTable;		/* a vtable whose bindings are { selector, value } */

/* ---- payload access ---- */

static struct t__selector *asSelector(oop object)	{ return (struct t__selector *)object; }
static struct t__assoc	  *asAssoc   (oop object)	{ return (struct t__assoc    *)object; }
static struct t__closure  *asClosure (oop object)	{ return (struct t__closure  *)object; }
static struct t__vector	  *asVector  (oop object)	{ return (struct t__vector   *)object; }
static struct t__vtable	  *asVtable  (oop object)	{ return (struct t__vtable   *)object; }

static void setVtable(oop object, oop vtable)		{ ((oop *)object)[-1]= vtable; }

int _libid_isInteger(oop object)			{ return (uintptr_t)object & 1; }

oop _libid_vtable(oop object)
{
  if (!object) return nilVtable;
  if (_libid_isInteger(object)) return tagVtable;
  return ((oop *)object)[-1];
}

static int isKindOf(oop object, oop family)
{
  oop vtable= _libid_vtable(object);
  while (vtable && vtable != family) vtable= asVtable(vtable)->delegate;
  return !!vtable;
}

/* ---- frames ---- */

static struct frame { struct __methodinfo *info;  int line; } *frames;
static size_t depth, maxDepth;

static const char *baseName(const char *path)
{
  const char *slash= strrchr(path, '/');
  return slash ? slash + 1 : path;
}

static void printFrames(FILE *stream)
{
  int width= 0;
  size_t i;
  for (i= depth;  i--;)
    {
      int length= snprintf(0, 0, "%s:%d", baseName(frames[i].info->file), frames[i].line);
      if (width < length) width= length;
    }
  for (i= depth;  i--;)
    {
      const struct __methodinfo *info= frames[i].info;
      int length= fprintf(stream, "  %s:%d", baseName(info->file), frames[i].line) - 2;
      fprintf(stream, "%*s  %s %s\n", width - length, "", info->type, info->name);
    }
}

/* ---- errors ---- */

/* This prints the frames directly, because "out of memory" also stops here. */

static _Noreturn void stop(void)
{
  fputs("\n", stderr);
  printFrames(stderr);
  exit(1);
}

static _Noreturn void fatal(const char *message, const char *detail)
{
  fflush(stdout);
  fputs("libid: ", stderr);
  fputs(message, stderr);
  fputs(detail, stderr);
  stop();
}

static const char *familyName(oop object)
{
  oop vtable= _libid_vtable(object);
  if (objectTable && vtable)
    {
      struct t__vtable *table= asVtable(objectTable);
      size_t i;
      for (i= 0;  i < table->tally;  ++i)
	{
	  struct t__assoc *global= asAssoc(asVector(table->bindings)->elements[i]);
	  if (_libid_vtable(global->value) == vtable) return asSelector(global->key)->elements;
	}
    }
  if (!object) return "nil";
  if (_libid_isInteger(object)) return "an integer";
  return "an object of an unnamed type";
}

static _Noreturn void fatalSend(oop receiver, const char *problem, oop selector)
{
  fflush(stdout);
  fputs("libid: ", stderr);
  fputs(familyName(receiver), stderr);
  fputs(problem, stderr);
  fputs(asSelector(selector)->elements, stderr);
  stop();
}

static void require(oop object, oop family, const char *message)
{
  if (!isKindOf(object, family)) fatal(message, familyName(object));
}

/* ---- memory ---- */

static void *callocate(size_t size)			{ return calloc(1, size); }

static void *(*pointerAllocator)(size_t)= callocate;
static void *(*byteAllocator   )(size_t)= callocate;

void _libid_useAllocator(void *(*pointers)(size_t), void *(*bytes)(size_t))
{
  pointerAllocator= pointers;
  byteAllocator= bytes;
}

void *_libid_palloc(size_t size)
{
  void *memory= pointerAllocator(size);
  if (!memory) fatal("out of memory", "");
  return memory;
}

void *_libid_balloc(size_t size)
{
  void *memory= byteAllocator(size);
  if (!memory) fatal("out of memory", "");
  return memory;
}

static oop allocate(oop vtable, size_t size)
{
  oop *header= 0;
  if (size > SIZE_MAX - sizeof(oop)) fatal("object too large", "");
  if (!size) size= 1;		/* an oop must point into its own block, not past the end */
  header= _libid_palloc(sizeof(oop) + size);
  *header= vtable;
  return (oop)(header + 1);
}

/* ---- integers ---- */

oop _libid_integer(intptr_t value)
{
  if (value > INTPTR_MAX / 2 || value < INTPTR_MIN / 2) fatal("integer too large for a tagged pointer", "");
  return (oop)((uintptr_t)value << 1 | 1);
}

intptr_t _libid_integerValue(oop integer)
{
  if (!_libid_isInteger(integer)) fatal("expected an integer, not ", familyName(integer));
  return (intptr_t)integer >> 1;
}

static size_t sizeValue(oop integer)
{
  intptr_t size= _libid_integerValue(integer);
  if (size < 0) fatal("negative size", "");
  return (size_t)size;
}

/* ---- intrinsic objects ---- */

oop _libid_vector(size_t size, const oop *elements)
{
  oop vector= 0;
  if (size > (SIZE_MAX - sizeof(struct t__vector)) / sizeof(oop)) fatal("vector too large", "");
  vector= allocate(vectorVtable, sizeof(struct t__vector) + size * sizeof(oop));
  asVector(vector)->size= size;
  if (elements && size) memcpy(asVector(vector)->elements, elements, size * sizeof(oop));
  return vector;
}

static oop newVtable(oop vtable, oop delegate)
{
  oop object= allocate(vtable, sizeof(struct t__vtable));
  asVtable(object)->bindings= _libid_vector(initialBindings, 0);
  asVtable(object)->delegate= delegate;
  return object;
}

static oop newAssoc(oop key, oop value)
{
  oop assoc= allocate(assocVtable, sizeof(struct t__assoc));
  asAssoc(assoc)->key= key;
  asAssoc(assoc)->value= value;
  return assoc;
}

static oop newSelector(const char *string)
{
  oop selector= allocate(selectorVtable, sizeof(struct t__selector));
  size_t size= strlen(string);
  asSelector(selector)->size= size;
  asSelector(selector)->elements= _libid_balloc(size + 1);
  memcpy(asSelector(selector)->elements, string, size);
  return selector;
}

static oop newClosure(_code_t method, int arity, oop data)
{
  oop closure= allocate(closureVtable, sizeof(struct t__closure));
  asClosure(closure)->method= method;
  asClosure(closure)->arity= arity;
  asClosure(closure)->data= data;
  return closure;
}

oop _libid_closure0(_method0_t method, oop data)	{ return newClosure((_code_t)method, 0, data); }
oop _libid_closure1(_method1_t method, oop data)	{ return newClosure((_code_t)method, 1, data); }
oop _libid_closure2(_method2_t method, oop data)	{ return newClosure((_code_t)method, 2, data); }
oop _libid_closure3(_method3_t method, oop data)	{ return newClosure((_code_t)method, 3, data); }
oop _libid_closure4(_method4_t method, oop data)	{ return newClosure((_code_t)method, 4, data); }
oop _libid_closure5(_method5_t method, oop data)	{ return newClosure((_code_t)method, 5, data); }
oop _libid_closure6(_method6_t method, oop data)	{ return newClosure((_code_t)method, 6, data); }
oop _libid_closure7(_method7_t method, oop data)	{ return newClosure((_code_t)method, 7, data); }
oop _libid_closure8(_method8_t method, oop data)	{ return newClosure((_code_t)method, 8, data); }
oop _libid_collector(_method1_t method, oop data)	{ return newClosure((_code_t)method, collects, data); }

/* ---- tables ---- */

static void insert(oop table, size_t index, oop element)
{
  struct t__vtable *vtable= asVtable(table);
  oop *elements= 0;
  if (vtable->tally == asVector(vtable->bindings)->size)
    {
      oop bindings= _libid_vector(vtable->tally * 2, 0);
      memcpy(asVector(bindings)->elements, asVector(vtable->bindings)->elements, vtable->tally * sizeof(oop));
      vtable->bindings= bindings;
    }
  elements= asVector(vtable->bindings)->elements;
  memmove(elements + index + 1, elements + index, (vtable->tally - index) * sizeof(oop));
  elements[index]= element;
  vtable->tally++;
}

static oop findKey(oop table, oop key)
{
  oop *assocs= asVector(asVtable(table)->bindings)->elements;
  size_t i;
  for (i= asVtable(table)->tally;  i--;)
    if (asAssoc(assocs[i])->key == key) return assocs[i];
  return 0;
}

oop _libid_intern(const char *string)
{
  oop *selectors= asVector(asVtable(selectorTable)->bindings)->elements;
  size_t low= 0, high= asVtable(selectorTable)->tally;
  oop selector= 0;
  while (low < high)
    {
      size_t mid= (low + high) / 2;
      int order= strcmp(asSelector(selectors[mid])->elements, string);
      if (!order) return selectors[mid];
      if (order < 0) low= mid + 1;  else high= mid;
    }
  selector= newSelector(string);
  insert(selectorTable, low, selector);
  return selector;
}

int _libid_isExported(const char *name)			{ return !!findKey(objectTable, _libid_intern(name)); }

oop _libid_export(const char *name, oop value)
{
  oop key= _libid_intern(name);
  oop assoc= findKey(objectTable, key);
  if (assoc)
    asAssoc(assoc)->value= value;
  else
    insert(objectTable, asVtable(objectTable)->tally, newAssoc(key, value));
  return value;
}

oop _libid_import(const char *name)
{
  oop assoc= findKey(objectTable, _libid_intern(name));
  if (!assoc) fatal("import: undefined name: ", name);
  return asAssoc(assoc)->value;
}

/* ---- method cache ---- */

static struct entry { oop vtable, selector, closure; } cache[cacheSize];

static struct entry *cacheEntry(oop vtable, oop selector)
{
  return cache + ((((uintptr_t)vtable << 2) ^ ((uintptr_t)selector >> 3)) & (cacheSize - 1));
}

void _libid_flush(oop selector)
{
  static const struct entry empty;
  size_t i;
  for (i= 0;  i < cacheSize;  ++i)
    if (!selector || cache[i].selector == selector) cache[i]= empty;
}

/* ---- binding ---- */

static oop vtable__lookup_(oop closure, oop state, oop self, oop selector)
{
  oop vtable= state;
  for (;  vtable;  vtable= asVtable(vtable)->delegate)
    {
      oop assoc= findKey(vtable, selector);
      if (assoc) return assoc;
    }
  return 0;
}

/* Lookup is itself a send, so that a family can supply its own.  Only the
 * search for #lookup: is done directly, which is what ends the recursion. */

static oop find(oop selector, oop receiver)
{
  oop vtable= _libid_vtable(receiver);
  struct entry *entry= cacheEntry(vtable, selector);
  oop assoc= 0;
  if (!vtable) fatalSend(receiver, " has no vtable; cannot send ", selector);
  if (entry->vtable == vtable && entry->selector == selector) return entry->closure;
  assoc= selector == s_lookup_
    ? vtable__lookup_(0, vtable, vtable, selector)
    : _libid_send1(s_lookup_, vtable, selector);
  if (!assoc) return 0;
  require(assoc, assocVtable, "lookup: must answer an _assoc or nil, not ");
  require(asAssoc(assoc)->value, closureVtable, "lookup: found a method that is not a _closure but ");
  entry->vtable= vtable;
  entry->selector= selector;
  entry->closure= asAssoc(assoc)->value;
  return entry->closure;
}

/* The answer to #doesNotUnderstand: is a closure to call in place of the
 * missing method.  It receives the original arguments. */

static oop notUnderstood(oop selector, oop receiver)
{
  if (selector != s_doesNotUnderstand_)
    {
      oop closure= _libid_send1(s_doesNotUnderstand_, receiver, selector);
      if (isKindOf(closure, closureVtable)) return closure;
    }
  fatalSend(receiver, " does not understand ", selector);
}

oop _libid_bind(oop selector, oop receiver)
{
  oop closure= find(selector, receiver);
  return closure ? closure : notUnderstood(selector, receiver);
}

struct __lookup _libid_bind2(oop selector, oop receiver)
{
  oop fragment= receiver;
  do {
    oop closure= find(selector, fragment);
    if (closure) return (struct __lookup){ closure, fragment };
    fragment= _libid_send0(s__delegate, fragment);
  } while (fragment);
  return (struct __lookup){ notUnderstood(selector, receiver), receiver };
}

/* ---- calling ---- */

static int accepts(oop closure, int count)		{ return asClosure(closure)->arity == count; }
static _code_t code(oop closure)			{ return asClosure(closure)->method; }

static oop collect(oop closure, oop state, oop self, int count, const oop *arguments)
{
  if (!accepts(closure, collects)) fatal("wrong number of arguments for a method of ", familyName(self));
  return ((_method1_t)code(closure))(closure, state, self, _libid_vector((size_t)count, arguments));
}

oop _libid_call0(oop closure, oop state, oop self)
{
  if (accepts(closure, 0)) return ((_method0_t)code(closure))(closure, state, self);
  return collect(closure, state, self, 0, 0);
}

oop _libid_call1(oop closure, oop state, oop self, oop a)
{
  if (accepts(closure, 1)) return ((_method1_t)code(closure))(closure, state, self, a);
  return collect(closure, state, self, 1, (oop[]){ a });
}

oop _libid_call2(oop closure, oop state, oop self, oop a, oop b)
{
  if (accepts(closure, 2)) return ((_method2_t)code(closure))(closure, state, self, a, b);
  return collect(closure, state, self, 2, (oop[]){ a, b });
}

oop _libid_call3(oop closure, oop state, oop self, oop a, oop b, oop c)
{
  if (accepts(closure, 3)) return ((_method3_t)code(closure))(closure, state, self, a, b, c);
  return collect(closure, state, self, 3, (oop[]){ a, b, c });
}

oop _libid_call4(oop closure, oop state, oop self, oop a, oop b, oop c, oop d)
{
  if (accepts(closure, 4)) return ((_method4_t)code(closure))(closure, state, self, a, b, c, d);
  return collect(closure, state, self, 4, (oop[]){ a, b, c, d });
}

oop _libid_call5(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e)
{
  if (accepts(closure, 5)) return ((_method5_t)code(closure))(closure, state, self, a, b, c, d, e);
  return collect(closure, state, self, 5, (oop[]){ a, b, c, d, e });
}

oop _libid_call6(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f)
{
  if (accepts(closure, 6)) return ((_method6_t)code(closure))(closure, state, self, a, b, c, d, e, f);
  return collect(closure, state, self, 6, (oop[]){ a, b, c, d, e, f });
}

oop _libid_call7(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g)
{
  if (accepts(closure, 7)) return ((_method7_t)code(closure))(closure, state, self, a, b, c, d, e, f, g);
  return collect(closure, state, self, 7, (oop[]){ a, b, c, d, e, f, g });
}

oop _libid_call8(oop closure, oop state, oop self, oop a, oop b, oop c, oop d, oop e, oop f, oop g, oop h)
{
  if (accepts(closure, 8)) return ((_method8_t)code(closure))(closure, state, self, a, b, c, d, e, f, g, h);
  return collect(closure, state, self, 8, (oop[]){ a, b, c, d, e, f, g, h });
}

oop _libid_apply(oop closure, oop state, oop self, oop arguments)
{
  oop *v= 0;
  require(arguments, vectorVtable, "apply: expected a _vector, not ");
  if (accepts(closure, collects)) return ((_method1_t)code(closure))(closure, state, self, arguments);
  v= asVector(arguments)->elements;
  switch (asVector(arguments)->size)
    {
    case 0: return _libid_call0(closure, state, self);
    case 1: return _libid_call1(closure, state, self, v[0]);
    case 2: return _libid_call2(closure, state, self, v[0], v[1]);
    case 3: return _libid_call3(closure, state, self, v[0], v[1], v[2]);
    case 4: return _libid_call4(closure, state, self, v[0], v[1], v[2], v[3]);
    case 5: return _libid_call5(closure, state, self, v[0], v[1], v[2], v[3], v[4]);
    case 6: return _libid_call6(closure, state, self, v[0], v[1], v[2], v[3], v[4], v[5]);
    case 7: return _libid_call7(closure, state, self, v[0], v[1], v[2], v[3], v[4], v[5], v[6]);
    case 8: return _libid_call8(closure, state, self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7]);
    }
  fatal("wrong number of arguments for a method of ", familyName(self));
}

/* ---- sending ---- */

oop _libid_send0(oop selector, oop receiver)
{
  return _libid_call0(_libid_bind(selector, receiver), receiver, receiver);
}

oop _libid_send1(oop selector, oop receiver, oop a)
{
  return _libid_call1(_libid_bind(selector, receiver), receiver, receiver, a);
}

oop _libid_send2(oop selector, oop receiver, oop a, oop b)
{
  return _libid_call2(_libid_bind(selector, receiver), receiver, receiver, a, b);
}

oop _libid_send3(oop selector, oop receiver, oop a, oop b, oop c)
{
  return _libid_call3(_libid_bind(selector, receiver), receiver, receiver, a, b, c);
}

oop _libid_send4(oop selector, oop receiver, oop a, oop b, oop c, oop d)
{
  return _libid_call4(_libid_bind(selector, receiver), receiver, receiver, a, b, c, d);
}

oop _libid_send5(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e)
{
  return _libid_call5(_libid_bind(selector, receiver), receiver, receiver, a, b, c, d, e);
}

oop _libid_send6(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e, oop f)
{
  return _libid_call6(_libid_bind(selector, receiver), receiver, receiver, a, b, c, d, e, f);
}

oop _libid_send7(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e, oop f, oop g)
{
  return _libid_call7(_libid_bind(selector, receiver), receiver, receiver, a, b, c, d, e, f, g);
}

oop _libid_send8(oop selector, oop receiver, oop a, oop b, oop c, oop d, oop e, oop f, oop g, oop h)
{
  return _libid_call8(_libid_bind(selector, receiver), receiver, receiver, a, b, c, d, e, f, g, h);
}

/* ---- types and objects ---- */

oop _libid_proto(oop base, size_t size)
{
  if (size > INTPTR_MAX) fatal("object too large", "");
  return _libid_send1(s__delegated_, base ? base : _object, _libid_integer((intptr_t)size));
}

oop _libid_alloc(oop type, size_t size)			{ return allocate(_libid_vtable(type), size); }

void _libid_method(oop type, oop selector, oop closure)
{
  _libid_send2(s_methodAt_put_, _libid_vtable(type), selector, closure);
}

/* ---- non-local return ---- */

static oop nlresult;

oop _libid_nlresult(void)				{ return nlresult; }

_Noreturn void _libid_nlreturn(jmp_buf *target, oop result)
{
  nlresult= result;
  longjmp(*target, 1);
}

/* ---- debugging ---- */

static void (*enterHook)(size_t frame);
static void (*lineHook )(size_t frame);
static void (*leaveHook)(size_t frame);

void _libid_useDebugger(void (*enter)(size_t frame), void (*line)(size_t frame), void (*leave)(size_t frame))
{
  enterHook= enter;
  lineHook= line;
  leaveHook= leave;
}

size_t _libid_enter(struct __methodinfo *info)
{
  size_t frame= 0;
  if (depth == maxDepth)
    {
      size_t size= maxDepth ? maxDepth * 2 : 128;
      struct frame *larger= realloc(frames, size * sizeof(struct frame));
      if (!larger) fatal("out of memory", "");
      frames= larger;
      maxDepth= size;
    }
  frame= depth++;
  frames[frame]= (struct frame){ info, info->line };
  if (enterHook) enterHook(frame);
  return frame;
}

static void unwind(size_t size)
{
  while (depth > size)
    {
      if (leaveHook) leaveHook(depth - 1);
      --depth;
    }
}

/* Only the newest method that still runs can call these, so any frame above
 * its own belongs to a method that a non-local return has abandoned. */

void _libid_line(size_t frame, int line)
{
  unwind(frame + 1);
  frames[frame].line= line;
  if (lineHook) lineHook(frame);
}

void _libid_leave(size_t frame)				{ unwind(frame); }

struct __methodinfo *_libid_methodAt(size_t offset)	{ return offset < depth ? frames[depth - offset - 1].info : 0; }
int _libid_lineAt(size_t offset)			{ return offset < depth ? frames[depth - offset - 1].line : -1; }

char *_libid_backtrace(void)
{
  char *text= 0, *result= 0;
  size_t size= 0;
  FILE *stream= open_memstream(&text, &size);
  if (!stream) fatal("out of memory", "");
  printFrames(stream);
  if (fclose(stream)) fatal("out of memory", "");
  result= _libid_balloc(size + 1);
  memcpy(result, text, size);
  free(text);
  return result;
}

static struct __methodinfo *infoList;

struct __methodinfo *_libid_infoList(void)		{ return infoList; }

void _libid_infos(struct __methodinfo *first)
{
  struct __methodinfo **link= &infoList;
  while (*link && *link != first) link= &(*link)->next;
  *link= first;
}

/* ---- libraries ---- */

static void (*findInit(void *library, const char *name))(void)
{
  void (*init)(void)= 0;
  void *address= library ? dlsym(library, name) : 0;
  memcpy(&init, &address, sizeof(init));	/* ISO C has no cast from void * to a function pointer */
  return init;
}

static void *openLibrary(const char *directory, const char *fileName)
{
  size_t size= strlen(directory) + strlen(fileName) + sizeof(".so");
  char *path= malloc(size);
  void *library= 0;
  if (!path) fatal("out of memory", "");
  strcpy(path, directory);
  strcat(path, fileName);
  strcat(path, ".so");
  library= dlopen(path, RTLD_LAZY | RTLD_GLOBAL);
  free(path);
  return library;
}

void _libid_load(const char *fileName, const char *initName)
{
  const char *directory= getenv("IDC_LIBDIR");
  void *library= 0;
  void (*init)(void)= findInit(dlopen(0, RTLD_LAZY | RTLD_GLOBAL), initName);
  if (!init)
    {
      library= openLibrary("", fileName);
      if (!library) library= openLibrary("./", fileName);
      if (!library && directory) library= openLibrary(directory, fileName);
      if (!library) fatal("cannot load library: ", fileName);
      init= findInit(library, "__id__init__");
    }
  if (!init) fatal("no __id__init__ in library: ", fileName);
  init();
}

/* ---- intrinsic methods ---- */

static oop object___vtable(oop closure, oop state, oop self)	{ return _libid_vtable(self); }
static oop object___delegate(oop closure, oop state, oop self)	{ return 0; }

static oop object___delegated_(oop closure, oop state, oop self, oop size)
{
  oop vtable= _libid_vtable(self);
  return allocate(newVtable(_libid_vtable(vtable), vtable), sizeValue(size));
}

static oop object___delegated(oop closure, oop state, oop self)
{
  return object___delegated_(closure, state, self, _libid_integer(0));
}

static oop object___beTagType(oop closure, oop state, oop self)	{ return tagVtable= _libid_vtable(self); }
static oop object___beNilType(oop closure, oop state, oop self)	{ return nilVtable= _libid_vtable(self); }

static oop object___import_initName_(oop closure, oop state, oop self, oop fileName, oop initName)
{
  require(fileName, selectorVtable, "_import:initName: expected a _selector, not ");
  require(initName, selectorVtable, "_import:initName: expected a _selector, not ");
  _libid_load(asSelector(fileName)->elements, asSelector(initName)->elements);
  return self;
}

static oop object__doesNotUnderstand_(oop closure, oop state, oop self, oop selector)
{
  require(selector, selectorVtable, "doesNotUnderstand: expected a _selector, not ");
  fatalSend(self, " does not understand ", selector);
}

static oop vtable__init(oop closure, oop state, oop self)
{
  asVtable(state)->tally= 0;
  asVtable(state)->bindings= _libid_vector(initialBindings, 0);
  asVtable(state)->delegate= 0;
  return self;
}

static oop vtable___alloc_(oop closure, oop state, oop self, oop size)	{ return allocate(self, sizeValue(size)); }
static oop vtable__delegated(oop closure, oop state, oop self)		{ return newVtable(_libid_vtable(self), self); }
static oop vtable__findKeyOrNil_(oop closure, oop state, oop self, oop key)	{ return findKey(state, key); }

static oop vtable__flush(oop closure, oop state, oop self)
{
  _libid_flush(0);
  return self;
}

static oop vtable__methodAt_put_(oop closure, oop state, oop self, oop selector, oop method)
{
  oop assoc= 0;
  require(selector, selectorVtable, "methodAt:put: expected a _selector, not ");
  require(method, closureVtable, "methodAt:put: expected a _closure, not ");
  assoc= findKey(state, selector);
  if (assoc)
    asAssoc(assoc)->value= method;
  else
    insert(state, asVtable(state)->tally, newAssoc(selector, method));
  _libid_flush(selector);
  return method;
}

/* ---- start-up ---- */

static void install(oop vtable, const char *name, oop closure)
{
  _libid_send2(s_methodAt_put_, vtable, _libid_intern(name), closure);
}

static oop intrinsicType(oop *vtable, size_t size)
{
  *vtable= newVtable(vtableVtable, objectVtable);
  return allocate(*vtable, size);
}

void _libid_init(void)
{
  oop selector, assoc, closure, vector, vtable;

  if (_object) return;

  /* The first vtable is its own vtable.  The first two vtables own vectors
   * that are older than the vtable for vectors. */

  vtableVtable= newVtable(0, 0);
  setVtable(vtableVtable, vtableVtable);
  vectorVtable= newVtable(vtableVtable, 0);
  setVtable(asVtable(vtableVtable)->bindings, vectorVtable);
  setVtable(asVtable(vectorVtable)->bindings, vectorVtable);

  objectVtable= newVtable(vtableVtable, 0);
  asVtable(vtableVtable)->delegate= objectVtable;
  asVtable(vectorVtable)->delegate= objectVtable;

  selectorTable= newVtable(vtableVtable, 0);
  objectTable= newVtable(vtableVtable, 0);

  _object=  allocate(objectVtable, 0);
  vtable=   newVtable(vtableVtable, 0);
  vector=   _libid_vector(0, 0);
  selector= intrinsicType(&selectorVtable, sizeof(struct t__selector));
  assoc=    intrinsicType(&assocVtable,	   sizeof(struct t__assoc));
  closure=  intrinsicType(&closureVtable,  sizeof(struct t__closure));
  asSelector(selector)->elements= _libid_balloc(1);

  s_lookup_=		 _libid_intern("lookup:");
  s_methodAt_put_=	 _libid_intern("methodAt:put:");
  s_doesNotUnderstand_=	 _libid_intern("doesNotUnderstand:");
  s__delegate=		 _libid_intern("_delegate");
  s__delegated_=	 _libid_intern("_delegated:");

  /* A send needs #lookup:, and an installation needs #methodAt:put:, so
   * these two are installed by direct calls.  The rest use sends. */

  vtable__methodAt_put_(0, vtableVtable, vtableVtable, s_lookup_,	_libid_closure1(vtable__lookup_, 0));
  vtable__methodAt_put_(0, vtableVtable, vtableVtable, s_methodAt_put_, _libid_closure2(vtable__methodAt_put_, 0));

  install(objectVtable, "_vtable",	      _libid_closure0(object___vtable, 0));
  install(objectVtable, "_delegate",	      _libid_closure0(object___delegate, 0));
  install(objectVtable, "_delegated",	      _libid_closure0(object___delegated, 0));
  install(objectVtable, "_delegated:",	      _libid_closure1(object___delegated_, 0));
  install(objectVtable, "_beTagType",	      _libid_closure0(object___beTagType, 0));
  install(objectVtable, "_beNilType",	      _libid_closure0(object___beNilType, 0));
  install(objectVtable, "_import:initName:",  _libid_closure2(object___import_initName_, 0));
  install(objectVtable, "doesNotUnderstand:", _libid_closure1(object__doesNotUnderstand_, 0));
  install(vtableVtable, "init",		      _libid_closure0(vtable__init, 0));
  install(vtableVtable, "_alloc:",	      _libid_closure1(vtable___alloc_, 0));
  install(vtableVtable, "delegated",	      _libid_closure0(vtable__delegated, 0));
  install(vtableVtable, "findKeyOrNil:",      _libid_closure1(vtable__findKeyOrNil_, 0));
  install(vtableVtable, "flush",	      _libid_closure0(vtable__flush, 0));

  _libid_export("_object",   _object);
  _libid_export("_selector", selector);
  _libid_export("_assoc",    assoc);
  _libid_export("_closure",  closure);
  _libid_export("_vector",   vector);
  _libid_export("_vtable",   vtable);
}
