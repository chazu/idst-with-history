"""Write the bootstrap: the C files from which a machine without idc1 builds idc1.

    python -m idcpy.newboot            write object/boot/src and object/boot/include/id
    python -m idcpy.newboot --check    change nothing, and list the files that are not current

The files do not depend on the machine or on the location of the repository.
A file keeps its old time stamp if nothing else in it changes.
"""

import argparse
import contextlib
import io
import shutil
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from .build import OBJECT, Builder
from .cli import parse_arguments
from .compiler import Compiler
from .selfhost import FLAGS, without_stamp

BOOT = OBJECT / "boot"
SUFFIXES = {"program": ".c", "shared": ".so.c", "object": ".o.c"}
COPIES = {OBJECT / "id/libid.c": BOOT / "src/libid.c", OBJECT / "id/id.h": BOOT / "include/id/id.h"}


def boot_file(source, output_type):
    return BOOT / "src" / f"{source.stem}{SUFFIXES[output_type]}"


def generate(source, output_type):
    target = boot_file(source, output_type)
    command = ["-I../st80", "-I../idc", FLAGS[output_type], source.name, "-o", f"../boot/src/{target.name}"]
    options, file, _ = parse_arguments(command)
    options.path_map = (f"{OBJECT}/", "")
    with contextlib.chdir(source.parent), contextlib.redirect_stderr(io.StringIO()):
        return target, Compiler(options).compile(file)


def generated_files(sources):
    """Answer (path, C code) for each source."""
    with ProcessPoolExecutor() as pool:
        return list(pool.map(generate, *zip(*sources)))


def is_current(path, code):
    return path.exists() and without_stamp(path.read_text("latin-1")) == without_stamp(code)


def newboot(directory, write=True):
    """Answer the paths of the files that were not current."""
    changed = []
    files = generated_files(Builder(directory).sources())
    for path, code in files:
        if not is_current(path, code):
            changed.append(path)
            if write:
                path.write_text(code, "latin-1", newline="")
    for source, path in COPIES.items():
        if source.read_bytes() != path.read_bytes():
            changed.append(path)
            if write:
                shutil.copyfile(source, path)
    for path in sorted({*(BOOT / "src").glob("*.c")} - {path for path, _ in files} - {*COPIES.values()}):
        changed.append(path)  # its source does not exist now
        if write:
            path.unlink()
    return changed


class BootBuilder(Builder):
    """Builds from the C files of the bootstrap.  It does not use this compiler."""

    def __init__(self, directory, **options):
        super().__init__(directory, **options)
        self.cc = [f"-I{BOOT}/include" if item == f"-I{self.objects}" else item for item in self.cc]
        self.libid = BOOT / "src/libid.c"

    def generate(self, source, output_type):
        return shutil.copyfile(boot_file(Path(source), output_type), self.target(source, output_type))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true")
    check = parser.parse_args().check
    changed = newboot(OBJECT / "idc-py/build", write=not check)
    for path in changed:
        print(f"{'not current' if check else 'changed'}: {path.relative_to(OBJECT)}")
    print(f"{len(changed)} files {'are not current' if check else 'changed'}")
    raise SystemExit(check and bool(changed))


if __name__ == "__main__":
    main()
