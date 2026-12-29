"""idc1.st: the command line.  Single-letter options are those of the original."""

import argparse
import sys

from .compiler import Compiler, Options
from .errors import CompileError


def parse_arguments(arguments):
    """Answer (options, input file, output file or None)."""
    extensions = argparse.ArgumentParser(add_help=False, allow_abbrev=False)
    extensions.add_argument("--stamp", help="the text to record as the time of generation")
    extensions.add_argument(
        "--path-map", metavar="OLD=NEW", help="replace OLD at the start of recorded source paths"
    )
    extensions.add_argument(
        "--original",
        choices=["bootstrap", "upstream"],
        help="generate the same C as the original idc1, for 32-bit machines: "
        "the idc1 that generated object/boot/src, or the last one by Ian Piumarta",
    )
    parser = argparse.ArgumentParser(prog="idc1", description="Compile Id source to C.", parents=[extensions])
    parser.add_argument("file")
    parser.add_argument("-I", dest="paths", metavar="DIR", action="append", default=[], help="search DIR for source files")
    parser.add_argument("-o", dest="output", metavar="FILE", help="write to FILE, not to standard output")
    output_type = parser.add_mutually_exclusive_group()
    for flag, value, text in (
        ("-s", "shared", "generate a shared library (default)"),
        ("-c", "object", "generate an object file for a library"),
        ("-m", "program", "generate a main program"),
        ("-w", "windows", "generate a Windows program without a console"),
    ):
        output_type.add_argument(flag, dest="output_type", action="store_const", const=value, help=text)
    parser.set_defaults(output_type="shared")
    parser.add_argument("-g", action="store_true", help="accepted and ignored")
    parser.add_argument("-M", action="store_true", help="do not inline control structures")
    parser.add_argument("-S", action="store_true", help="do not inline == and ~~")
    parser.add_argument("-T", action="store_true", help="do not inline integer arithmetic")
    parser.add_argument("-N", choices="01", default="0", metavar="LEVEL", help="cache level, only for --original: 0 or 1")
    parser.add_argument("-x", choices=["native"], default="native", metavar="MODEL", help="execution model: native")

    parsed = parser.parse_args(arguments)
    _, command = extensions.parse_known_args(arguments)  # the original options only
    paths = parsed.paths[::-1]
    options = Options(
        search_paths=paths if "." in paths else [".", *paths],
        output_type=parsed.output_type,
        inline_macros=not parsed.M,
        inline_special=not parsed.S,
        inline_arithmetic=not parsed.T,
        inline_cache=parsed.N == "1",
        command=command,
        original=parsed.original is not None,
        slots_capture_self=parsed.original != "bootstrap",
    )
    if parsed.stamp is not None:
        options.stamp = parsed.stamp
    if parsed.path_map is not None:
        old, equals, new = parsed.path_map.partition("=")
        if not equals:
            parser.error("--path-map needs OLD=NEW")
        options.path_map = (old, new)
    return options, parsed.file, parsed.output


def main():
    options, file, output = parse_arguments(sys.argv[1:])
    try:
        text = Compiler(options).compile(file)
    except (CompileError, OSError) as error:
        sys.exit(str(error))
    data = text.encode("latin-1")
    if output is None:
        sys.stdout.buffer.write(data)
    else:
        with open(output, "wb") as stream:
            stream.write(data)
