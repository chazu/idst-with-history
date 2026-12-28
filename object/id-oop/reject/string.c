/* A C string as an argument.  It must not compile. */
#include "../id.h"
oop send(oop selector, oop receiver)	{ return _libid_send1(selector, receiver, "raw"); }
