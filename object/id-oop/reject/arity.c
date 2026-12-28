/* A method installed with the wrong number of arguments.  It must not compile. */
#include "../id.h"
oop method(oop closure, oop state, oop self, oop a);
oop install(void)			{ return _libid_closure2(method, 0); }
