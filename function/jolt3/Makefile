OS		= $(shell ./idc -C os)

OBJECTS		= ../objects
JOLT2		= ../jolt2
IDC		= ./idc
OFLAGS		= -g

IDFLAGS		= $(OFLAGS) -I$(JOLT2) -I$(OBJECTS)
IDLIBS		= $(OBJECTS)/objects.a

LIBS		= Token.o Parser.o COLAParser.o GrammarParser.o PepsiGrammarGenerator.o

# main has the compiler of jolt2, but not its parser

MAINLIBS	= Token.o Parser.o COLAParser.o RuleParser.o FunctionParser.o RuleGenerator.o Grammar.o StaticCompiler.o
COMPILER	= Expression.o CompilerOptions.o Compiler.o Instruction.o ReductionGrammar.o Resource.o \
		  CodeGenerator.o CodeGenerator-local.o CodeMemory.o Options.o

all : g2st main

# g2st needs these files before it can write them.  Only reboot changes them.

GENERATED	= COLAParser.st GrammarParser.st PepsiGrammarGenerator.st

$(GENERATED) : ;

%.st : %.g g2st
	./g2st $< > $@.new
	mv $@.new $@

$(OBJECTS)/objects.a : .FORCE
	$(SHELL) -ec 'cd $(OBJECTS);  $(MAKE)'

$(JOLT2)/jolt.a : $(OBJECTS)/objects.a .FORCE
	$(SHELL) -ec 'cd $(JOLT2);  $(MAKE) jolt.a'

boot : $(OBJECTS)/objects.a .FORCE
	$(MAKE) -j 3 -C boot

# the generator must write its own source again without a difference

check : boot
	for i in $(GENERATED); do cmp boot/$$i $$i || exit 1; done

reboot : boot .FORCE
	cp -p boot/COLAParser.st .
	cp -p boot/GrammarParser.st .
	cp -p boot/PepsiGrammarGenerator.st .
	$(MAKE) all


main : main.st $(MAINLIBS) $(JOLT2)/jolt.a
	$(IDC) $(IDFLAGS) main.st $(MAINLIBS) $(addprefix $(JOLT2)/,$(COMPILER)) $(IDLIBS) -o $@ $(CLIBS)

FunctionParser.o : RuleParser.st

Grammar.o main : RuleParser.st FunctionParser.st RuleGenerator.st

.PRECIOUS : RuleParser.st FunctionParser.st RuleGenerator.st

test : main .FORCE
	./main boot.k sanaras.k grammar.k

# compile Jolt to C, and compile and run the C code

statictest : main .FORCE
	$(MAKE) -C statictest

timep : pepsi
	for i in $(OBJECTS)/*.st; do \time ./pepsi $$i; done # ; cat $(OBJECTS)/*.st | wc -l

pepsi : pepsi.st $(LIBS) ObjectParser.o
	$(IDC) $(IDFLAGS) pepsi.st ObjectParser.o $(LIBS) $(IDLIBS) -o $@ $(CLIBS)

ObjectParser.o : ObjectParser.st

ObjectParser.st : ObjectParser.g g2st

irtest : irtest.st $(LIBS) IRParser.o IA32Generator.o
	$(IDC) $(IDFLAGS) irtest.st IRParser.o IA32Generator.o  $(LIBS) $(IDLIBS) -o $@ $(CLIBS)


ia32 : ia32.st $(LIBS) IA32Parser.o
	$(IDC) $(IDFLAGS) ia32.st IA32Parser.o $(LIBS) $(IDLIBS) -o $@ $(CLIBS)


ecma : ecma.st $(LIBS) ECMA262_3.o profile.c
	$(IDC) $(IDFLAGS) ecma.st ECMA262_3.o $(LIBS) $(IDLIBS) -o $@ $(CLIBS)

ECMA262_3.o : ECMA262_3.st

ECMA262_3.st : ECMA262_3.g g2st
	./g2st $< > $@

T = COLAParser.g GrammarParser.g PepsiGrammarGenerator.g

time : g2st .FORCE
	wc $(T)
	time ./g2st $(T) $(T) $(T) $(T) $(T) $(T) $(T) $(T) $(T) $(T) > /dev/null

g2st : g2st.st $(LIBS) $(OBJECTS)/objects.a
	$(IDC) $(IDFLAGS) g2st.st $(LIBS) $(IDLIBS) -o $@ $(CLIBS)

LIBSC		= Token.o Parser.o COLAParser.o GrammarParser.o CppGrammarGenerator.o

g2c : g2c.st $(LIBSC)
	$(IDC) $(IDFLAGS) $< $(LIBSC) $(IDLIBS) -o $@ $(CLIBS)

CGrammarGenerator.st : CGrammarGenerator.g g2st
	./g2st $< > $@

% : %.st $(LIBS)
	$(IDC) $(IDFLAGS) $< $(LIBS) $(IDLIBS) -o $@ $(CLIBS)

%.o : %.st
	$(IDC) $(IDFLAGS) -c $< -o $@

%.so : %.st
	$(IDC) $(IDFLAGS) -s $< -o $@

clean : .FORCE
	rm -rf *~ *.so *.so.c *.o *.o.c .gdb_history g2st main RuleParser.st FunctionParser.st RuleGenerator.st *.new *.exe *.dSYM
	$(MAKE) -C statictest clean

tidy : clean

spotless : clean
	rm -rf .gdb_history NONE

.FORCE :

model : model.c
	cc -Wall -Werror -Wno-unused -g -O2 -o $@ $<

tester : tester.st Test.o
	$(IDC) $(IDFLAGS) tester.st Test.o $(LIBS) -o tester $(CLIBS) $(IDLIBS)

Test.st : Test.g
	./g2st Test.g > Test.st
