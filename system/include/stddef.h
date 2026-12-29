#ifndef _STDDEF_H_
#define _STDDEF_H_

#include <sys/types.h>

typedef __PTRDIFF_TYPE__ ptrdiff_t;

#ifndef NULL
# define NULL	(0)
#endif

#define offsetof(type, member)	__builtin_offsetof(type, member)

#endif /* _STDDEF_H_ */
