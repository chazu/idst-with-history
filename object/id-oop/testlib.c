/* testlib.c -- a library that test.c loads with #_import:initName: */

#include "id.h"

static struct __methodinfo initInfo=  { "__id__init__", "<initialisation>", "testlib.c", 0, 0, 0 };
static struct __methodinfo twiceInfo= { "twice:", "Library", "testlib.c", 8, &initInfo, 0 };

static oop twice_(oop closure, oop state, oop self, oop a)
{
  size_t frame= _libid_enter(&twiceInfo);
  oop result= _libid_integer(_libid_integerValue(a) * 2);
  _libid_leave(frame);
  return result;
}

void __id__init__(void);

void __id__init__(void)
{
  size_t frame= _libid_enter(&initInfo);
  oop Library= _libid_export("Library", _libid_proto(0, 0));
  _libid_infos(&twiceInfo);
  _libid_method(Library, _libid_intern("twice:"), _libid_closure1(twice_, 0));
  _libid_leave(frame);
}
