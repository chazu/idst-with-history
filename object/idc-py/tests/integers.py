"""Write an Id program that does arithmetic near the limits of SmallInteger, and its expected output."""

import math
import random

LIMITS = [0, 1, 7, 255, 256, 46341, 1 << 16, 1 << 24, 1 << 29, 1 << 30, 1 << 31, 1 << 32, 1 << 53]
LIMITS += [1 << 61, 1 << 62, 1 << 63, 1 << 64, 1 << 70, 123456789012345678901234567890]
VALUES = sorted({sign * (limit + step) for limit in LIMITS for step in (-1, 0, 1) for sign in (-1, 1)})
SHIFTS = [0, 1, 2, 7, 8, 9, 29, 30, 31, 32, 33, 61, 62, 63, 64, 65, 100]


def halves():
    """Integers that are halfway between two floats, and their neighbours."""
    for size in (54, 55, 60, 61, 62, 63, 64, 65, 80, 200, 1000):
        for high in ((1 << 53) + 1, (1 << 53) + 3, (1 << 54) - 1):
            for step in (-1, 0, 1):
                yield (high << (size - 54)) + step


def quotient(a, b):
    """The quotient, rounded to 0."""
    return abs(a) // abs(b) * (1 if (a < 0) == (b < 0) else -1)


OPERATORS = {
    "+": lambda a, b: a + b,
    "-": lambda a, b: a - b,
    "*": lambda a, b: a * b,
    "//": lambda a, b: a // b if b else None,
    "\\\\": lambda a, b: a % b if b else None,
    "quo:": lambda a, b: quotient(a, b) if b else None,
    "/": lambda a, b: a // b if b and a % b == 0 else None,
    "bitAnd:": lambda a, b: a & b,
    "bitOr:": lambda a, b: a | b,
    "bitXor:": lambda a, b: a ^ b,
    "gcd:": math.gcd,
    "<": lambda a, b: a < b,
    "<=": lambda a, b: a <= b,
    "=": lambda a, b: a == b,
    "~=": lambda a, b: a != b,
    ">=": lambda a, b: a >= b,
    ">": lambda a, b: a > b,
}
SHIFT_OPERATORS = {
    "<<": lambda a, n: a << n,
    ">>": lambda a, n: a >> n,
    "bitShift:": lambda a, n: a << n if n >= 0 else a >> -n,
}
# "#" stands for the operands.  The compiler writes C for an operator that is in the
# source, and a send for perform:.
INLINE, SEND = "({a} {op} {b})", "({a} perform: #{op} with: {b})"


def cases(seed=1, count=1600):
    chooser = random.Random(seed)
    for number in [*VALUES, *halves()]:
        for a in (number, -number):
            yield f"{a} asFloat truncated", int(float(a))
    for a in VALUES:
        yield f"{a}", a
        yield f"{a} negated", -a
        yield f"({a} = ({a} + 1 - 1))", True
        yield f"({a} hash = ({a} + 1 - 1) hash)", True
    for operators, second in ((OPERATORS, VALUES), (SHIFT_OPERATORS, SHIFTS)):
        for name, function in operators.items():
            for number in range(count // 16 if operators is OPERATORS else count // 5):
                a, b = chooser.choice(VALUES), chooser.choice(second)
                if name == "bitShift:":
                    b = chooser.choice((-b, b))
                if name == "gcd:":  # two large numbers with a common factor
                    factor = chooser.randrange(1, 1 << chooser.randrange(1, 100))
                    a, b = a * factor, b * factor + chooser.choice((0, 0, factor * 12345))
                expected = function(a, b)
                if expected is not None:
                    yield (INLINE if number % 2 else SEND).format(a=a, op=name, b=b), expected


def program(prefix="{ import: st80 }", yes="yes", no="no", per_method=100, **options):
    """Answer the program and its output."""
    lines, output = [], []
    for source, expected in cases(**options):
        if isinstance(expected, bool):
            lines.append(f"  ({source} ifTrue: ['{yes}'] ifFalse: ['{no}']) putln.")
            output.append(yes if expected else no)
        else:
            lines.append(f"  {source} println.")
            output.append(str(expected))
    blocks = ["[\n" + "\n".join(lines[i : i + per_method]) + "\n]" for i in range(0, len(lines), per_method)]
    return prefix + "\n" + "\n".join(blocks) + "\n", "\n".join(output) + "\n"
