# idc-py

This is a Python version of `idc1`, the Id compiler that translates `.st` files to C. It has two outputs:

- By default, it writes C that is correct on 64-bit machines. That C needs the runtime in `object/id`. The `idc1` in `object/idc` writes the same C.
- With `--original bootstrap`, it writes the same C as the compiler that generated the 2008 bootstrap (`object/boot/src` in commit `64c8ed2`). That compiler binary is not in the repository. All 85 files are identical, byte for byte.

## Use

Install [mise](https://mise.jdx.dev). It supplies Python and uv.

```sh
mise run build       # build the runtime, the libraries and idc1 in build/
mise run test        # run all tests
mise run selfhost    # compile idc1 with itself, and compare the C
mise run verify      # compare --original bootstrap with the 2008 files, from git
mise run newboot     # write object/boot again from the current sources
```

To build and run a program:

```sh
uv run python -m idcpy.build build ../examples/hw/hw.st
IDC_LIBDIR=$PWD/build/ build/hw
```

Without `--gc PREFIX`, the program never frees memory. `PREFIX` is the place of an installed Boehm collector, for example `/opt/homebrew/opt/bdw-gc`.

To generate only C:

```sh
uv run idc1 -I../st80 -c ../idc/Scope.st -o Scope.o.c
```

If mise cannot install uv, tell it to use a copy that you already have. Put this in `mise.local.toml`, which git ignores:

```toml
[tools]
uv = "path:/opt/homebrew/opt/uv"
```

The single-letter options are those of the original. `idc1 --help` lists them. These options are new, and the program does not record them in the output:

- `--original bootstrap` generates the C of the 2008 bootstrap compiler. `--original upstream` generates the C of the last `idc1` by Ian Piumarta (`object/idc` in the tag `v0.1.0`).
- `--stamp TEXT` sets the time in the first line.
- `--path-map OLD=NEW` changes the start of the source paths in the output.

## 64-bit output

| Subject | Original | Default |
| --- | --- | --- |
| Call of a method | through a variadic type, which fails on Apple arm64 | through a type with the exact number of `oop` parameters |
| C values in a send | `int`, where the method reads the width of a pointer | cast to `oop` |
| Slot offset and size | multiples of 4 | `offsetof` and `sizeof` |
| Integer arithmetic | `int`, and the check depends on overflow | `long long`, with a check that does not depend on overflow |
| `...` in a method | `va_list` | an array that the sender supplies |

A `SmallInteger` has one bit less than a pointer: 63 bits on 64-bit machines, and 31 bits on 32-bit machines. Larger values become large integers. The macros `_isSmall` and `_small`, at the start of each C file, hold this limit. The primitives in `st80` and in `function/objects` use them.

The generated C is the same for all machines. A literal that needs more than 31 bits is thus always made from its bytes, with `size_:value_:`. That method answers a `SmallInteger` if the value fits.

An element of a `WordArray` literal has 32 bits, and can be negative. The original loses the sign.

A send supplies the array for `...` only if it has more arguments than its selector names, as in `foo: 1 : 2`. After the last argument, `...` answers nil. C code in a method with `...` cannot use `va_arg`.

In a method, `_closure` is the closure that holds the method. `_closure data` is thus the value that `methodAt:put:with:` stored. The original gives the wrong object there. In a block, the compiler rejects `_closure`.

The original C also works on arm64 with the runtime in `object/id`, except for methods with `...`.

## Self-compilation

`mise run selfhost` does these steps:

1. Python writes the C for `idc1` and its libraries. The C compiler builds `idc1` A from it.
2. A compiles its own sources. The C compiler builds `idc1` B from the result.
3. B compiles the same sources again.
4. The C from A and from B must be the same as the C from Python, byte for byte after the first line. That line has the time.

The order of the selectors in the C is different each time that `idc1` runs (see below). The comparison calculates that order, and then compares all bytes.

## The bootstrap

`object/boot` has the C files from which a machine without `idc1` builds `idc1`. This compiler generates them from the current `st80` and `idc`, and copies `libid.c` and `id.h` from `object/id`. The files do not contain absolute paths.

After you change a source file, run `mise run newboot`. The tests fail if a file in `object/boot` is not current. `python -m idcpy.newboot --check` lists such files. The tests also build `idc1` from `object/boot` only, and check that it compiles all 85 sources to the same C.

`make` in `object` builds `idc1` from these files, and then builds it again with itself (`stage1`, `stage2`). It uses the garbage collector in `object/gc-8.2.12`. `idcpy.build` does not use that collector.

## Source files

| File | Original |
| --- | --- |
| `scanner.py` | `Scanner.st`, `ScannerContext.st` |
| `parser.py` | `Parser.st` |
| `nodes.py` | `*Node.st` |
| `encoder.py` | `Encoder.st`, `Scope.st`, `*VariableNode.st` |
| `generator.py` | `CCodeGenerator.st` |
| `original.py` | `CCodeGenerator.st` in the tag `v0.1.0`, the parts that are different |
| `compiler.py` | `Compiler.st`, `CompilerOptions.st` |
| `cli.py` | `idc1.st` |
| `st80.py` | the parts of `st80` that affect the output |
| `verify.py` | none: compares the output with the 2008 bootstrap |
| `build.py` | none: builds programs, as the `idc` script does |
| `selfhost.py` | none: compiles `idc1` with itself |
| `newboot.py` | none: writes `object/boot`, as `make newboot` does |

## Facts that the 2008 bootstrap files show

- The order of the selector table is the order of a Smalltalk `Dictionary`. The hash of a string starts from the address of the `String` object, so the order depends on the process. The low bits of that value in the 2008 process were 38 (modulo 512). `BOOTSTRAP_SEED` holds it.
- The time in the first line of each file is `\x04,$`. `strftimeZulu` returned a pointer to a stack buffer that was no longer valid. The current sources do not have this bug.
- The bootstrap compiler is older than the current sources. In commit `838b3e3` (2008-12-01), a slot in a block began to capture `self` as well as `stateful_self`. Only `--original bootstrap` has the older behavior.

## Differences from the original

- `-N 1` has an effect only with `--original`.
- `-x managed` (`CManagedCodeGenerator.st`) and `-v` do not exist here.
- Without `-o`, the original writes the program inside quotes. This program writes plain C.
- The text of some error messages is different.
