"""Compiler.st and CompilerOptions.st: finds files and collects declarations."""

import os
import sys
from dataclasses import dataclass, field
from datetime import datetime, timezone

from .encoder import Encoder
from .errors import CompileError
from .generator import Generator
from .nodes import ImportNode, PrototypeNode
from .original import OriginalGenerator
from .parser import Parser
from .st80 import BOOTSTRAP_SEED, tokenized


@dataclass
class Options:
    search_paths: list = field(default_factory=list)
    output_type: str = "shared"  # shared, object, program or windows
    inline_macros: bool = True
    inline_special: bool = True
    inline_arithmetic: bool = True
    inline_cache: bool = False
    command: list = field(default_factory=list)  # recorded in the output

    # These have no equivalent in the original compiler.
    original: bool = False  # generate the same C as the original, for 32-bit machines
    slots_capture_self: bool = True  # false: the behavior before revision 602
    stamp: str = field(default_factory=lambda: f"{datetime.now(timezone.utc):%Y-%m-%d %H:%M:%S Z}")
    path_map: tuple = ("", "")  # replaces the start of each recorded source path
    seed: int = BOOTSTRAP_SEED

    def map_path(self, path):
        old, new = self.path_map
        return new + path[len(old) :] if path.startswith(old) else path


@dataclass
class Constructor:
    """How the generated code builds a literal: "selector" goes to "type_name"."""

    type_name: str
    selector: str | None


INTRINSIC_TYPES = {
    "object": None,
    "nil": None,
    "true": None,
    "false": None,
    "integer": "value_:",
    "largePositiveInteger": "size_:value_:",
    "largeNegativeInteger": "size_:value_:",
    "float": "value_:",
    "character": "value_:",
    "vector": "new_:",
    "symbol": "size_:value_:",
    "string": "size_:value_:",
    "byteArray": "size_:value_:",
    "wordArray": "size_:value_:",
    "objectArray": "size_:value_:",
    "staticClosure": "function_:arity_:",
    "fullClosure": "function_:arity_:outer:state:nlr_:",
}


class Compiler:
    def __init__(self, options):
        self.options = options
        self.search_paths = list(options.search_paths)
        self.parser = None
        self.including = False  # true: keep the types and ignore everything else
        self.saved_including = []
        self.program = []
        self.types = {}
        self.sources = set()
        self.imports = set()
        self.intrinsic_types = {
            name: Constructor("_" + name, selector) for name, selector in INTRINSIC_TYPES.items()
        }

    def compile(self, file_name):
        """Answer the C program for a source file."""
        self.input(file_name)
        generator = OriginalGenerator if self.options.original else Generator
        self.encoder = Encoder(self)
        return generator(self.encoder, self.options).generate(self.program, os.path.basename(file_name))

    def warn(self, message, position):
        print(f"{position}: {message}", file=sys.stderr)

    # directives

    def input(self, name):
        self.read(name, self.including)

    def include(self, name):
        self.read(name, True)

    def import_(self, name):
        library = name.removesuffix(".st")
        if library not in self.imports:
            self.imports.add(library)
            self.program.append(ImportNode(library, self.including, self.parser.position))
        self.read(name, True)

    def external(self):
        self.saved_including.append(self.including)
        self.including = True

    def internal(self):
        if not self.saved_including:
            raise CompileError("not in external section", self.parser.position)
        self.including = self.saved_including.pop()

    def pragma(self, text):
        """{ pragma: type builtInName userDefinedName }"""
        arguments = tokenized(text, " ")
        if len(arguments) != 4 or arguments[1] != "type":
            self.warn(f"unknown pragma: {text}", self.parser.position)
            return
        if arguments[2] not in self.intrinsic_types:
            raise CompileError(f"unknown type: '{arguments[2]}'", self.parser.position)
        self.intrinsic_types[arguments[2]].type_name = arguments[3]

    # source files

    def find_file(self, name):
        directories = [""] if name.startswith("/") else self.search_paths
        for directory in directories:
            for suffix in ("", ".st"):
                path = f"{directory}/{name}{suffix}"
                if os.path.isfile(path) and os.access(path, os.R_OK):
                    return os.path.realpath(path)
        raise CompileError(f"{name}: No such file or directory", self.parser and self.parser.position)

    def read(self, name, including):
        path = self.find_file(name)
        if path in self.sources:
            return
        self.sources.add(path)
        with open(path, encoding="latin-1", newline="") as file:
            text = file.read()
        outer = self.parser, self.including
        self.search_paths.append(os.path.dirname(path))
        self.parser = Parser(text, path, self)
        self.including = including
        while (node := self.parser.parse()) is not None:
            node.add_to(self)
        self.search_paths.pop()
        self.parser, self.including = outer

    # declarations

    def add_node(self, node):
        if not self.including:
            self.program.append(node)

    def add_method(self, node):
        type_node = self.types.get(node.type_name)
        if type_node is None:
            raise CompileError(f"'{node.type_name}' is undefined", node.position)
        if not isinstance(type_node, PrototypeNode):
            raise CompileError(f"'{node.type_name}' is not a type", node.position)
        self.add_node(node)

    def add_type(self, node):
        slots = []
        if node.base is not None:
            base = self.types.get(node.base)
            if base is None:
                raise CompileError(f"'{node.base}' is undefined", node.position)
            if not isinstance(base, PrototypeNode):
                raise CompileError(f"'{node.base}' is not a type", node.position)
            slots += base.slots
        for slot in node.slots:
            if slot in slots:
                raise CompileError(f"'{slot}' is already used", node.position)
            slots.append(slot)
        node.slots = slots
        prior = self.types.get(node.name)
        if prior is None:
            self.types[node.name] = node
            self.program.append(node)
        elif not isinstance(prior, PrototypeNode) or prior.slots != slots:
            self.conflict(node, prior)
        node.external = self.including

    def add_definition(self, node):
        prior = self.types.get(node.name)
        if prior is not None:
            self.conflict(node, prior)
        self.types[node.name] = node
        self.program.append(node)
        node.external = self.including

    def conflict(self, node, prior):
        raise CompileError(f"declaration of '{node.name}' conflicts with {prior.position}", node.position)
