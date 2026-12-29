"""The parse nodes.  Each node first encodes itself, then generates C.

encode() assigns stack locations and finds variables.  A top-level node then
answers four messages: declare, define, implement and initialise.
"""

from .encoder import GlobalVariable
from .errors import CompileError
from .st80 import is_small


class Node:
    location = None  # the stack location that receives the value

    def __init__(self, position):
        self.position = position

    # Does this value, or this argument, need a check for an integer tag?

    def tag_check_for(self, argument):
        return argument.tag_check_from_object()

    def tag_check_from_object(self):
        return "both"

    def tag_check_from_integer(self):
        return "right"

    # Most top-level nodes generate nothing in most phases.

    def encode(self, encoder):
        pass

    def gen_declaration(self, gen):
        pass

    def gen_definition(self, gen):
        pass

    def gen_implementation(self, gen):
        pass

    def gen_initialisation(self, gen):
        pass


# ---- literals ----


class LiteralNode(Node):
    type_name = None  # the key into Compiler.intrinsic_types

    def __init__(self, value, position):
        super().__init__(position)
        self.value = value

    def key(self, original):
        """Literals with equal keys, in the same method, share one object."""
        return type(self), self.value

    def encode(self, encoder):
        self.constructor = encoder.require_type(self.type_name, self.position)
        self.tag = encoder.encode_literal(self)
        self.location = encoder.push()

    def generate(self, gen):
        gen.load_literal(self.tag, self.location)

    def gen_declaration(self, gen):
        gen.declare_literal(self.tag)


class IntegerNode(LiteralNode):
    @property
    def type_name(self):
        if is_small(self.value):
            return "integer"
        return "largeNegativeInteger" if self.value < 0 else "largePositiveInteger"

    def key(self, original):
        # In the original, LargeInteger has no "=" or hash of its own, so equal ones do not share.
        return (type(self), id(self)) if original and not is_small(self.value) else super().key(original)

    def tag_check_for(self, argument):
        return argument.tag_check_from_integer() if is_small(self.value) else super().tag_check_for(argument)

    def tag_check_from_object(self):
        return "left" if is_small(self.value) else "both"

    def tag_check_from_integer(self):
        return "none" if is_small(self.value) else "right"

    def gen_initialisation(self, gen):
        if is_small(self.value):
            gen.initialise_literal(self, self.value)
        else:
            magnitude = abs(self.value)
            digits = magnitude.to_bytes((magnitude.bit_length() + 7) // 8, "little")
            gen.initialise_literal(self, len(digits), gen.octal_string(digits))


class FloatNode(LiteralNode):
    type_name = "float"

    def gen_definition(self, gen):
        gen.define_float(self.tag, self.value)

    def gen_initialisation(self, gen):
        gen.initialise_literal(self, f"&d_{self.tag}")


class CharacterNode(LiteralNode):
    type_name = "character"

    def gen_initialisation(self, gen):
        gen.initialise_literal(self, ord(self.value))


class StringNode(LiteralNode):
    type_name = "string"

    def gen_initialisation(self, gen):
        gen.initialise_literal(self, len(self.value), gen.c_string(self.value))


class SymbolNode(StringNode):
    type_name = "symbol"


class ByteArrayNode(LiteralNode):
    type_name = "byteArray"

    def gen_initialisation(self, gen):
        gen.initialise_literal(self, len(self.value), gen.octal_string(self.value))


class WordArrayNode(LiteralNode):
    type_name = "wordArray"

    def key(self, original):
        if original and not all(map(is_small, self.value)):
            return type(self), id(self)
        return super().key(original)

    def encode(self, encoder):
        """In the original, WordArray at:put: loses the sign of a negative element."""
        original = encoder.options.original
        for value in self.value:
            if not (-0xFFFFFFFF if original else -0x80000000) <= value <= 0xFFFFFFFF:
                raise CompileError(f"WordArray element does not fit in 32 bits: {value}", self.position)
        if original:
            self.value = tuple(value & 0x7FFFFFFF if is_small(value) else abs(value) for value in self.value)
        else:
            self.value = tuple(value & 0xFFFFFFFF for value in self.value)
        super().encode(encoder)

    def gen_definition(self, gen):
        gen.define_words(self.tag, self.value)

    def gen_initialisation(self, gen):
        gen.initialise_literal(self, len(self.value), f"wl_{self.tag}")


class ArrayNode(LiteralNode):
    type_name = "objectArray"

    def key(self, original):
        return type(self), tuple(element.key(original) for element in self.value)

    def encode(self, encoder):
        encoder.require_type(self.type_name, self.position)
        for element in self.value:
            element.encode(encoder)
            encoder.pop()
        super().encode(encoder)

    def gen_definition(self, gen):
        gen.define_array(f"static oop al_{self.tag}", [f"(oop)&l_{element.tag}" for element in self.value])

    def gen_initialisation(self, gen):
        gen.initialise_literal(self, len(self.value), f"al_{self.tag}")


# ---- variables and assignment ----


class VariableNode(Node):
    is_own_closure = False

    def __init__(self, name, position):
        super().__init__(position)
        self.name = name

    def encode(self, encoder):
        self.variable = encoder.find(self.name, self.position)
        self.level = encoder.level
        self.location = encoder.push()
        # In a method, "_closure" is the closure that holds the method, not the type.
        if self.name == "_closure" and isinstance(self.variable, GlobalVariable) and not encoder.options.original:
            self.is_own_closure = encoder.method_type is not None
            if self.level > 1:
                raise CompileError("'_closure' is not available in a block", self.position)

    def encode_lvalue(self, encoder, location):
        self.variable = encoder.find(self.name, self.position)
        self.level = encoder.level
        self.location = location

    def generate(self, gen):
        if self.is_own_closure:
            gen.load_own_closure(self.location)
        elif self.variable.is_free:
            self.variable.load_free(gen, self.level, self.location)
        else:
            self.variable.load(gen, self.location)

    def generate_store(self, gen):
        if self.variable.is_free:
            self.variable.store_free(gen, self.level, self.location)
        else:
            self.variable.store(gen, self.location)


class VarargNode(Node):
    def encode(self, encoder):
        self.location = encoder.push()

    def generate(self, gen):
        gen.load_vararg(self.location)


class AssignmentNode(Node):
    def __init__(self, variable, value, position):
        super().__init__(position)
        self.variable = variable
        self.value = value

    def encode(self, encoder):
        self.value.encode(encoder)
        self.location = self.value.location
        self.variable.encode_lvalue(encoder, self.location)

    def generate(self, gen):
        self.value.generate(gen)
        self.variable.generate_store(gen)


# ---- return and primitive code ----


class ReturnNode(Node):
    """An explicit return.  From within a block it leaves the whole method."""

    def __init__(self, value, position):
        super().__init__(position)
        self.value = value
        self.non_local = False

    def encode(self, encoder):
        self.value.encode(encoder)
        self.location = self.value.location
        self.non_local = encoder.level > 1
        if self.non_local:
            encoder.scope.note_nlr()
        self.variadic = encoder.scope.has_varargs

    def generate(self, gen):
        self.value.generate(gen)
        if self.variadic:
            gen.end_variadic()
        gen.debug_leave()
        if self.non_local:
            gen.non_local_return(self.value.location)
        else:
            gen.local_return(self.value.location)


class LocalReturnNode(ReturnNode):
    """The implicit return of the last value of a block."""

    def encode(self, encoder):
        self.value.encode(encoder)
        self.variadic = encoder.scope.has_varargs


class PrimitiveNode(Node):
    """C code inside a method."""

    def __init__(self, code, position):
        super().__init__(position)
        self.code = code

    def encode(self, encoder):
        self.type = encoder.method_type
        self.location = encoder.push()

    def generate(self, gen):
        gen.primitive(self.code, self.type)
        gen.load_nil(self.location)


# ---- sequences ----


class SequenceNode(Node):
    def __init__(self, position):
        super().__init__(position)
        self.temporaries = []
        self.statements = []
        self.scope = None

    def encode_statements(self, encoder):
        for statement in self.statements:
            statement.encode(encoder)
            encoder.pop()

    def encode_blocks(self, encoder):
        for block in self.scope.blocks:
            block.encode_body(encoder)

    def require_state(self, encoder):
        if self.scope.has_exports:
            self.state_constructor = encoder.require_type("vector", self.position)

    def gen_state(self, gen):
        if self.scope.has_exports:
            gen.create_state(self.scope, self.state_constructor)

    def stack_temporaries(self):
        return [variable for variable in self.temporaries if not variable.is_free]


class BlockNode(SequenceNode):
    def __init__(self, position):
        super().__init__(position)
        self.arguments = []

    @property
    def is_open_codable(self):
        return not self.arguments and not self.temporaries

    def last_or_nil(self):
        if not self.statements:
            self.statements.append(VariableNode("nil", self.position))
        return self.statements[-1]

    # inline, as part of a control structure

    def encode_open(self, encoder):
        self.scope = encoder.begin_scope()
        last = self.last_or_nil()
        for statement in self.statements:
            statement.encode(encoder)
            if statement is not last:
                encoder.pop()
        self.location = last.location
        self.scope.outer.blocks.extend(self.scope.blocks)
        encoder.end_scope()
        self.require_state(encoder)

    def generate_open(self, gen):
        gen.begin_sequence()
        self.gen_state(gen)
        for statement in self.statements:
            statement.generate(gen)
        gen.end_sequence()

    # out of line, as a function and a closure

    def encode(self, encoder):
        self.tag = encoder.next_tag()
        self.location = encoder.push()
        encoder.scope.blocks.append(self)  # encode_body() runs when the method is complete

    def encode_body(self, encoder):
        if self.scope is not None:
            return
        self.scope = encoder.begin_block()
        self.arguments = [encoder.declare_argument(name, self.position) for name in self.arguments]
        self.temporaries = [encoder.declare_temporary(name, self.position) for name in self.temporaries]
        last = self.last_or_nil()
        if not isinstance(last, ReturnNode):
            self.statements[-1] = LocalReturnNode(last, last.position)
        self.encode_statements(encoder)
        self.encode_blocks(encoder)
        self.require_state(encoder)
        kind = "fullClosure" if self.scope.needs_outer_scope else "staticClosure"
        self.constructor = encoder.require_type(kind, self.position)
        encoder.end_block()

    def generate(self, gen):
        if self.scope.needs_outer_scope:
            gen.make_block(self)
        else:
            gen.load_literal(self.tag, self.location)

    def gen_declaration(self, gen):
        if not self.scope.needs_outer_scope:
            gen.declare_literal(self.tag)
        for block in self.scope.blocks:
            block.gen_declaration(gen)

    def gen_implementation_in(self, gen, method):
        for block in self.scope.blocks:
            block.gen_implementation_in(gen, method)
        gen.begin_block(self, method)
        gen.begin_sequence()
        gen.debug_enter(self.tag)
        self.gen_state(gen)
        gen.declare_temporaries(self.stack_temporaries())
        gen.declare_stack(self.scope.stack_size)
        gen.define_temporaries(self.stack_temporaries())
        gen.save_arguments(self.arguments)
        self.gen_body(gen)

    def gen_body(self, gen):
        gen.debug_line(self.position)
        for statement in self.statements:
            statement.generate(gen)
        gen.debug_leave()
        gen.end_sequence()

    def gen_initialisation(self, gen):
        if not self.scope.needs_outer_scope:
            gen.initialise_literal(self, f"b_{self.tag}", len(self.arguments))
        for block in self.scope.blocks:
            block.gen_initialisation(gen)


class MethodNode(BlockNode):
    def __init__(self, type_name, selector, arguments, position):
        super().__init__(position)
        self.type_name = type_name
        self.selector = selector
        self.arguments = arguments
        self.variadic = False
        self.source_end = position.line

    def add_to(self, compiler):
        compiler.add_method(self)

    def encode(self, encoder):
        position = self.position
        self.type = encoder.declaration(self.type_name, position)
        self.type.used = True
        self.sequence = encoder.note_implementation(self.selector, self.type_name, position)
        self.tag = encoder.next_tag()
        if self.selector == "_sizeof":
            self.type.resized = True
            encoder.compiler.warn(
                "WARNING: redefining _sizeof can break object allocation; "
                "check _sizeof carefully in all subtypes",
                position,
            )
        self.scope = encoder.begin_block()
        encoder.add_selector(self.selector)
        encoder.method_type = self.type
        self.scope.has_varargs = self.variadic
        names = ["stateful_self", "self", *self.arguments]
        self.arguments = [encoder.declare_argument(name, position) for name in names]
        self.temporaries = [encoder.declare_temporary(name, position) for name in self.temporaries]
        stateful_self, self_variable = self.arguments[:2]
        self_variable.tied = stateful_self
        # A slot in a block captures "stateful_self".  Since revision 602 it also captures "self".
        receiver = self_variable if encoder.options.slots_capture_self else stateful_self
        for slot in self.type.slots:
            encoder.declare_slot(slot, position, self.type, receiver)
        if not self.statements or not isinstance(self.statements[-1], ReturnNode):
            self.statements.append(ReturnNode(VariableNode("self", position), position))
        self.encode_statements(encoder)
        self.encode_blocks(encoder)
        encoder.method_type = None
        encoder.end_block()
        self.literals = encoder.take_literals()
        self.require_state(encoder)

    def gen_declaration(self, gen):
        for node in self.literals + self.scope.blocks:
            node.gen_declaration(gen)

    def gen_definition(self, gen):
        for node in self.literals:
            node.gen_definition(gen)

    def gen_implementation(self, gen):
        for block in self.scope.blocks:
            block.gen_implementation_in(gen, self)
        gen.begin_method(self)
        gen.begin_sequence()
        gen.debug_enter(self.tag)
        self.gen_state(gen)
        gen.declare_temporaries(self.stack_temporaries())
        gen.declare_stack(self.scope.stack_size)
        if self.scope.has_nlr:
            gen.declare_non_local_return()
        if self.variadic:
            gen.declare_variadic(self.arguments)
        gen.define_temporaries(self.stack_temporaries())
        gen.save_arguments(self.arguments)
        if self.scope.has_nlr:
            gen.define_non_local_return()
        self.gen_body(gen)

    def gen_initialisation(self, gen):
        for node in self.literals + self.scope.blocks:
            node.gen_initialisation(gen)
        gen.initialise_method(self)


class ExecNode(SequenceNode):
    """Statements at the top level, which run when the file is initialised."""

    def add_to(self, compiler):
        compiler.add_node(self)

    def encode(self, encoder):
        self.scope = encoder.begin_block()
        self.temporaries = [encoder.declare_temporary(name, self.position) for name in self.temporaries]
        self.encode_statements(encoder)
        self.encode_blocks(encoder)
        encoder.end_block()
        self.literals = encoder.take_literals()
        self.require_state(encoder)

    def gen_declaration(self, gen):
        for node in self.literals + self.scope.blocks:
            node.gen_declaration(gen)

    def gen_definition(self, gen):
        for node in self.literals:
            node.gen_definition(gen)

    def gen_implementation(self, gen):
        for block in self.scope.blocks:
            block.gen_implementation_in(gen, None)

    def gen_initialisation(self, gen, name=None):
        for node in self.literals + self.scope.blocks:
            node.gen_initialisation(gen)
        gen.begin_sequence()
        self.gen_state(gen)
        gen.declare_temporaries(self.stack_temporaries())
        gen.declare_stack(self.scope.stack_size)
        gen.define_temporaries(self.stack_temporaries())
        for statement in self.statements:
            statement.generate(gen)
        if name is not None:
            gen.initialise_variable(name, self.statements[-1].location if self.statements else None)
        gen.end_sequence()


# ---- other top-level nodes ----


class ExternNode(Node):
    """C code at the top level."""

    def __init__(self, code, position):
        super().__init__(position)
        self.code = code

    def add_to(self, compiler):
        compiler.add_node(self)

    def gen_initialisation(self, gen):
        gen.extern(self.code)


class IncludeNode(Node):
    def __init__(self, name, position):
        super().__init__(position)
        self.name = name

    def add_to(self, compiler):
        compiler.add_node(self)

    def gen_implementation(self, gen):
        gen.include(self.name)


class ImportNode(Node):
    def __init__(self, name, included, position):
        super().__init__(position)
        self.name = name
        self.included = included  # true if another import caused this one

    def encode(self, encoder):
        encoder.require_type("object", self.position)
        encoder.add_selector("_import:")

    def gen_initialisation(self, gen):
        if not self.included:
            gen.import_library(self.name)


class PrototypeNode(Node):
    """A type, and the global variable that holds its prototype."""

    def __init__(self, name, base, slots, position):
        super().__init__(position)
        self.name = name
        self.base = base
        self.slots = slots  # after Compiler.add_type(), includes the slots of the base
        self.used = False
        self.external = False
        self.resized = False

    def add_to(self, compiler):
        compiler.add_type(self)

    def encode(self, encoder):
        base = None
        if self.base is not None:
            encoder.find(self.base, self.position)
            base = encoder.declaration(self.base, self.position)
        if self.external:
            return
        self.used = True
        if base is not None and base.resized:
            encoder.compiler.warn(
                f"WARNING: _sizeof method redefined in parent type {self.base}; "
                f"check if subtype {self.name} should redefine it too",
                self.position,
            )
        for selector in ("_sizeof", "_debugName", "_slots"):
            encoder.add_selector(selector)
            encoder.note_implementation(selector, self.name, self.position)

    def gen_declaration(self, gen):
        gen.declare_type(self)

    def gen_definition(self, gen):
        if self.used:
            gen.define_variable(self.name)

    def gen_implementation(self, gen):
        if self.used and not self.external:
            gen.implement_type(self)

    def gen_initialisation(self, gen):
        if self.used and self.external:
            gen.initialise_external(self.name)
        elif self.used:
            gen.initialise_type(self)


class DefinitionNode(Node):
    """Name := [ statements ]"""

    def __init__(self, name, exec_node, position):
        super().__init__(position)
        self.name = name
        self.exec = exec_node
        self.used = False
        self.external = False

    def add_to(self, compiler):
        compiler.add_definition(self)

    def encode(self, encoder):
        if not self.external:
            self.used = True
            self.exec.encode(encoder)

    def gen_declaration(self, gen):
        if not self.external:
            self.exec.gen_declaration(gen)

    def gen_definition(self, gen):
        if self.used:
            gen.define_variable(self.name)
        if not self.external:
            self.exec.gen_definition(gen)

    def gen_implementation(self, gen):
        if not self.external:
            self.exec.gen_implementation(gen)

    def gen_initialisation(self, gen):
        if self.used and self.external:
            gen.initialise_external(self.name)
        elif self.used:
            self.exec.gen_initialisation(gen, self.name)


# ---- message sends ----

COMPARISONS = {"==": "==", "~~": "!="}
ARITHMETIC = {
    "+": "add",
    "-": "subtract",
    "*": "multiply",
    "//": "send_operator",
    "\\\\": "send_operator",
    "bitAnd:": "bit_and",
    "bitOr:": "bit_or",
    "bitXor:": "bit_xor",
    "bitShift:": "shift",
    "<<": "shift_left",
    ">>": "shift_right",
}
RELATIONS = {"<": "<", "<=": "<=", "=": "==", "~=": "!=", ">=": ">=", ">": ">"}

# selector: (load nil first, jump past the block if this is the receiver)
ONE_WAY = {
    "ifTrue:": (True, False),
    "ifFalse:": (True, True),
    "and:": (False, False),
    "or:": (False, True),
}
TWO_WAY = {"ifTrue:ifFalse:": False, "ifFalse:ifTrue:": True}
LOOPS = {"whileTrue": True, "whileFalse": False, "whileTrue:": True, "whileFalse:": False}


def is_open_codable(node):
    return isinstance(node, BlockNode) and node.is_open_codable


class SendNode(Node):
    def __init__(self, receiver, selector, position):
        super().__init__(position)
        self.receiver = receiver  # None in a cascaded send
        self.selector = selector
        self.arguments = []
        self.cascades = []
        self.super_type = None
        self.special = None  # generates the code if the send is inlined

    def encode(self, encoder):
        encoder.add_selector(self.selector)
        if isinstance(self.receiver, VariableNode) and self.receiver.name in ("super", "this"):
            self.be_super_send(encoder)
        if self.receiver is not None and self.super_type is None and not self.cascades:
            self.special = self.encode_special(encoder)
            if self.special:
                return
        if self.receiver is not None:
            self.receiver.encode(encoder)
            self.location = self.receiver.location
        for argument in self.arguments:
            argument.encode(encoder)
        encoder.pop(len(self.arguments))  # the result replaces the receiver
        for cascade in self.cascades:
            cascade.encode(encoder)

    def be_super_send(self, encoder):
        method_type = encoder.method_type
        if method_type is None:
            raise CompileError(f"'{self.receiver.name}' is undefined outside a method", self.position)
        super_type = method_type.base if self.receiver.name == "super" else method_type.name
        if super_type is None:
            raise CompileError("'super' is undefined", self.position)
        self.receiver = VariableNode("self", self.receiver.position)
        for send in [self, *self.cascades]:
            send.super_type = super_type

    def generate(self, gen):
        if self.special:
            self.special(gen)
            return
        self.receiver.generate(gen)
        for argument in self.arguments:
            argument.generate(gen)
        gen.debug_line(self.position)
        gen.send(self, self.receiver, not self.cascades)
        for cascade in self.cascades:
            for argument in cascade.arguments:
                argument.generate(gen)
            gen.send(cascade, self.receiver, cascade is self.cascades[-1])

    # Inlined sends.  encode_special() answers a generator, or None for an
    # ordinary send.  It must not encode anything before it answers None.

    def encode_special(self, encoder):
        selector, options = self.selector, encoder.options
        if options.inline_macros:
            if selector in ONE_WAY or selector in TWO_WAY:
                return self.encode_conditional(encoder)
            if selector in LOOPS or selector == "value":
                return self.encode_loop(encoder)
        if len(self.arguments) != 1:
            return None
        if options.inline_special and selector in COMPARISONS:
            encoder.require_booleans(self.position)
            return self.encode_operands(encoder, self.gen_comparison)
        if options.inline_arithmetic and selector in RELATIONS:
            encoder.require_booleans(self.position)
            return self.encode_operands(encoder, self.gen_relation)
        if options.inline_arithmetic and selector in ARITHMETIC:
            return self.encode_operands(encoder, self.gen_arithmetic)
        return None

    def encode_conditional(self, encoder):
        if isinstance(self.receiver, BlockNode):
            encoder.compiler.warn(f"sending '{self.selector}' to a literal block", self.position)
        count = 2 if self.selector in TWO_WAY else 1
        if len(self.arguments) != count or not all(map(is_open_codable, self.arguments)):
            return None
        if self.selector in TWO_WAY or not ONE_WAY[self.selector][0]:
            self.receiver.encode(encoder)
            self.location = self.receiver.location
        else:
            self.location = encoder.push()
            self.receiver.encode(encoder)
            encoder.pop()
        for block in self.arguments:
            encoder.pop()
            block.encode_open(encoder)
            assert block.location == self.location
        return self.gen_two_way if count == 2 else self.gen_one_way

    def gen_one_way(self, gen):
        load_nil, jump_if = ONE_WAY[self.selector]
        end = gen.new_label()
        gen.comment(self.selector)
        if load_nil:
            gen.load_nil(self.location)
        self.receiver.generate(gen)
        gen.jump_if(jump_if, self.receiver.location, end)
        self.arguments[0].generate_open(gen)
        gen.define_label(end)

    def gen_two_way(self, gen):
        alternate, end = gen.new_label(), gen.new_label()
        gen.comment(self.selector)
        self.receiver.generate(gen)
        gen.jump_if(TWO_WAY[self.selector], self.receiver.location, alternate)
        self.arguments[0].generate_open(gen)
        gen.jump(end)
        gen.define_label(alternate)
        self.arguments[1].generate_open(gen)
        gen.define_label(end)

    def encode_loop(self, encoder):
        count = 1 if self.selector.endswith(":") else 0
        blocks = [self.receiver, *self.arguments]
        if len(self.arguments) != count or not all(map(is_open_codable, blocks)):
            return None
        self.receiver.encode_open(encoder)
        if self.arguments:
            encoder.pop()
            self.arguments[0].encode_open(encoder)
        self.location = blocks[-1].location
        if self.selector == "value":
            return self.gen_value
        return self.gen_while_with_body if self.arguments else self.gen_while

    def gen_value(self, gen):
        gen.comment("value")
        self.receiver.generate_open(gen)

    def gen_while(self, gen):
        loop = gen.new_label()
        gen.comment(self.selector)
        gen.define_label(loop)
        self.receiver.generate_open(gen)
        gen.jump_if(LOOPS[self.selector], self.receiver.location, loop)
        gen.load_nil(self.location)

    def gen_while_with_body(self, gen):
        loop, test = gen.new_label(), gen.new_label()
        gen.comment(self.selector)
        gen.jump(test)
        gen.define_label(loop)
        self.arguments[0].generate_open(gen)
        gen.define_label(test)
        self.receiver.generate_open(gen)
        gen.jump_if(LOOPS[self.selector], self.receiver.location, loop)
        gen.load_nil(self.location)

    def encode_operands(self, encoder, generator):
        self.receiver.encode(encoder)
        self.location = self.receiver.location
        self.arguments[0].encode(encoder)
        encoder.pop()
        return generator

    def gen_operands(self, gen):
        self.receiver.generate(gen)
        self.arguments[0].generate(gen)
        return self.receiver.location, self.arguments[0].location, self.location

    def gen_comparison(self, gen):
        gen.compare(COMPARISONS[self.selector], *self.gen_operands(gen))

    def gen_relation(self, gen):
        check = self.receiver.tag_check_for(self.arguments[0])
        gen.relation(self.selector, RELATIONS[self.selector], check, *self.gen_operands(gen))

    def gen_arithmetic(self, gen):
        check = self.receiver.tag_check_for(self.arguments[0])
        gen.arithmetic(self.selector, ARITHMETIC[self.selector], check, *self.gen_operands(gen))
