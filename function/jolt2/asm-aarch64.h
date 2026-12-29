/* asm-aarch64.h -- instruction encodings for 64-bit ARM
 *
 * The code goes to a buffer.  asm_pc is the address at which the current
 * instruction will run, not the address at which it is stored.
 */

#ifndef __asm_aarch64_h
#define __asm_aarch64_h

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef uint32_t insn;

static int       asm_pass;	/* 0: find the size and the labels, 2: store the code */
static uintptr_t asm_pc;
static uintptr_t asm_base;	/* the address of the first instruction */
static insn     *asm_buffer;

enum { SCRATCH= 16, FP= 29, SP= 31, ZR= 31 };	/* SP or ZR: the instruction decides */

enum { EQ= 0, NE= 1, GE= 10, LT= 11, GT= 12, LE= 13 };

static void asmFail(const char *message)
{
  fprintf(stderr, "asm-aarch64: %s\n", message);
  abort();
}

static void asmInsn(insn i)
{
  if (asm_pass) asm_buffer[(asm_pc - asm_base) / 4]= i;
  asm_pc += 4;
}

static void asmRRR(insn op, long rd, long rn, long rm)	{ asmInsn(op | rm << 16 | rn << 5 | rd); }

#define ADDrrr(D, N, M)		asmRRR(0x8b000000, D, N, M)
#define SUBrrr(D, N, M)		asmRRR(0xcb000000, D, N, M)
#define ANDrrr(D, N, M)		asmRRR(0x8a000000, D, N, M)
#define ORRrrr(D, N, M)		asmRRR(0xaa000000, D, N, M)
#define EORrrr(D, N, M)		asmRRR(0xca000000, D, N, M)
#define MULrrr(D, N, M)		asmRRR(0x9b007c00, D, N, M)
#define SDIVrrr(D, N, M)	asmRRR(0x9ac00c00, D, N, M)
#define LSLrrr(D, N, M)		asmRRR(0x9ac02000, D, N, M)
#define LSRrrr(D, N, M)		asmRRR(0x9ac02400, D, N, M)
#define ASRrrr(D, N, M)		asmRRR(0x9ac02800, D, N, M)
#define MSUBrrrr(D, N, M, A)	asmRRR(0x9b008000 | (A) << 10, D, N, M)		/* D = A - N * M */
#define MVNrr(D, M)		asmRRR(0xaa200000, D, ZR, M)
#define NEGrr(D, M)		SUBrrr(D, ZR, M)
#define CMPrr(N, M)		asmRRR(0xeb000000, ZR, N, M)
#define CMPri0(N)		asmInsn(0xf1000000 | (N) << 5 | ZR)
#define CSETr(D, COND)		asmInsn(0x9a9f07e0 | ((COND) ^ 1) << 12 | (D))
#define MOVrr(D, M)		ORRrrr(D, ZR, M)				/* not for SP */
#define BRr(N)			asmInsn(0xd61f0000 | (N) << 5)
#define BLRr(N)			asmInsn(0xd63f0000 | (N) << 5)

static void asmMovWide(insn op, long rd, int half, unsigned long value)
{
  asmInsn(op | half << 21 | ((value >> (16 * half)) & 0xffff) << 5 | rd);
}

/* an address that is different in the two passes: always four instructions */

static void MOVrp(long rd, unsigned long value)
{
  int half;
  asmMovWide(0xd2800000, rd, 0, value);
  for (half= 1;  half < 4;  ++half) asmMovWide(0xf2800000, rd, half, value);
}

/* a constant: as few instructions as movz or movn, and movk, allow */

static void MOVri(long rd, unsigned long value)
{
  int half, zeros= 0, ones= 0, first= 1;
  unsigned long skip;
  for (half= 0;  half < 4;  ++half)
    {
      unsigned long bits= (value >> (16 * half)) & 0xffff;
      zeros += (bits == 0);
      ones  += (bits == 0xffff);
    }
  skip= ones > zeros ? 0xffff : 0;
  for (half= 0;  half < 4;  ++half)
    if (((value >> (16 * half)) & 0xffff) != skip)
      {
	if (!first)	asmMovWide(0xf2800000, rd, half,  value);	/* movk */
	else if (skip)	asmMovWide(0x92800000, rd, half, ~value);	/* movn */
	else		asmMovWide(0xd2800000, rd, half,  value);	/* movz */
	first= 0;
      }
  if (first) asmMovWide(skip ? 0x92800000 : 0xd2800000, rd, 0, 0);
}

static void ADDrri(long rd, long rn, long value)	/* also for SP */
{
  insn op= value < 0 ? 0xd1000000 : 0x91000000;
  if (value < 0) value= -value;
  if (value < 0x1000)
    asmInsn(op | value << 10 | rn << 5 | rd);
  else if (value < 0x1000000)
    {
      asmInsn(op | 1 << 22 | (value >> 12) << 10 | rn << 5 | rd);
      if (value & 0xfff) asmInsn(op | (value & 0xfff) << 10 | rd << 5 | rd);
    }
  else
    asmFail("offset too large");
}

/* op is the form with an unsigned offset, which is a multiple of the size */

static void asmMem(insn op, int size, long rt, long rn, long offset)
{
  if (offset < 0 || offset % size || offset / size > 0xfff)
    {
      ADDrri(SCRATCH, rn, offset);
      rn= SCRATCH;
      offset= 0;
    }
  asmInsn(op | (offset / size) << 10 | rn << 5 | rt);
}

#define LDRrm(T, N, OFF)	asmMem(0xf9400000, 8, T, N, OFF)
#define LDRSWrm(T, N, OFF)	asmMem(0xb9800000, 4, T, N, OFF)
#define LDRSHrm(T, N, OFF)	asmMem(0x79800000, 2, T, N, OFF)
#define LDRSBrm(T, N, OFF)	asmMem(0x39800000, 1, T, N, OFF)
#define STRrm(T, N, OFF)	asmMem(0xf9000000, 8, T, N, OFF)
#define STRWrm(T, N, OFF)	asmMem(0xb9000000, 4, T, N, OFF)
#define STRHrm(T, N, OFF)	asmMem(0x79000000, 2, T, N, OFF)
#define STRBrm(T, N, OFF)	asmMem(0x39000000, 1, T, N, OFF)

static long asmDistance(uintptr_t label, int bits)	/* in instructions */
{
  long distance= (long)(label - asm_pc) / 4;
  if (!asm_pass) return 0;				/* the label may be unknown */
  if (distance < -(1L << (bits - 1)) || distance >= (1L << (bits - 1))) asmFail("branch too long");
  return distance & ((1L << bits) - 1);
}

#define Bl(L)			asmInsn(0x14000000 | asmDistance(L, 26))
#define CBZrl(T, L)		asmInsn(0xb4000000 | asmDistance(L, 19) << 5 | (T))
#define CBNZrl(T, L)		asmInsn(0xb5000000 | asmDistance(L, 19) << 5 | (T))

static void asmEnter(void)
{
  asmInsn(0xa9bf7bfd);		/* stp x29,x30,[sp,#-16]!	*/
  asmInsn(0x910003fd);		/* mov x29,sp			*/
}

static void asmLeave(void)
{
  asmInsn(0x910003bf);		/* mov sp,x29			*/
  asmInsn(0xa8c17bfd);		/* ldp x29,x30,[sp],#16		*/
  asmInsn(0xd65f03c0);		/* ret				*/
}

#endif /* __asm_aarch64_h */
