"""Build Id programs for this machine, with this compiler and the C compiler.

    python -m idcpy.build DIR             the runtime, the libraries and idc1
    python -m idcpy.build DIR hello.st    the same, and a program: DIR/hello

The libraries are st80.so and idst.so.  A program finds them through the
environment variable IDC_LIBDIR, which must end in "/", or in DIR.
"""

import argparse
import platform
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from .compiler import Compiler, Options

OBJECT = Path(__file__).resolve().parents[3]
NOT_IN_LIBRARY = {"st80", "st80-imports", "test-st80", "idst", "idst-imports", "idc-imports", "idc1"}
LIBRARIES = (("st80", "st80"), ("idc", "idst"))
WARNINGS = ["-Wall", "-Wno-unused", "-Wno-deprecated-non-prototype"]
IS_DARWIN = platform.system() == "Darwin"


class Builder:
    def __init__(self, directory, arch=None, gc=None, cflags=(), objects=OBJECT):
        """gc is the prefix of an installed Boehm collector.  Without it, memory is never freed."""
        self.directory = Path(directory).resolve()
        self.objects = Path(objects)
        self.directory.mkdir(parents=True, exist_ok=True)
        self.libid = self.objects / "id/libid.c"
        self.libraries = ["-lm"]
        self.cc = ["cc", "-std=gnu17", "-O2", "-fno-strict-aliasing", "-fPIC", *WARNINGS, *cflags]
        self.cc += [f"-I{self.objects}", f'-DPREFIX="{self.directory}/"', "-DNDEBUG"]
        self.cc += [f'-DSYSARCH="{arch or platform.machine()}"', f'-DSYSOS="{platform.system().lower()}"']
        if arch:
            self.cc += ["-arch", arch]
        if gc:
            self.cc.append(f"-I{gc}/include")
            self.libraries += [f"-L{gc}/lib", "-lgc"]
        else:
            self.cc.append("-DNO_GC")
        if not IS_DARWIN:
            self.libraries.append("-ldl")

    def run(self, *arguments):
        """Run the C compiler, and answer its warnings."""
        done = subprocess.run([*self.cc, *map(str, arguments)], capture_output=True, text=True)
        if done.returncode:
            raise SystemExit(done.stderr)
        return done.stderr

    def target(self, source, output_type):
        return self.directory / f"{source.stem}{'.o' if output_type == 'object' else ''}.c"

    def generate(self, source, output_type):
        """Compile a .st file to a .c file, and answer the path."""
        source = Path(source).resolve()
        paths = [str(source.parent), str(self.objects / "st80"), str(self.objects / "idc")]
        code = Compiler(Options(search_paths=paths, output_type=output_type)).compile(str(source))
        target = self.target(source, output_type)
        target.write_text(code, "latin-1", newline="")
        return target

    def object(self, source):
        code = self.generate(source, "object")
        target = code.with_suffix("")
        return target, self.run("-c", code, "-o", target)

    def library(self, source, sources=()):
        """Build a shared library from a .st file, and link other .st files into it."""
        code = self.generate(source, "shared")
        with ThreadPoolExecutor() as pool:
            objects = list(pool.map(self.object, sources))
        flags = ["-bundle", "-undefined", "dynamic_lookup"] if IS_DARWIN else ["-shared"]
        target = self.directory / f"{Path(source).stem}.so"
        warnings = self.run(*flags, code, *(path for path, _ in objects), "-o", target)
        return "".join(text for _, text in objects) + warnings

    def program(self, source, *extra):
        code = self.generate(source, "program")
        target = self.directory / Path(source).stem
        flags = [] if IS_DARWIN else ["-rdynamic"]
        return self.run(*flags, code, self.directory / "libid.o", *extra, *self.libraries, "-o", target)

    def members(self, directory):
        """The sources that are linked into a library."""
        sources = sorted((self.objects / directory).glob("*.st"))
        return [path for path in sources if path.stem not in NOT_IN_LIBRARY]

    def sources(self):
        """Every source file of the system, with its output type."""
        for directory, name in LIBRARIES:
            yield self.objects / directory / f"{name}.st", "shared"
            for path in self.members(directory):
                yield path, "object"
        yield self.objects / "idc/idc1.st", "program"

    def system(self):
        """Build everything, and answer the warnings of the C compiler."""
        warnings = self.run("-c", self.libid, "-o", self.directory / "libid.o")
        for directory, name in LIBRARIES:
            warnings += self.library(self.objects / directory / f"{name}.st", self.members(directory))
        return warnings + self.program(self.objects / "idc/idc1.st")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory")
    parser.add_argument("programs", nargs="*")
    parser.add_argument("--arch", help="the architecture, for the -arch option of the C compiler")
    parser.add_argument("--gc", metavar="PREFIX", help="use the Boehm collector installed in PREFIX")
    arguments = parser.parse_args()
    builder = Builder(arguments.directory, arguments.arch, arguments.gc)
    print(builder.system(), end="")
    for program in arguments.programs:
        print(builder.program(program), end="")


if __name__ == "__main__":
    main()
