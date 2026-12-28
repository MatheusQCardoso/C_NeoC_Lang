<p align="center">
  <img src="assets/neoc_logo.png" alt="NeoC Logo" width="240">
</p>

# NeoC

NeoC (`.nc`, CLI: `neoc`) is a C11/C23 superset I built that compiles down to plain C11. There is no garbage collector, no separate runtime library to link, and the generated C file only includes the standard headers your code actually uses.

Current version: **1.4.6**. The compiler is self-hosted in `src/` and bootstrapped from `bootstrap/neoc_seed.c`; the original C11 compiler is still sitting in `src_c/` for reference and unit tests.

## What NeoC adds

- Existing C11/C23 code, headers, ABI, and linkage keep working as they are (`va_arg`, `alignas`, `_Atomic`, `double complex`, C string literal concat/init).
- Generated C11 only emits `#include <...>` headers and runtime helpers that are actually referenced.
- NeoC files don't need `.h` files. `include "utils"`, `include "utils.nc"`, or `include <neo::list>` pull in a `.nc` file once; `.h` and `.c` includes stay straight C interop.
- Types are always explicit (`Type name = value`), and semicolons are optional on single-statement lines (`\n`, `\r\n`, or `;`).
- Language additions: bounds-checked `T[]` slices, a unified `str` type plus native `wstr`, `nil` with `??`, `_` discards, `ReturnType!` errors with `catch`/`guard`/`defer`, pattern `switch`, `.Variant` inference, implicit-`self` methods (`.` on values, `->` on pointers), `fn<...>` function pointers, lazy `<T>` generics, `map<K, V>`, `malloc<T>`/`calloc<T>`, `embed()`, `todo()`, and built-in `test` blocks.
- 30 pure-NeoC modules under `stdlib/neo/` covering data structures, `map`/`filter`/`reduce`, filesystem and I/O, process spawning, CLI parsing, CSV/JSON/regex, TCP/UDP/HTTP, datetime, hashing, encoding, UUIDs, PRNG, math, SIMD, and threads.

## CLI

```sh
neoc <file.nc> [args...]                   # build into temp dir and run
neoc build <file.nc> [-o <out>] [cc...]    # compile to executable
neoc obj <file.nc> [-o <out.o>] [cc...]    # compile to object file (-c)
neoc gen <file.nc> [-o <out.c>]            # emit single C11 file
neoc gen --each <file.nc> [-o <dir>]       # emit one .c per .nc
neoc test [file|dir] [-f <s>] [--exact]    # run test blocks
neoc doc <file|dir> [-o <out.md|dir>]      # generate Markdown API docs
neoc fmt <file|dir> [--check] [--stdout]   # format .nc files (.ncfmt optional)
neoc lsp                                   # start LSP server on stdio
neoc help                                  # show usage
```

## Docs

- [Getting Started](docs/getting-started.md): building, installing, CLI usage, C interop, `neoc doc`/`fmt`/`lsp`
- [Language Guide](docs/language-guide.md): syntax and features with examples
- [Built-ins & Standard Library](docs/builtins-and-stdlib.md): built-ins, type methods, on-demand C headers
- [Standard Library Reference](docs/stdlib/README.md): API docs for all 30 `neo::*` modules
- [Changelog](docs/CHANGELOG.md): release notes
- [Language Spec](docs/SPEC.md): v1.0 contract and C11 lowering rules
- [Dev Changelog](docs/dev-changelog.md): internal compiler notes

## Building

```sh
make               # build build/neoc from bootstrap/neoc_seed.c + src/
make check-lines   # enforce <= 600 lines/file and <= 80 chars/line under src/
make test          # run line checks and test suite
make bootstrap     # verify stage2.c == stage3.c fixpoint and rerun tests
make update-seed   # refresh bootstrap/neoc_seed.c from build/neoc
make test-c        # build and test archived C11 compiler in src_c/
```
