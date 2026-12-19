<p align="center">
  <img src="assets/neoc_logo.png" alt="NeoC Logo" width="240">
</p>

# NeoC

**NeoC** (`.nc`, CLI: `neoc`) is a modern, zero-GC, strict **ISO C11/C23 superset** with on-demand standard library resolution, clean ergonomics, and direct C ABI compatibility.

> Status: **NeoC v1.4.0** — self-hosted `.nc` compiler (`src/`), 30-module documented stdlib (`stdlib/neo/`), `neoc doc`, `neoc fmt`, `neoc lsp` (Tier 1 + autocomplete & Swift-like snippets), verified with ASan/UBSan and 3-stage bootstrap fixpoint. Original C11 compiler archived in `src_c/`.

## Highlights

- **Strict C11/C23 superset:** Existing C code and headers remain valid with identical ABI and zero runtime overhead (`va_arg`, `alignas`, `_Atomic`, `double complex`, C string literal concat/init).
- **Zero unused STD includes:** C standard library headers are tracked and emitted strictly on demand into the generated C11 output.
- **Headerless `include` statements:** `include "utils"`, `include "utils.nc"`, or `include <neo::list>` for NeoC files (automatic include-once); `.h`/`.c` for C interop.
- **Explicit static typing & optional semicolons:** C-style `Type name = value` everywhere (no `let`/`var`/`auto`), with `\n`, `\r\n`, or `;` as statement terminators.
- **Practical safety & ergonomics:** `T[]` slices with full `T[N]`/`T[]` → `const T[]` coercion, unified `str` / native `wstr` (`L"..."`), `nil` + `??`, `_` discard placeholder, `ReturnType!` + `EmptyError` + `catch {}` / `catch { ... }`, `guard (...) else { ... }`, `defer { ... }`, pattern `switch`, `.Variant` inference, implicit-`self` methods (`.` vs `->`, including primitive methods and contextual `.map`/`.any`), `fn<...>` pointers, lazy generics with `map<K,V>`/`fn<...>` inference, `malloc<T>`/`calloc<T>`, `map<K, V>`, `embed("path")`, `todo()`, and built-in `test "..." { ... }`.
- **30-module bundled standard library (`neo::*`):** Data structures, functional `map`/`filter`/`reduce`, filesystem & I/O, process spawning, CLI parsing, CSV/JSON/Regex, networking/HTTP, datetime, crypto hashes, encoding, UUID, PRNG, math, SIMD, and threads/mutexes — all with inline `///` docstrings and dedicated docs.

## CLI Commands

```sh
neoc <file.nc> [program args...]                  # build into temp dir and run
neoc build <file.nc> [-o <output>] [cc flags...]  # generate C11 and compile via cc
neoc obj <file.nc> [-o <out.o>] [cc flags...]     # generate C11 and compile to .o (-c)
neoc gen <file.nc> [-o <out.c>]                   # emit single self-contained C11 file
neoc gen --each <file.nc> [-o <out_dir>]          # emit one .c per .nc
neoc test [<file.nc> | <dir/>] [-f <s>] [--exact] # run tests with live elapsed timing
neoc doc <file.nc | dir/> [-o <out.md | dir/>]    # generate Markdown API docs
neoc fmt <file.nc | dir/> [--check] [--stdout]    # format .nc files (optional .ncfmt)
neoc lsp                                          # start LSP server (stdio)
neoc help                                         # print usage and flags
```

## Documentation

### User Documentation
- [Getting Started](docs/getting-started.md) — building, installation, CLI commands, `neoc obj`, shebang scripts, C interop, and VSCode setup
- [Language Guide](docs/language-guide.md) — complete feature tour with runnable examples
- [Built-ins & Standard Library](docs/builtins-and-stdlib.md) — built-ins, built-in type methods, on-demand C11 STD table, and `neo::*` overview
- [Standard Library Reference](docs/stdlib/README.md) — dedicated API docs for all 30 `neo::*` modules
- [Changelog](CHANGELOG.md) — user-facing release notes
- [neoc_ideation.nc](neoc_ideation.nc) — Full NeoC language showcase

### Compiler Development & Specification
- [SPEC.md](SPEC.md) — Frozen v1.0 language specification & exact C11 lowering contract
- [PLAN.md](PLAN.md) — Phased implementation roadmap (Milestones 1–3)
- [Dev Changelog](docs/dev-changelog.md) — internal compiler architecture, optimizations, and self-hosting history

## Development Rules & Tooling

- Every `.nc` file under `src/` (and legacy `.c`/`.h` under `src_c/`) is capped at **600 lines** (split into `src/<module>/` subdirectories when larger) and **80 characters per line**. Verified via `make check-lines`.
- Commits follow `x.y.z - message/description` (`x = 0` until v1.0.0; `y` per feature/phase; `z` per retroactive patch/bugfix).
- Build & check:
  ```sh
  make               # build self-hosted build/neoc from bootstrap/neoc_seed.c + src/
  make check-lines   # enforce <= 600 lines/file and <= 80 chars/line
  make test          # run line-limit checks + full test suite on build/neoc
  make bootstrap     # verify stage2.c == stage3.c fixpoint + full stage2 suite
  make update-seed   # refresh bootstrap/neoc_seed.c from current build/neoc
  make install       # install neoc + stdlib/neo/ to PREFIX (default /usr/local)
  make test-san      # run ASan/UBSan + -Werror audit on compiler, stdlib, and suites
  make test-c        # build & run unit tests for archived C11 compiler (src_c/)
  ```
