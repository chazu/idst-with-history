"""Compile idc1 with itself, and check that it reproduces itself.

    python -m idcpy.selfhost DIR

1. This compiler writes the C for idc1 and its libraries.  DIR/a has the result, idc1 A.
2. A compiles its own sources.  DIR/b has the result, idc1 B.
3. B compiles the same sources again.  DIR/c has the C code only.

The C code from A and from B must be the same as the C code from this compiler.
"""

import argparse
import os
import re
import subprocess
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path

from .build import Builder
from .cli import parse_arguments
from .compiler import Compiler
from .st80 import Dictionary

FLAGS = {"program": "-m", "shared": "-s", "object": "-c"}
SEEDS = 1024
WORKERS = 4


class NativeBuilder(Builder):
    """Builds with a native idc1, not with the Python compiler."""

    def __init__(self, directory, compiler_directory, **options):
        super().__init__(directory, **options)
        self.compiler_directory = Path(compiler_directory).resolve()
        self.commands = []

    def generate(self, source, output_type):
        source = Path(source).resolve()
        target = self.target(source, output_type)
        paths = [f"-I{self.objects}/st80", f"-I{self.objects}/idc"]
        command = [*paths, FLAGS[output_type], source.name, "-o", str(target)]
        done = subprocess.run(
            [self.compiler_directory / "idc1", *command],
            cwd=source.parent,
            env=dict(os.environ, IDC_LIBDIR=f"{self.compiler_directory}/"),
            capture_output=True,
            encoding="latin-1",
            timeout=60,
        )
        if done.returncode:
            raise SystemExit(f"{source}: {done.stdout}{done.stderr}")
        self.commands.append((source.parent, command, target))
        return target

    def generate_all(self):
        with ThreadPoolExecutor(WORKERS) as pool:
            list(pool.map(lambda item: self.generate(*item), self.sources()))

    def differences(self):
        """The files whose C is not the same as the C of the Python compiler."""
        with ProcessPoolExecutor(WORKERS) as pool:
            results = pool.map(is_same, *zip(*self.commands))
            return [str(target) for (_, _, target), same in zip(self.commands, results) if not same]


def without_stamp(text):
    """The first line has the time and the name of the compiler."""
    return text[text.index("/* with the command:") :]


def is_same(directory, command, target):
    """Compare byte for byte.  The order of the selectors in the C code depends on
    the address of an object in idc1, so find an address that gives the same order.
    """
    os.chdir(directory)
    native = without_stamp(target.read_bytes().decode("latin-1"))
    order = re.findall(r"^static oop s_(\w+)= 0;$", native, re.MULTILINE)
    options, file, _ = parse_arguments(command)
    compiler = Compiler(options)
    if sorted(without_stamp(compiler.compile(file))) != sorted(native):
        return False  # not the same characters, in any order
    selectors = dict(compiler.encoder.selectors.items())
    for seed in range(SEEDS):
        dictionary = Dictionary(seed)
        for selector in compiler.encoder.selectors.values:  # in the order of insertion
            dictionary[selector] = selectors[selector]
        if [mangled for _, mangled in dictionary.items()] == order:
            options.seed = seed
            if without_stamp(Compiler(options).compile(file)) == native:
                return True
    return False


def selfhost(directory, **options):
    """Answer the compilers A and B, and the files that are different."""
    directory = Path(directory)
    a = Builder(directory / "a", **options)
    warnings = a.system()
    b = NativeBuilder(directory / "b", a.directory, **options)
    warnings += b.system()
    c = NativeBuilder(directory / "c", b.directory, **options)
    c.generate_all()
    return warnings, [("A", b), ("B", c)]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory")
    warnings, builders = selfhost(parser.parse_args().directory)
    print(warnings, end="")
    failed = False
    for name, builder in builders:
        different = builder.differences()
        failed |= bool(different)
        total = len(builder.commands)
        print(f"idc1 {name}: {total - len(different)} of {total} files are the same as from Python")
        print("".join(f"  different: {file}\n" for file in different), end="")
    raise SystemExit(failed)


if __name__ == "__main__":
    main()
