#ifndef _SETJMP_H_
#define _SETJMP_H_

#if defined(__i386)
typedef struct _jmp_buf { int ebx, esp, edp, esi, edi, eip; } jmp_buf[1];
#else
# error architecture not supported
#endif

extern int  setjmp(jmp_buf env);
extern void longjmp(jmp_buf env, int val);

#endif /* _SETJMP_H_ */
