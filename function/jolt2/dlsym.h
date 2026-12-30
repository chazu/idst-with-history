#ifndef __dlsym_h
#define __dlsym_h

#if defined(WIN32)
# define RTLD_DEFAULT	0
# define RTLD_LAZY	0
# define RTLD_NOW	0
# define RTLD_GLOBAL	0
#else
# include <dlfcn.h>
#endif

/* Jolt calls all C functions in the same way: the first eight arguments are in
 * registers.  On Apple arm64 a function with "..." expects its variable
 * arguments on the stack.  So jolt_dlsym() replaces the functions below with
 * functions that have a fixed number of arguments: up to 16 variable ones.
 * They also extend the sign of an int result to a word.
 */

/* The static code of jolt3 has no _libid, and defines this name. */

#ifndef JOLT_DLSYM
# define JOLT_DLSYM	_libid->dlsym
#endif

#if defined(__APPLE__) && defined(__aarch64__)

# include <stdio.h>
# include <fcntl.h>
# include <sys/ioctl.h>

# define JOLT_PARAMS	long a, long b, long c, long d, long e, long f, long g, long h, \
			long i, long j, long k, long l, long m, long n, long o, long p
# define JOLT_ARGS	a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p

static long jolt_printf  (const char *format, JOLT_PARAMS)			{ return printf(format, JOLT_ARGS); }
static long jolt_fprintf (FILE *file, const char *format, JOLT_PARAMS)		{ return fprintf(file, format, JOLT_ARGS); }
static long jolt_sprintf (char *buf, const char *format, JOLT_PARAMS)		{ return sprintf(buf, format, JOLT_ARGS); }
static long jolt_snprintf(char *buf, size_t size, const char *format, JOLT_PARAMS) { return snprintf(buf, size, format, JOLT_ARGS); }
static long jolt_scanf   (const char *format, JOLT_PARAMS)			{ return scanf(format, JOLT_ARGS); }
static long jolt_fscanf  (FILE *file, const char *format, JOLT_PARAMS)		{ return fscanf(file, format, JOLT_ARGS); }
static long jolt_sscanf  (const char *buf, const char *format, JOLT_PARAMS)	{ return sscanf(buf, format, JOLT_ARGS); }
static long jolt_open    (const char *path, int flags, long mode)		{ return open(path, flags, mode); }
static long jolt_fcntl   (int fd, int command, long arg)			{ return fcntl(fd, command, arg); }
static long jolt_ioctl   (int fd, unsigned long request, long arg)		{ return ioctl(fd, request, arg); }

static void *jolt_dlsym(void *handle, const char *name)
{
  void *address= JOLT_DLSYM(handle, name);
# define JOLT_REPLACE(FUNCTION)	if (address == (void *)FUNCTION) return (void *)jolt_##FUNCTION
  JOLT_REPLACE(printf);
  JOLT_REPLACE(fprintf);
  JOLT_REPLACE(sprintf);
  JOLT_REPLACE(snprintf);
  JOLT_REPLACE(scanf);
  JOLT_REPLACE(fscanf);
  JOLT_REPLACE(sscanf);
  JOLT_REPLACE(open);
  JOLT_REPLACE(fcntl);
  JOLT_REPLACE(ioctl);
# undef JOLT_REPLACE
  return address;
}

#else

# define jolt_dlsym	JOLT_DLSYM

#endif

#endif /* __dlsym_h */
