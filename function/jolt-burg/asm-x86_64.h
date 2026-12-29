/* asm-x86_64.h -- instruction encodings for 64-bit x86
 *
 * The code goes to a buffer.  asm_pc is the address at which the current
 * instruction will run, not the address at which it is stored.
 */

#ifndef __asm_x86_64_h
#define __asm_x86_64_h

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static int	      asm_pass;	/* 0: find the size and the labels, 2: store the code */
static uintptr_t      asm_pc;
static uintptr_t      asm_base;	/* the address of the first instruction */
static unsigned char *asm_buffer;

enum { RAX= 0, RCX= 1, RDX= 2, RSP= 4, RBP= 5 };

enum { EQ= 4, NE= 5, LT= 12, GE= 13, LE= 14, GT= 15 };		/* condition codes */

static void asmFail(const char *message)
{
  fprintf(stderr, "asm-x86_64: %s\n", message);
  abort();
}

static void asmByte(int b)
{
  if (asm_pass) asm_buffer[asm_pc - asm_base]= (unsigned char)b;
  ++asm_pc;
}

static void asmBytes(unsigned long value, int size)	/* low byte first */
{
  while (size--)
    {
      asmByte((int)(value & 0xff));
      value >>= 8;
    }
}

/* W is 8 for a 64-bit operation, or 0.  The prefix is always present, because
 * the low bytes of rsi and rdi need it. */

static void asmRex(int w, long reg, long rm)	{ asmByte((int)(0x40 | w | (reg >> 3) << 2 | rm >> 3)); }

/* register to register: reg and rm are the names of the fields in the ModRM byte */

static void asmModRR(long reg, long rm)		{ asmByte((int)(0xc0 | (reg & 7) << 3 | (rm & 7))); }

static void asmRR(int op, long reg, long rm)
{
  asmRex(8, reg, rm);
  if (op > 0xff) asmByte(op >> 8);
  asmByte(op & 0xff);
  asmModRR(reg, rm);
}

/* register and memory at base + offset */

static void asmModRM(long reg, long base, long offset)
{
  int mod= offset == 0 && (base & 7) != RBP ? 0 : offset == (signed char)offset ? 1 : 2;
  if (offset != (int)offset) asmFail("offset too large");
  asmByte((int)(mod << 6 | (reg & 7) << 3 | (base & 7)));
  if ((base & 7) == RSP) asmByte(0x24);				/* no index register */
  if (mod) asmBytes((unsigned long)offset, mod == 1 ? 1 : 4);
}

static void asmRM(int prefix, int w, int op, long reg, long base, long offset)
{
  if (prefix) asmByte(prefix);
  asmRex(w, reg, base);
  if (op > 0xff) asmByte(op >> 8);
  asmByte(op & 0xff);
  asmModRM(reg, base, offset);
}

#define MOVrr(D, S)		asmRR(0x89, S, D)
#define ADDrr(D, S)		asmRR(0x01, S, D)		/* D = D + S */
#define SUBrr(D, S)		asmRR(0x29, S, D)
#define ANDrr(D, S)		asmRR(0x21, S, D)
#define ORrr(D, S)		asmRR(0x09, S, D)
#define XORrr(D, S)		asmRR(0x31, S, D)
#define CMPrr(A, B)		asmRR(0x39, B, A)		/* flags of A - B */
#define TESTrr(A, B)		asmRR(0x85, B, A)
#define IMULrr(D, S)		asmRR(0x0faf, D, S)
#define NOTr(D)			asmRR(0xf7, 2, D)
#define NEGr(D)			asmRR(0xf7, 3, D)
#define IDIVr(S)		asmRR(0xf7, 7, S)		/* rax = rdx:rax / S, rdx = remainder */
#define SHLr(D)			asmRR(0xd3, 4, D)		/* by cl */
#define SHRr(D)			asmRR(0xd3, 5, D)
#define SARr(D)			asmRR(0xd3, 7, D)
#define CQO()			(asmByte(0x48), asmByte(0x99))	/* sign of rax to rdx */

#define LEArm(D, B, OFF)	asmRM(0,    8, 0x8d,   D, B, OFF)
#define MOVrm(D, B, OFF)	asmRM(0,    8, 0x8b,   D, B, OFF)	/* load */
#define MOVSLrm(D, B, OFF)	asmRM(0,    8, 0x63,   D, B, OFF)
#define MOVSWrm(D, B, OFF)	asmRM(0,    8, 0x0fbf, D, B, OFF)
#define MOVSBrm(D, B, OFF)	asmRM(0,    8, 0x0fbe, D, B, OFF)
#define MOVmr(S, B, OFF)	asmRM(0,    8, 0x89,   S, B, OFF)	/* store */
#define MOVLmr(S, B, OFF)	asmRM(0,    0, 0x89,   S, B, OFF)
#define MOVWmr(S, B, OFF)	asmRM(0x66, 0, 0x89,   S, B, OFF)
#define MOVBmr(S, B, OFF)	asmRM(0,    0, 0x88,   S, B, OFF)

static void SETr(long rd, int condition)	/* rd = condition ? 1 : 0, destroys rax */
{
  asmByte(0x0f);  asmByte(0x90 | condition);  asmByte(0xc0);	/* setCC al	  */
  asmRR(0x0fb6, rd, RAX);					/* movzbq al, rd  */
}

static void MOVri(long rd, unsigned long value)
{
  if (value <= 0xffffffffUL)			/* the processor clears the high half */
    {
      asmRex(0, 0, rd);
      asmByte((int)(0xb8 | (rd & 7)));
      asmBytes(value, 4);
    }
  else if ((long)value == (int)value)		/* the processor extends the sign */
    {
      asmRex(8, 0, rd);
      asmByte(0xc7);
      asmModRR(0, rd);
      asmBytes(value, 4);
    }
  else
    {
      asmRex(8, 0, rd);
      asmByte((int)(0xb8 | (rd & 7)));
      asmBytes(value, 8);
    }
}

static void asmDistance(uintptr_t label)	/* from the end of these four bytes */
{
  long distance= (long)(label - (asm_pc + 4));
  if (asm_pass && distance != (int)distance) asmFail("branch too long");
  asmBytes((unsigned long)distance, 4);
}

/* the sizes of these instructions do not depend on the label, which is unknown in pass 0 */

static void LEArl(long rd, uintptr_t label)
{
  asmRex(8, rd, 0);
  asmByte(0x8d);
  asmByte((int)((rd & 7) << 3 | 5));		/* base is the program counter */
  asmDistance(label);
}

static void JMPl(uintptr_t label)		{ asmByte(0xe9);  asmDistance(label); }
static void Jl(int condition, uintptr_t label)	{ asmByte(0x0f);  asmByte(0x80 | condition);  asmDistance(label); }
static void JMPr(long r)			{ asmRex(0, 0, r);  asmByte(0xff);  asmModRR(4, r); }
static void CALLr(long r)			{ asmRex(0, 0, r);  asmByte(0xff);  asmModRR(2, r); }

static void asmEnter(void)
{
  asmByte(0x55);				/* push %rbp	   */
  MOVrr(RBP, RSP);
}

static void asmLeave(void)
{
  asmByte(0xc9);				/* rsp= rbp, pop rbp */
  asmByte(0xc3);				/* ret		   */
}

#endif /* __asm_x86_64_h */
