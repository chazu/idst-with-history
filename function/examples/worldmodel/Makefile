JOLT = ../../jolt-burg/main

test : WorldModel.so .FORCE
	$(JOLT) boot.k worlds.k

WorldModel.so : ../../objects/WorldModel.st
	../idc -k -g -s $< -o $@

clean : .FORCE
	rm -f *~ *.so *.so.c

.FORCE :
