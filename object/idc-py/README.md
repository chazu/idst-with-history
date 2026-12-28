# idc-py

This is a Python version of `idc1`, the Id compiler that translates `.st` files to C.

`object/boot/src` holds the C files that bootstrap Id. Id is written in Id, so an older Id compiler generated those files. That compiler binary is not in the repository. This program does the same work and needs only Python: from the sources of commit `64c8ed2`, it generates all 85 files, byte for byte.

## Use

Install [mise](https://mise.jdx.dev). It supplies Python and uv.

```sh
mise run verify                     # compare with object/boot/src
mise run test                       # run all tests
uv run idc1 -I../st80 -c ../idc/Scope.st -o Scope.o.c
```

If mise cannot install uv, tell it to use a copy that you already have. Put this in `mise.local.toml`, which git ignores:

```toml
[tools]
uv = "path:/opt/homebrew/opt/uv"
```

The single-letter options are those of the original. `idc1 --help` lists them. These options are new, and the program does not record them in the output:

- `--stamp TEXT` sets the time in the first line.
- `--path-map OLD=NEW` changes the start of the source paths in the output.
- `--slots-capture-self` selects the slot access of the current `object/idc` sources.

## Source files

| File | Original |
| --- | --- |
| `scanner.py` | `Scanner.st`, `ScannerContext.st` |
| `parser.py` | `Parser.st` |
| `nodes.py` | `*Node.st` |
| `encoder.py` | `Encoder.st`, `Scope.st`, `*VariableNode.st` |
| `generator.py` | `CCodeGenerator.st` |
| `compiler.py` | `Compiler.st`, `CompilerOptions.st` |
| `cli.py` | `idc1.st` |
| `st80.py` | the parts of `st80` that affect the output |
| `verify.py` | none: compares the output with the bootstrap |

## Facts that the bootstrap files show

- The order of the selector table is the order of a Smalltalk `Dictionary`. The hash of a string starts from the address of the `String` object, so the order depends on the process. The low bits of that value in the 2008 process were 38 (modulo 512). `BOOTSTRAP_SEED` holds it.
- The time in the first line of each file is `\x04,$`. `strftimeZulu` returned a pointer to a stack buffer that was no longer valid.
- The bootstrap compiler is older than the current sources. In commit `838b3e3` (2008-12-01), a slot in a block began to capture `self` as well as `stateful_self`. The default here is the older behavior.

## Differences from the original

- `-x managed` (`CManagedCodeGenerator.st`) and `-v` do not exist here.
- Without `-o`, the original writes the program inside quotes. This program writes plain C.
- The text of some error messages is different.
