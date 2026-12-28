# Getting Started

You only need a C11 compiler (`cc`, `clang`, or `gcc`) and `make`.

## Build and Install

```sh
git clone <repo-url> superc
cd superc
make
./build/neoc help
```

To install globally (defaults to `PREFIX=/usr/local`):

```sh
make install
make install PREFIX=$HOME/.local
```

And to run the checks:

```sh
make check-lines
make test
```

Search paths and module docs for `include <neo::...>` are listed in the [Standard Library Reference](stdlib/README.md).

## CLI

| Command | Description |
| --- | --- |
| `neoc <file.nc> [args...]` | Compiles into a temp dir and runs, forwarding args and exit code. |
| `neoc build <file.nc> [-o <out>] [cc flags...]` | Generates C11 and compiles with `cc` (`-fwrapv` by default). |
| `neoc obj <file.nc> [-o <out.o>] [cc flags...]` | Compiles to an object file via `cc -c`. |
| `neoc gen <file.nc> [-o <out.c>] [-fno-bounds-check]` | Emits a single C11 file with `#line` directives. |
| `neoc gen --each <file.nc> [-o <out_dir>]` | Emits one `.c` per `.nc` plus a shared header. |
| `neoc test [file\|dir] [-f <substr>] [--exact]` | Runs `test "..."` blocks with per-test timing. |
| `neoc doc <file\|dir> [-o <out.md\|dir>]` | Generates Markdown docs from `//!`/`///` comments and `@tag`s. |
| `neoc fmt <file\|dir> [--check] [--stdout] [--config <path>]` | Formats `.nc` files (reads `.ncfmt` if present). |
| `neoc lsp` | Starts the stdio JSON-RPC Language Server. |
| `neoc --version` / `neoc help` | Prints version or usage. |

You can override the C compiler with `CC` or `--cc <path>`.

## Quick Example

```nc
i32 main(const str[] args) {
    println("Hello, NeoC! argc=${args.len}")
    for (usize i, const str arg in args) {
        println("  [${i}] ${arg}")
    }
    return 0
}
```

```sh
./build/neoc hello.nc foo bar
./build/neoc build hello.nc -o hello -O2
./build/neoc obj lib.nc -o lib.o -O2 -Wall -Wextra -Werror
```

## Shebang Scripts (POSIX)

```nc
#!/usr/bin/env neoc
i32 main(void) {
    println("script ok")
    return 0
}
```

```sh
chmod +x script.nc
./script.nc
```

## C Interop

```nc
include "ext_c_lib.h"

i32 main(void) {
    println("sum=${ext_add(20, 22)}")
    return 0
}
```

```sh
./build/neoc build app.nc -o app ext_c_lib.c -Iinclude -O2
```

## Doc Comments (`neoc doc`)

Use `//!` (or a line-1 `/* ... */` comment) for module docs and `///` above declarations:

```nc
//! Math helpers.

/// Divides two integers.
/// @param a Numerator
/// @param b Denominator
/// @return Quotient
/// @error EmptyError when `b == 0`
/// @example
/// i32 q = div_i32(6, 2) catch 0
i32! div_i32(i32 a, i32 b) {
    if (b == 0) fail EmptyError
    return a / b
}
```

Supported tags: `@param`/`@parameter`, `@return`/`@returns`, `@error`/`@errors`, `@note`, `@warning`, `@deprecated`, `@since`, `@see`, `@example`.

## Formatter Config (`.ncfmt`)

`neoc fmt` walks parent directories looking for `.ncfmt` (or accepts `--config <path>`):

```ini
indent_width = 4     # 1..8
use_tabs = false     # true | false
max_width = 80       # 40..200
semicolons = false   # true | false
brace_style = kr     # kr | allman
final_newline = true # true | false
```

## Bounds Checks

Slice indexing (`s[i]`) is bounds-checked by default. If you want raw indexing without the checks, pass `-fno-bounds-check` to `build` or `gen`.

## Language Server (`neoc lsp`)

`neoc lsp` speaks JSON-RPC over stdio and currently handles:

- Diagnostics on open, change, and save
- Hover signatures and `///` / `@tag` Markdown docs
- Go to definition (locals, fields, methods, enums, cross-file, `include <...>`)
- Document outline (`documentSymbol`)
- Formatting (`neoc fmt` + `.ncfmt`)
- Completion with typed parameter snippet placeholders, contextual bare-`.` enum/field completion, member completion, and `include <neo::...>`

Any LSP-capable editor (VS Code, Neovim, Zed, Helix, Emacs) can run `neoc lsp` for `.nc` files. In the VS Code extension, set `neoc.lsp.path` if `neoc` isn't on your `PATH`.

## Next Steps

- [Language Guide](language-guide.md)
- [Built-ins & Standard Library](builtins-and-stdlib.md)
- [Language Spec](SPEC.md)
