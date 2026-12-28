"""Compile Id programs, build them for this machine, and run them."""

import os
import shutil
import subprocess
from pathlib import Path

import pytest

from idcpy.build import OBJECT, Builder
from idcpy.compiler import Compiler, Options

PROGRAMS = Path(__file__).parent / "programs"

pytestmark = pytest.mark.skipif(shutil.which("cc") is None, reason="there is no C compiler")


@pytest.fixture(scope="session")
def builder(tmp_path_factory):
    builder = Builder(tmp_path_factory.mktemp("native"), cflags=["-O1"])
    assert "warning:" not in builder.system()
    return builder


def run(builder, program, *arguments, **options):
    environment = dict(os.environ, IDC_LIBDIR=f"{builder.directory}/")
    command = [builder.directory / program, *arguments]
    return subprocess.run(
        command, env=environment, check=True, capture_output=True, encoding="latin-1", timeout=60, **options
    ).stdout


def test_values(builder):
    assert "warning:" not in builder.program(PROGRAMS / "values.st")
    assert run(builder, "values") == (PROGRAMS / "values.expected").read_text()


def test_slot_information(builder):
    builder.program(OBJECT / "examples/slotnames/slotnames.st")
    assert "'_arity'->8->8" in run(builder, "slotnames")


def test_closure_data(builder):
    builder.program(OBJECT / "examples/forward/forward.st")
    assert run(builder, "forward") == "Foo two\nBar one\nFoo one: 42\n"


def test_weak_array(builder):
    builder.program(PROGRAMS / "weak.st")
    assert run(builder, "weak") == "1\nnil\n'c'\n'd'\n"


def words(text):
    """The text without the order that a Dictionary gives, which changes from run to run."""
    lines = text.replace("Scope(", "Scope ").replace(") */", " */").splitlines()[1:]
    return sorted(sorted(line.split()) for line in lines)


@pytest.mark.parametrize("name", ["idc/Parser", "idc/SendNode", "idc/idc1", "st80/LargeInteger", "st80/perform"])
def test_native_idc1_and_python_agree(builder, name):
    """idc1 itself, compiled to C by Python, must work as a compiler."""
    source = OBJECT / f"{name}.st"
    command = [f"-I{OBJECT}/st80", "-c", source.name]
    output = builder.directory / "output.c"
    run(builder, "idc1", *command, "-o", output, cwd=source.parent)
    options = Options(
        search_paths=[str(source.parent), str(OBJECT / "st80")],
        output_type="object",
        original=True,
        command=[*command, "-o", str(output)],
    )
    assert words(output.read_text("latin-1")) == words(Compiler(options).compile(str(source)))
