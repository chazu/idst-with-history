# make test			build and test for this machine
# make test ARCH=x86_64		the same for another macOS architecture
# make test SAN=address,undefined	the same with sanitizers

OS	= $(shell uname -s)
ARCH	= $(shell uname -m)
SAN	=
COMMA	= ,
BUILD	= build/$(ARCH)$(if $(SAN),-$(subst $(COMMA),-,$(SAN)))
CFLAGS	= -std=gnu11 -O2 -g -Wall -Wextra -pedantic -Werror -Wno-unused-parameter \
	  $(if $(filter Darwin,$(OS)),-arch $(ARCH)) $(if $(SAN),-fsanitize=$(SAN) -fno-sanitize-recover=all)
SHARED	= $(if $(filter Darwin,$(OS)),-bundle -undefined dynamic_lookup,-shared -fPIC)
LIBS	= $(if $(filter Darwin,$(OS)),,-rdynamic -ldl)
REJECT	= integer string arity result

all : $(BUILD)/libid.o

test : $(BUILD)/test $(BUILD)/testlib.so reject
	./$(BUILD)/test $(BUILD)/testlib

$(BUILD)/%.o : %.c id.h Makefile
	@mkdir -p $(BUILD)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD)/test : $(BUILD)/test.o $(BUILD)/libid.o
	$(CC) $(CFLAGS) $^ $(LIBS) -o $@

$(BUILD)/testlib.so : testlib.c id.h Makefile
	@mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(SHARED) $< -o $@

# Raw values must be compile-time errors.  none.c shows that the flags are right.
reject :
	@$(CC) $(CFLAGS) -fsyntax-only reject/none.c
	@for f in $(REJECT); do \
	  if $(CC) $(CFLAGS) -fsyntax-only reject/$$f.c 2>/dev/null; then echo "FAIL: reject/$$f.c compiled"; exit 1; fi; \
	done; echo "rejected: $(REJECT)"

clean :
	rm -rf build

.PHONY : all test reject clean
