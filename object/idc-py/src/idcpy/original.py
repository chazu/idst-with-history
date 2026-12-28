"""The C code that the original compiler writes, byte for byte.

This code is correct only for 32-bit machines.  It exists to verify the rest
of the compiler against object/boot/src.
"""

from .generator import Generator

SEND_SUPER = """
#define _superv(TYP, MSG, N, RCV, ARG...) ({	\\
  struct __send _s= { (MSG), (N), (TYP) };	\\
  _imp_t _imp= _libid->bindv(&_s);		\\
  _s.receiver= (RCV);				\\
  _imp(&_s, _s.receiver, _s.receiver, ##ARG);	\\
})
"""

SEND_NO_CACHE = """
#define _sendv(MSG, N, RCV, ARG...) ({					\\
  struct __send _s= { (MSG), (N), (RCV) };				\\
  ((_imp_t)(_libid->bindv(&_s)))(&_s, _s.receiver, _s.receiver, ##ARG);	\\
})
"""

SEND_INLINE_CACHE = """
struct __entry
{
  oop		    vtable;
  struct __closure *closure;
};

#define _sendv(MSG, N, RCV, ARG...) ({					\\
  struct __send _s={ (MSG), (N), (RCV) };				\\
  ((_imp_t)(_libid->bindv(&_s)))(&_s, _s.receiver, _s.receiver, ##ARG);	\\
})
"""


class OriginalGenerator(Generator):
    name = "Id 1.1"
    variadic_parameter = ", ..."

    def send_macros(self):
        return (SEND_INLINE_CACHE if self.options.inline_cache else SEND_NO_CACHE) + SEND_SUPER

    def raw(self, value):
        return str(value)

    def define_words(self, tag, words):
        self.define_array(f"static int wl_{tag}", words)

    def load_vararg(self, location):
        self.line(f"  _{location}= va_arg(ap, oop);")

    def send(self, send, receiver, wants_value):
        result = f"_{receiver.location}=" if wants_value else ""
        arguments = "".join(f", _{argument.location}" for argument in send.arguments)
        function = f"_superv(v_{send.super_type}, " if send.super_type else "_sendv("
        count = 1 + len(send.arguments)
        self.line(
            f"  {result}{function}{self.selector(send.selector)}, {count}, _{receiver.location}{arguments});"
        )

    def implement_type(self, node):
        name, arguments = node.name, "(oop _closure, oop v_self)"
        sizeof, debug_name, slots = (
            self.function(name, selector) for selector in ("_sizeof", "_debugName", "_slots")
        )
        info = "".join(f' {{ "{slot}", {index * 4}, 4 }},' for index, slot in enumerate(node.slots))
        self.line(f"static size_t {sizeof}{arguments} {{ return sizeof(struct t_{name}); }}")
        self.line(f'static char *{debug_name}{arguments} {{ return "{name}"; }}')
        self.line(
            f"static struct __slotinfo *{slots}{arguments} "
            f"{{ static struct __slotinfo info[]= {{{info} {{ 0, 0, 0 }} }};  return &info[0]; }}"
        )

    def size_of(self, name):
        return f"{self.function(name, '_sizeof')}(0, 0)"

    def declare_variadic(self, arguments):
        self.line("  va_list ap;")
        self.line(f"  va_start(ap, v_{arguments[-1].name});")

    def end_variadic(self):
        self.line("  va_end(ap);")

    def add(self, tags, send, left, right, result):
        self.checked(tags, send, left, right, result, "_l + _r")

    def subtract(self, tags, send, left, right, result):
        self.checked(tags, send, left, right, result, "(_l - _r)")

    def multiply(self, tags, send, left, right, result):
        self.checked(tags, send, left, right, result, "(_l * _r)", " && ((_r == 0) || (_s / _r == _l))")

    def checked(self, tags, send, left, right, result, expression, condition=""):
        self.line("  {")
        self.line(f"    int _l= (long)_{left} >> 1;")
        self.line(f"    int _r= (long)_{right} >> 1;")
        self.line(f"    int _s= {expression};")
        self.line(
            f"    if ({tags}{condition} && ((_s ^ (_s << 1)) >= 0))"
            f"  _{result}= (oop)(long)(_s << 1 | 1);  else {send}"
        )
        self.line("  }")

    def bit_and(self, tags, send, left, right, result):
        self.bitwise(tags, send, left, right, result, f"((long)_{left} & (long)_{right})")

    def bit_or(self, tags, send, left, right, result):
        self.bitwise(tags, send, left, right, result, f"((long)_{left} | (long)_{right})")

    def bit_xor(self, tags, send, left, right, result):
        self.bitwise(tags, send, left, right, result, f"(((long)_{left} ^ (long)_{right}) | 1)")

    def bitwise(self, tags, send, left, right, result, expression):
        self.line(f"  if ({tags} && (_{left} > 0) && (_{right} > 0)) {{")
        self.line(f"    _{result}= (oop){expression};")
        self.line(f"  }} else {send}")

    def shift(self, tags, send, left, right, result):
        self.line(
            f"  {{ int _l= (long)_{left} >> 1,  _r= (long)_{right} >> 1,"
            "  _s= ((_r < 0) ? (_l >> -_r) : (_l << _r));"
        )
        self.line(
            f"    if ({tags} && (   (    (_r >= 0) && (_r <= 31)  && (_l == (_s >> _r))"
            " && ((_s ^ (_s << 1)) >= 0) ) || ((_r < 0) && (_r >= -31)) ))"
            f" _{result}= (oop)(long)(_s << 1 | 1); else {send}"
        )
        self.line("  }")

    def shift_left(self, tags, send, left, right, result):
        self.line("{")
        self.line(f"    int _l= (long)_{left} >> 1, _r= (long)_{right} >> 1, _s= (_l << _r);")
        self.line(
            f"    if ({tags} && (_r >= 0) && (_r <= 31) && (_l == (_s >> _r)) && ((_s ^ (_s << 1)) >= 0))"
            f" _{result}= (oop)(long)(_s << 1 | 1); else {send}"
        )
        self.line("  }")

    def shift_right(self, tags, send, left, right, result):
        self.line("  {")
        self.line(f"    int _l= (long)_{left} >> 1, _r= (long)_{right} >> 1, _s= (_l >> _r);")
        self.line(
            f"    if ({tags} && (_r >= 0) && (_r <= 31))"
            f" _{result}= (oop)(long)(_s << 1 | 1); else {send}"
        )
        self.line("  }")
