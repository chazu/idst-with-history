/* A method that answers a raw value.  It must not compile. */
#include "../id.h"
size_t method(oop closure, oop state, oop self);
oop install(void)			{ return _libid_closure0(method, 0); }
