/* code-memory.h -- memory for generated machine code
 *
 * Current systems do not execute code in memory from malloc().  This
 * allocates executable regions, and divides them into blocks.
 *
 * On Apple arm64, a thread can either write to the region or execute it.  So
 * the only way to write is code_write(), and no generated code runs in it.
 */

#ifndef __code_memory_h
#define __code_memory_h

#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(WIN32)
# include <windows.h>
#else
# include <sys/mman.h>
#endif

#if defined(__APPLE__) && defined(__aarch64__)
# include <pthread.h>
# include <libkern/OSCacheControl.h>
# define CODE_MAP_FLAGS		(MAP_PRIVATE | MAP_ANON | MAP_JIT)
#elif !defined(WIN32)
# if !defined(MAP_ANONYMOUS)
#  define MAP_ANONYMOUS		MAP_ANON
# endif
# define CODE_MAP_FLAGS		(MAP_PRIVATE | MAP_ANONYMOUS)
#endif

#define CODE_REGION_SIZE	(1024 * 1024)
#define CODE_ALIGN		16	/* also the size of the header, which has the size of the block */

struct code_free { char *address;  size_t size;  struct code_free *next; };

static struct code_free *code_freeList= 0;	/* in the order of the addresses */

static void code_write(void *to, const void *from, size_t size)
{
#if defined(__APPLE__) && defined(__aarch64__)
  pthread_jit_write_protect_np(0);
  memcpy(to, from, size);
  pthread_jit_write_protect_np(1);
  sys_icache_invalidate(to, size);
#else
  memcpy(to, from, size);
  __builtin___clear_cache((char *)to, (char *)to + size);
#endif
}

static void code_release(char *address, size_t size)
{
  struct code_free **link= &code_freeList, *node, *next;
  while (*link && (*link)->address + (*link)->size < address) link= &(*link)->next;
  node= *link;
  if (node && node->address + node->size == address)
    node->size += size;
  else
    {
      if (!(node= malloc(sizeof(*node)))) { perror("malloc");  exit(1); }
      node->address= address;
      node->size= size;
      node->next= *link;
      *link= node;
    }
  if ((next= node->next) && node->address + node->size == next->address)
    {
      node->size += next->size;
      node->next= next->next;
      free(next);
    }
}

static void *code_allocate(size_t size)
{
  struct code_free **link, *node;
  char *block;
  size= (size + CODE_ALIGN + CODE_ALIGN - 1) & ~(size_t)(CODE_ALIGN - 1);
  for (link= &code_freeList;  *link && (*link)->size < size;  link= &(*link)->next);
  if (!*link)
    {
      size_t regionSize= (size + CODE_REGION_SIZE - 1) / CODE_REGION_SIZE * CODE_REGION_SIZE;
#    if defined(WIN32)
      char *region= VirtualAlloc(0, regionSize, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
      if (!region)
#    else
      char *region= mmap(0, regionSize, PROT_READ | PROT_WRITE | PROT_EXEC, CODE_MAP_FLAGS, -1, 0);
      if (region == MAP_FAILED)
#    endif
	{
	  perror("cannot allocate memory for code");
	  exit(1);
	}
      code_release(region, regionSize);
      return code_allocate(size - CODE_ALIGN);
    }
  node= *link;
  block= node->address;
  node->address += size;
  if (!(node->size -= size))
    {
      *link= node->next;
      free(node);
    }
  code_write(block, &size, sizeof(size));
  return block + CODE_ALIGN;
}

static void code_free(void *code)
{
  char *block= (char *)code - CODE_ALIGN;
  code_release(block, *(size_t *)block);
}

#endif /* __code_memory_h */
