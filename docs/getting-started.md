# Getting Started with NeoC

**NeoC** (`.nc`, CLI: `neoc`) is a zero-GC, strict **ISO C11/C23 superset** compiler that lowers `.nc` programs to clean C11 with strictly on-demand C standard library `#include <...>` emission.

## Prerequisites

- A C11 compiler (`cc`, `clang`, or `gcc`)
- `make`
- Optional: `sh` for running the test suite

## Building `neoc`

```sh
git clone <repo-url> superc
cd superc
make
./build/neoc help
```

You can also install `neoc` and the bundled `stdlib/neo/` modules globally, or run the full line-limit and conformance suite:

```sh
make install                # installs to PREFIX (default /usr/local)
make install PREFIX=$HOME/.local
make check-lines
make test
```

When resolving `include <neo::...>`, `neoc` searches in order:
1. `$NEOC_HOME/stdlib/`
2. `<neoc_exe_dir>/../share/neoc/stdlib/`
3. `<neoc_exe_dir>/../stdlib/`
4. `./stdlib/`

See the [Standard Library Reference](stdlib/README.md) for all 30 bundled modules.

## CLI Commands

| Command | Description |
| --- | --- |
| `neoc <file.nc> [args...]` | Compiles into an OS temp directory and runs immediately, forwarding program arguments and exit code. |
| `neoc build <file.nc> [-o <out>] [cc flags...]` | Generates C11 and compiles via `cc` (passing `-fwrapv` by default). Forwards flags like `-O2`, `-g`, `-I...`, `-L...`, `-l...`, `-fno-bounds-check`. |
| `neoc obj <file.nc> [-o <out.o>] [cc flags...]` | Generates C11 internally and compiles to an object file via `cc -c <tmp.c> -o <out.o>` (defaults to `<basename>.o`, omits link-only `-lm`). |
| `neoc gen <file.nc> [-o <out.c>] [-fno-bounds-check]` | Emits a single self-contained unity C11 file with `#line` directives pointing back to the original `.nc` files. |
| `neoc gen --each <file.nc> [-o <out_dir>]` | Emits one `.c` file per referenced `.nc` file plus a shared `neoc_shared.h` header. |
| `neoc test [<file.nc> \| <dir/>] [-f <substr>] [--exact]` | Discovers and runs `test "..."` blocks with live `[PASS]`/`[FAIL]` output and elapsed timing. |
| `neoc doc <file.nc \| dir/> [-o <out.md \| dir/>]` | Generates Markdown API docs from `///` / `//!` comments and `@tag` metadata (`@param`/`@parameter`, `@return`/`@returns`, `@error`/`@errors`, `@note`, `@warning`, `@deprecated`, `@since`, `@see`, `@example`). |
| `neoc fmt <file.nc \| dir/> [--check] [--stdout] [--config <path>]` | Formats `.nc` files to canonical NeoC style (optional `.ncfmt` config auto-discovered in parent dirs). |
| `neoc lsp` | Starts the JSON-RPC Language Server over stdio (diagnostics, hover, go-to-def, outline, formatting, autocomplete & Swift-like snippets). |
| `neoc --version` | Prints the compiler version. |
| `neoc help` (`-h`, `--help`) | Prints usage and flags. |

Respects the `CC` environment variable or `--cc <path>` to choose the underlying C compiler.

## Your First Program

```nc
i32 main(const str[] args) {
    println("Hello, NeoC! argc=${args.len}")
    for (usize i, const str arg in args) {
        println("  [${i}] ${arg}")
    }
    return 0
}
```

Run it directly:

```sh
./build/neoc hello.nc foo bar
```

Or compile a standalone binary or linkable object file:

```sh
./build/neoc build hello.nc -o hello -O2
./hello foo bar

./build/neoc obj lib.nc -o lib.o -O2 -Wall -Wextra -Werror
```

## Shebang Scripts (POSIX)

If line 1 starts with `#!`, the lexer skips it automatically:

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

NeoC accepts valid C11 verbatim and interoperates directly with C headers and object/source files:

```nc
include "ext_c_lib.h"

i32 main(void) {
    const i32 sum = ext_add(20, 22)
    println("sum=${sum}")
    return 0
}
```

Compile together with C sources and flags:

```sh
./build/neoc build app.nc -o app ext_c_lib.c -Iinclude -O2
```

## Documentation Comments (`neoc doc`)

Use `//!` for module docs (or a leading `/* ... */` comment on line 1) and `///` above public declarations:

```nc
//! Math helpers.

/// Divides two integers.
/// @param a Numerator
/// @param b Denominator
/// @return Integer quotient
/// @error EmptyError when `b == 0`
/// @note Truncates toward zero.
/// @example
/// i32 q = div_i32(6, 2) catch 0
i32! div_i32(i32 a, i32 b) {
    if (b == 0) fail EmptyError
    return a / b
}
```

Supported tags: `@param`/`@parameter`, `@return`/`@returns`, `@error`/`@errors`, `@note`, `@warning`, `@deprecated`, `@since`, `@see`, `@example`.

## Formatting Configuration (`.ncfmt`)

`neoc fmt` uses canonical NeoC defaults and optionally reads `.ncfmt` (from parent directories or `--config <path>`):

```ini
indent_width = 4     # 1..8
use_tabs = false     # true | false
max_width = 80       # 40..200
semicolons = false   # true | false
brace_style = kr     # kr | allman
final_newline = true # true | false
```

## Bounds Checks

Slice indexing (`s[i]`) is bounds-checked by default and aborts with source location on out-of-bounds access. Disable checks with `-fno-bounds-check`:

```sh
./build/neoc build app.nc -o app -fno-bounds-check
./build/neoc gen app.nc -fno-bounds-check -o app.c
```

## Language Server (`neoc lsp`)

`neoc lsp` speaks JSON-RPC over `stdin`/`stdout` and provides Tier 1 IDE features:

- Live diagnostics (`textDocument/publishDiagnostics`) on open/change/save
- Hover signatures with `///` and `@tag` Markdown docs
- Go to definition (locals, struct fields/methods, enums, cross-file, `include <...>`)
- Document outline (`textDocument/documentSymbol`)
- Document formatting (`textDocument/formatting` via `neoc fmt` + `.ncfmt`)
- Basic autocomplete & Swift-like function/method snippet completion (parameter tab-stop placeholders, contextual bare-`.` enum/field completion, `obj.`/`ptr->` members, `Enum.` variants, `include <neo::...>`)

Any LSP-capable editor (Neovim, Zed, Helix, Emacs) can launch `neoc lsp` directly for `.nc` files.

## VSCode Extension

Syntax highlighting, snippets, language configuration, the `.nc` file icon, and the built-in `neoc lsp` client live in `superc_vscode`:

```sh
ln -s /path/to/superc_vscode ~/.vscode/extensions/neoc-vscode-0.3.1
```

Configure `neoc.lsp.path` if `neoc` is not on your `PATH`, then run **Developer: Reload Window** in VSCode.

## Next Steps

- [Language Guide](language-guide.md) — every NeoC syntax and language feature with examples
- [Built-ins & Standard Library](builtins-and-stdlib.md) — built-in functions, methods, on-demand C STD mapping, and `stdlib/neo/`
- [SPEC.md](SPEC.md) — frozen v1.0 language contract and exact C11 lowering rules
