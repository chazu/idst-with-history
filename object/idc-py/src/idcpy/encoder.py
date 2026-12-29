"""Encoder.st, Scope.st and the encoded variables: names to run-time places."""

from .errors import CompileError
from .st80 import Dictionary


def mangle(selector):
    """a-zA-Z0-9 -> same    ':' -> '_'    other -> '_' and two hex digits"""
    mangled = ""
    for char in selector:
        if char.isascii() and char.isalnum():
            mangled += char
        elif char == ":":
            mangled += "_"
        else:
            mangled += "_" + (f"{ord(char):02x}" if ord(char) < 127 else "")
    return mangled


# ---- variables ----


class Variable:
    """A variable that a block uses after its scope has gone is "free".  It
    lives in the state vector of its scope, at "offset"."""

    def __init__(self, name, scope):
        self.name = name
        self.scope = scope
        self.offset = None

    @property
    def is_free(self):
        return self.offset is not None

    def make_free(self):
        if self.offset is None:
            self.offset = self.scope.next_offset()
        self.scope.has_exports = True

    def load_free(self, gen, level, location):
        gen.load_free(self, level - self.scope.level, location)

    def store_free(self, gen, level, location):
        gen.store_free(self, level - self.scope.level, location)


class GlobalVariable(Variable):
    def load(self, gen, location):
        gen.load_variable(self, location)

    def store(self, gen, location):
        gen.store_global(self, location)


class TemporaryVariable(Variable):
    def load(self, gen, location):
        gen.load_variable(self, location)

    def store(self, gen, location):
        gen.store_variable(self, location)


class ArgumentVariable(TemporaryVariable):
    """An assignment to an argument also assigns to the argument "tied" to it."""

    tied = None

    def make_free(self):
        super().make_free()
        if self.tied:
            self.tied.make_free()

    def store(self, gen, location):
        super().store(gen, location)
        if self.tied:
            self.tied.store(gen, location)

    def store_free(self, gen, level, location):
        super().store_free(gen, level, location)
        if self.tied:
            self.tied.store_free(gen, level, location)


class SlotVariable:
    """A named field of the receiver.  It is free if the receiver is free."""

    def __init__(self, name, scope, type_node, receiver):
        self.name = name
        self.scope = scope
        self.type = type_node
        self.receiver = receiver

    @property
    def is_free(self):
        return self.receiver.is_free

    @property
    def state_offset(self):
        return (self.receiver.tied or self.receiver).offset

    def make_free(self):
        self.receiver.make_free()

    def load(self, gen, location):
        gen.load_slot(self, location)

    def store(self, gen, location):
        gen.store_slot(self, location)

    def load_free(self, gen, level, location):
        gen.load_free_slot(self, level - self.scope.level, location)

    def store_free(self, gen, level, location):
        gen.store_free_slot(self, level - self.scope.level, location)


# ---- scopes ----


class Scope:
    def __init__(self, seed, outer=None):
        self.variables = Dictionary(seed)
        self.outer = outer
        self.level = outer.level if outer else 0  # an open-coded block has the level of its scope
        self.tag = outer.tag + 1 if outer else 0
        self.stack_size = 0
        self.last_offset = 0
        self.blocks = []
        self.encodings = {}  # variables already found from this scope
        self.has_exports = False  # an enclosed block uses my variables
        self.has_imports = False  # I use variables of an enclosing scope
        self.has_nlr = False  # a non-local return crosses me
        self.has_varargs = False

    @property
    def needs_outer_scope(self):
        return self.has_imports or self.has_nlr

    @property
    def state_vector_size(self):
        return sum(variable.is_free for _, variable in self.variables.items())

    def next_offset(self):
        self.last_offset += 1
        return self.last_offset

    def note_nlr(self):
        scope = self
        while scope:
            scope.has_nlr = True
            scope = scope.outer

    def find(self, name):
        if name in self.encodings:
            return self.encodings[name]
        scope = self
        while scope and name not in scope.variables:
            scope = scope.outer
        if scope is None:
            return None
        variable = scope.variables[name]
        if not isinstance(variable, GlobalVariable) and scope.level != self.level:
            variable.make_free()
        if variable.is_free:
            importer = self
            while importer is not variable.scope:
                importer.has_imports = True
                importer = importer.outer
        self.encodings[name] = variable
        return variable

    def __str__(self):
        names = {
            ArgumentVariable: "ArgumentVariableNode",
            TemporaryVariable: "TemporaryVariableNode",
            SlotVariable: "SlotVariableNode",
            GlobalVariable: "GlobalVariableNode",
        }
        elements = (f"'{name}'->{names[type(variable)]}" for name, variable in self.variables.items())
        return f"Scope({' '.join(elements)})"


# ---- encoder ----


class Encoder:
    """Assigns a stack location to each value, a tag to each literal, and a
    variable to each name."""

    def __init__(self, compiler):
        self.compiler = compiler
        self.options = compiler.options
        self.globals = self.scope = Scope(self.options.seed)
        self.temp_count = 0
        self.temp_max = 0
        self.outer_counts = []
        self.selectors = Dictionary(self.options.seed)
        self.literals = []
        self.literal_tags = {}
        self.last_tag = 0
        self.method_type = None
        self.implementations = {}

    @property
    def level(self):
        return self.scope.level

    # selectors and types

    def add_selector(self, selector):
        if selector not in self.selectors:
            self.selectors[selector] = mangle(selector)

    def note_implementation(self, selector, type_name, position):
        """Answer how many times the type already implements the selector."""
        key = (type_name, selector)
        count = self.implementations.get(key, 0)
        if count:
            self.compiler.warn(f"{type_name}.{selector} redefined", position)
        self.implementations[key] = count + 1
        return count

    def require_type(self, name, position):
        constructor = self.compiler.intrinsic_types[name]
        self.find(constructor.type_name, position)
        if constructor.selector:
            self.add_selector(constructor.selector)
        return constructor

    def require_booleans(self, position):
        self.find(self.compiler.intrinsic_types["true"].type_name, position)
        self.find(self.compiler.intrinsic_types["false"].type_name, position)

    # scopes

    def begin_scope(self):
        self.scope = Scope(self.options.seed, self.scope)
        return self.scope

    def end_scope(self):
        self.scope = self.scope.outer

    def begin_block(self):
        self.scope.stack_size = self.temp_max
        self.outer_counts.append(self.temp_count)
        self.begin_scope()
        self.temp_count = self.temp_max = 0
        self.scope.level += 1
        return self.scope

    def end_block(self):
        self.scope.stack_size = self.temp_max
        self.end_scope()
        self.temp_max = self.scope.stack_size
        self.temp_count = self.outer_counts.pop()

    # variables

    def declare(self, variable, position):
        if self.scope.find(variable.name) is not None:
            raise CompileError(f"'{variable.name}' is already used", position)
        self.scope.variables[variable.name] = variable
        return variable

    def declare_argument(self, name, position):
        return self.declare(ArgumentVariable(name, self.scope), position)

    def declare_temporary(self, name, position):
        return self.declare(TemporaryVariable(name, self.scope), position)

    def declare_slot(self, name, position, type_node, receiver):
        return self.declare(SlotVariable(name, self.scope, type_node, receiver), position)

    def find(self, name, position):
        variable = self.scope.find(name)
        if variable is None:
            self.declaration(name, position).used = True
            variable = GlobalVariable(name, self.globals)
            self.globals.variables[name] = variable
        return variable

    def declaration(self, name, position):
        node = self.compiler.types.get(name)
        if node is None:
            raise CompileError(f"'{name}' is undefined", position)
        return node

    # stack locations

    def push(self):
        self.temp_count += 1
        self.temp_max = max(self.temp_max, self.temp_count)
        return self.temp_count

    def pop(self, count=1):
        assert self.temp_count >= count, "stack underflow"
        self.temp_count -= count

    # literals

    def next_tag(self):
        self.last_tag += 1
        return self.last_tag

    def encode_literal(self, node):
        """Equal literals in one method share a tag."""
        key = node.key(self.options.original)
        if key not in self.literal_tags:
            self.literals.append(node)
            self.literal_tags[key] = self.next_tag()
        return self.literal_tags[key]

    def take_literals(self):
        literals, self.literals, self.literal_tags = self.literals, [], {}
        return literals
