"""The parts of the st80 library whose behavior is visible in the output.

The original compiler writes the selector table, and some comments, in the
iteration order of a Smalltalk Dictionary.  That order depends on the hash of
each key.  Each hash starts from the identityHash of String, which comes from
the address of the String object in the process that ran the compiler.
"""

MASK = 0xFFFFF

# String identityHash in the process that generated the bootstrap, modulo 512.
# It is the only value for which all 85 files come out in the right order.  The
# largest table in those files has 512 slots, so they do not show higher bits.
BOOTSTRAP_SEED = 38


def string_hash(string, seed):
    """SequenceableCollection hash, for a String."""
    if len(string) > 10:
        return seed & MASK
    value = len(string) * 103 + seed
    for char in string:
        value = (value * 82 ^ ord(char) * 6653) & MASK
    return value


class Dictionary:
    """st80 Dictionary with String keys: open addressing with linear probes."""

    def __init__(self, seed):
        self.seed = seed
        self.values = {}
        self.table = [None, None]

    def __contains__(self, key):
        return key in self.values

    def __getitem__(self, key):
        return self.values[key]

    def get(self, key):
        return self.values.get(key)

    def __setitem__(self, key, value):
        if key not in self.values:
            self._place(key)
            self._full_check()
        self.values[key] = value

    def _place(self, key):
        size = len(self.table)
        index = string_hash(key, self.seed) % size
        while self.table[index] is not None:
            index = (index + 1) % size
        self.table[index] = key

    def _full_check(self):
        size = len(self.table)
        tally = size - self.table.count(None)
        if size - tally < max(1, size // 4):
            old = self.table
            self.table = [None] * (size * 2)
            for key in old:
                if key is not None:
                    self._place(key)

    def items(self):
        return [(key, self.values[key]) for key in self.table if key is not None]


def read_integer(text):
    """Integer readFrom:base:, which also accepts a radix: 16rFF."""
    base = 10
    if text.startswith("0x"):
        base, text = 16, text[2:]
    negative = text.startswith("-")
    if text[:1] in ("+", "-"):
        text = text[1:]
    value = 0
    for char in text:
        if char == "r":
            if value < 2:
                raise ValueError("illegal radix in integer constant")
            base, value = value, 0
            continue
        digit = int(char, 36) if char.isascii() and char.isalnum() else -1
        if not 0 <= digit < base:
            raise ValueError(f"illegal digit in integer constant: {text}")
        value = value * base + digit
    return -value if negative else value


def is_small(value):
    """True if the value is a SmallInteger on every machine: a tagged integer of 32 bits.

    The C code makes every other integer from its bytes, also if the value fits a
    SmallInteger of the machine that runs the program.  The C code is thus the same
    for all machines."""
    return -(1 << 30) <= value < 1 << 30


def tokenized(text, delimiters):
    tokens, token = [], ""
    for char in text:
        if char not in delimiters:
            token += char
        elif token:
            tokens.append(token)
            token = ""
    return tokens + [token] if token else tokens
