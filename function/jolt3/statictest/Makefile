CC	= cc
CFLAGS	= -g -O2 -Wall -Wno-deprecated-declarations -I..
IDC	= ../../../object/stage2/idc
JOLT	= ../main boot.k

SHARED	= $(shell $(IDC) -C CCFLAGS_SO) $(shell $(IDC) -C LDFLAGS_SO)
LIBS	= $(shell $(IDC) -C LDLIBS)

test : module.so sanaras.so program hello .FORCE
	./hello world | grep "hello, world"
	./program | grep "gcd and primes: 21 2 11"
	$(JOLT) module.k > dynamic.out
	$(JOLT) load.k > static.out
	head -n `wc -l < dynamic.out` static.out | cmp dynamic.out -
	grep congratulations static.out

%.c : %.k ../main ../StaticCompiler.st
	$(JOLT) -o $@ $<

sanaras.c : ../main
	$(JOLT) -o $@ sanaras.k

%.so : %.c ../static.h
	$(CC) $(CFLAGS) $(SHARED) $< -o $@

hello : hello.c ../static.h
	$(CC) $(CFLAGS) hello.c -o $@ $(LIBS)

program : program.c library.c ../static.h
	$(CC) $(CFLAGS) program.c library.c -o $@ $(LIBS)

clean : .FORCE
	rm -rf *.so *.dSYM *.out module.c sanaras.c library.c hello.c hello program

.PRECIOUS : %.c

.FORCE :
