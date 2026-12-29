"""Behavior that the bootstrap files do not show.  Each expected result was
checked against the original compiler, built from object/boot/src."""

import re
import sys

import pytest

from idcpy import cli
from idcpy.compiler import Compiler, Options
from idcpy.errors import CompileError

KERNEL = """
{ pragma: type nil nil } { pragma: type integer Integer } { pragma: type wordArray WordArray }
{ pragma: type string String } { pragma: type largePositiveInteger Large }
{ pragma: type vector Vector } { pragma: type fullClosure Block } { pragma: type staticClosure Block }
{ external }
nil () Integer () WordArray () String () Large () Vector () Block ()
{ internal }
"""


def compile_text(tmp_path, text, **options):
    source = tmp_path / "test.st"
    source.write_text(KERNEL + text)
    return Compiler(Options(search_paths=[str(tmp_path)], **options)).compile("test.st")


def compile_expression(tmp_path, expression, **options):
    return compile_text(tmp_path, f"T (a b) T m: x [ {expression} ]", **options)


def literals(code):
    return len(re.findall(r"^  l_\d+= ", code, re.M))


def test_word_array(tmp_path):
    code = compile_expression(tmp_path, "^#{1 -2 -1073741825}")
    assert re.search(r"wl_2\[3\]= \{\s+1,\s+4294967294,\s+3221225471\n\};", code)
    original = compile_expression(tmp_path, "^#{1 -2 -1073741825}", original=True)  # loses the sign
    assert re.search(r"wl_2\[3\]= \{\s+1,\s+2147483646,\s+1073741825\n\};", original)


@pytest.mark.parametrize(
    "expression, original_count",
    [
        ("3 foo: 3", 1),
        ("'a' foo: 'a'", 1),
        ("#{1} foo: #{1}", 1),
        ("1073741823 foo: 1073741823", 1),
        ("1073741824 foo: 1073741824", 2),
        ("#{1073741824} foo: #{1073741824}", 2),
    ],
)
def test_equal_literals_share(tmp_path, expression, original_count):
    """In the original, large integers do not share."""
    assert literals(compile_expression(tmp_path, expression)) == 1
    assert literals(compile_expression(tmp_path, expression, original=True)) == original_count


def test_integer_of_more_than_31_bits(tmp_path):
    """The C must be correct for 32-bit machines, where this is not a SmallInteger."""
    code = compile_expression(tmp_path, "^x + 1073741824")
    assert r'_sendv(s_size_5f_value_5f_, 3, v_Large, (oop)4L, (oop)"\000\000\000\100");' in code
    assert "if ((1 & (long)_1 & (long)_2) && _isSmall(_n= _l + _r))" in code


def test_statement_after_return_is_accepted(tmp_path):
    code = compile_expression(tmp_path, "^1. 2")
    assert "  return _1;\n  _1= l_3;\n" in code


def test_slot_in_block(tmp_path):
    """Since revision 602, a slot in a block also captures self."""
    old = compile_expression(tmp_path, "^[a]", slots_capture_self=False)
    new = compile_expression(tmp_path, "^[a]")
    assert "  ((oop *)_state1)[1]= v_stateful_self;\n" in old
    assert "= v_self;" not in old
    assert "  ((oop *)_state1)[2]= v_stateful_self;\n  ((oop *)_state1)[1]= v_self;\n" in new


def test_sends_are_exactly_typed(tmp_path):
    code = compile_expression(tmp_path, "x foo: 3")
    assert "typedef oop (*_imp2_t)(oop, oop, oop, oop);" in code
    assert "_sendv(s_value_5f_, 2, v_Integer, (oop)3L);" in code
    assert '{ "b", offsetof(struct t_T, v_b), sizeof(oop) }' in code


def test_extra_arguments(tmp_path):
    code = compile_text(tmp_path, "T () T v: a ... [ ^... ] T m: x [ ^x v: x : x ] T n: x [ ^x v: x ]")
    assert "static oop T__v_(oop v__closure, oop v_stateful_self, oop v_self, oop v_a)\n" in code
    assert "{ oop _args[]= { _2, _3 };  _1=_sendx(_args, s_v_, 3, _1, _2, _3); }" in code
    assert "_1=_sendv(s_v_, 2, _1, _2);" in code


def test_closure_in_method(tmp_path):
    code = compile_text(tmp_path, "{ external } _closure () { internal } T () T m [ ^_closure ] [ _closure ]")
    assert code.count("_1= (oop)((struct __send *)v__closure)->closure;") == 1
    assert code.count("_1= v__closure;") == 1  # outside a method it is the type
    with pytest.raises(CompileError, match="not available in a block"):
        compile_text(tmp_path, "{ external } _closure () { internal } T () T m [ ^[_closure] ]")


def test_many_arguments(tmp_path):
    code = compile_expression(tmp_path, "x foo: " + " : ".join("x" * 12))
    assert "typedef oop (*_imp13_t)(" in code and "_imp14_t" not in code


@pytest.mark.parametrize(
    "text, message",
    [
        ("T () T m [ x ]", "'x' is undefined"),
        ("T () T m: x [ |x| x ]", "'x' is already used"),
        ("T () T m [ super m ]", "'super' is undefined"),
        ("T () T m [ 'abc ]", "EOF in string literal"),
        ("T (a) T (b)", "declaration of 'T' conflicts"),
        ("[ #{4294967296} ]", "does not fit in 32 bits"),
        ("[ #{-2147483649} ]", "does not fit in 32 bits"),
        ("{ import: Nope }", "Nope: No such file"),
    ],
)
def test_errors(tmp_path, text, message):
    with pytest.raises(CompileError, match=re.escape(message)):
        compile_text(tmp_path, text)


def test_command_line(tmp_path, monkeypatch):
    (tmp_path / "test.st").write_text(KERNEL + "T () T m [ ^self ]")
    monkeypatch.chdir(tmp_path)
    arguments = ["--stamp", "NOW", "-c", "--path-map", f"{tmp_path.resolve()}=/src", "test.st", "-o", "out.c"]
    monkeypatch.setattr(sys, "argv", ["idc1", *arguments])
    cli.main()
    code = (tmp_path / "out.c").read_text()
    assert code.startswith(
        "/* generated by idc-py at NOW */\n/* with the command: -c test.st -o out.c */\n"
    )
    assert '{ "m", "T", "/src/test.st", 0, ' in code
    assert "void __id__init__test(struct __libid *__libid)" in code
