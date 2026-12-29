OBJECTS		= ../../objects
IDC		= ../idc
OFLAGS		= -g

IDFLAGS		= $(OFLAGS) -k -I$(OBJECTS)
IDLIBS		= $(OBJECTS)/objects.a
LIBS		= Test.o

OS		= $(shell ../idc -C os)

ifeq ($(OS),win32)
CLIBS		= 
else
CLIBS		= 
endif

MFLAGS		= $(shell $(IDC) -C MFLAGS)
CFLAGS		= -g -Wall $(MFLAGS) -I../../../object/stage2/include

callin : $(LIBS) callin.o
	gcc $(MFLAGS) -o $@ $(LIBS) callin.o ../../../object/stage2/libid_g.o ../../../object/stage2/gc.a $(OBJECTS)/*.o $(shell $(IDC) -C LDFLAGS) $(shell $(IDC) -C LDLIBS)


run : callin
	./callin

% : %.st $(LIBS)
	$(IDC) $(IDFLAGS) $< $(LIBS) $(IDLIBS) -o $@ $(CLIBS)

%.o : %.st
	$(IDC) $(IDFLAGS) -c $< -o $@

%.so : %.st
	$(IDC) $(IDFLAGS) -s $< -o $@

clean : .FORCE
	rm -f *~ *.so *.so.c *.o *.o.c .gdb_history ex[0-9] *.exe callin

spotless : clean
	rm -rf .gdb_history NONE

.FORCE :
