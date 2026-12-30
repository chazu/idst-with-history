/* program.c -- C code that uses the entries of library.k.  It does not need libid. */

#include <stdio.h>
#include <stdint.h>

extern intptr_t	gcd(intptr_t a, intptr_t b);
extern intptr_t	primes[];
extern char	greeting[];

int main()
{
  printf("%s %ld", greeting, (long)gcd(1071, 462));
  printf(" %ld %ld\n", (long)primes[0], (long)primes[4]);
  return 0;
}
