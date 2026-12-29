IDC		= ../idc -k # -O
OBJECTS		= ../../objects
JOLT		= ../../jolt-burg
OBJ		= ../../../object/stage2
IDFLAGS		= -g -I../../objects -I$(JOLT)

OBJEXT          = 
OBJEXT_O        = .o
OBJEXT_SO       = .so

MFLAGS   = $(shell $(IDC) -C MFLAGS)
LDFLAGS  = $(shell $(IDC) -C LDFLAGS)
LDLIBS   = $(shell $(IDC) -C LDLIBS)

JOLT_OBJ_FILES	= $(filter-out $(JOLT)/readline.o, $(wildcard $(JOLT)/*.o))
JOLT_BOOT_FILES = boot.k quasiquote.k syntax.k number.k object.k
JOLT_BOOT_FILES := $(addprefix $(JOLT)/, $(JOLT_BOOT_FILES))

all : jest$(OBJEXT)

test : jest$(OBJEXT) .FORCE
	./jest$(OBJEXT)

.SUFFIXES :

%$(OBJEXT_SO) : %.st
	$(IDC) $(IDFLAGS) -s $< -o $@

%$(OBJEXT_O) : %.st
	$(IDC) $(IDFLAGS) -c $< -o $@

%$(OBJEXT) : %.st
	$(IDC) $(IDFLAGS) $< -o $@

# This rule puts the Jolt boot files into one large C string in boot.h.  It
# leaves out the last part of boot.k (from the definition of "herald"), because
# that part loads the other boot files, and they are already in the string.  It
# also removes comments, because the string has only one line: a comment would
# continue to the end of it.
#
boot.h : $(JOLT_BOOT_FILES)
	( sed '/^(define herald/,$$d' $(JOLT)/boot.k; cat $(filter-out $(JOLT)/boot.k, $(JOLT_BOOT_FILES)) ) | \
		grep -Ev '^(;|$$)' | \
		sed -e 's/";/"/g' -e 's/;.*$$//' -e 's/\\/\\\\/g' -e 's/"/\\"/g' | \
		awk 'BEGIN {print "static const char boot[] ="} {print "\"", $$0, "\""} END {print ";"}' \
		> $@

libjolt.o : boot.h

jolt.o : jolt.c jolt.h
	gcc $(MFLAGS) -g -I$(OBJ)/include $(shell $(IDC) -C CFLAGS) -c jolt.c -o $@

libjolt.a : libjolt.o jolt.o
	ld -r libjolt.o jolt.o $(OBJECTS)/*.o $(JOLT_OBJ_FILES) $(OBJ)/gc.a \
		$(OBJ)/libid.o -o $@.o
	ar rsc $@.new $@.o
	rm $@.o
	mv $@.new $@

# TODO this needs to be generalized for the various platforms
install: libjolt.a
	cp libjolt.a /usr/lib
	cp jolt.h /usr/include

test-libjolt : libjolt.a .FORCE
	gcc $(MFLAGS) -o $@ $@.c $(LDFLAGS) libjolt.a $(LDLIBS) -lm
	./$@

jest : jest.c libjolt.a jolt.h
	gcc $(MFLAGS) -o $@ $@.c  $(LDFLAGS) libjolt.a $(LDLIBS) -lm

tidy : .FORCE
	-rm -f *.o *.d *~ .gdb* *.stackdump *.o.c boot.h

clean : tidy
	-rm -f jest test-libjolt libjolt.a

distclean spotless : clean

.FORCE :
