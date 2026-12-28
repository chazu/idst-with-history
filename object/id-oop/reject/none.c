/* The correct version of the other files here.  It must compile. */
#include "../id.h"
oop method(oop closure, oop state, oop self, oop a);
oop send(oop selector, oop receiver)	{ return _libid_send1(selector, receiver, _libid_integer(42)); }
oop install(void)			{ return _libid_closure1(method, 0); }
