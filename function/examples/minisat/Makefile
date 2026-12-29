JOLT = ../../jolt-burg/main

test : MiniSat.so .FORCE
	$(JOLT) boot.k minisat.k

MiniSat.so : ../../objects/MiniSat.st
	../idc -k -g -s $< -o $@

clean : .FORCE
	rm -f *~ *.so *.so.c

.FORCE :
