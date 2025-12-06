<p align="center">
  <img src="assets/neoc_logo.png" alt="NeoC Logo" width="240">
</p>

# NeoC

**NeoC** (`.nc`, CLI: `neoc`) is a modern, zero-GC, strict **ISO C11/C23 superset** with on-demand standard library resolution, clean ergonomics, and direct C ABI compatibility.

> Status: **Spec frozen (v1.0) — ready for Milestone 1 implementation (`0.1.0`).**

## Highlights

- **Strict C11/C23 superset:** Existing C code and headers remain valid with identical ABI and zero runtime overhead.
- **Zero STD includes:** All C STD headers are tracked and emitted strictly on-demand into the generated C11 output.
- **Headerless `include` statements:** `include "utils"` / `include "utils.nc"` / `include <neo::list>` for NeoC files (automatic include-once); `.h`/`.c` for C interop.
- **Explicit static typing & optional semicolons:** C-style `Type name = value` everywhere (no `let`/`var`/`auto`), with `\n`, `\r\n`, or `;` as statement terminators.
- **Practical safety & ergonomics:** `T[]` slices with implicit `T[N]` coercion, `str` / native `wstr` (`L"..."`), compile-time `"${expr}"` interpolation, `nil` + `??` (no optionals), `ReturnType!` + `EmptyError` + auto-trap, `guard (...) else { ... }`, `defer { ... }`, pattern `switch`, `.Variant` inference, implicit-`self` methods (`.` vs `->`), `fn<...>` pointers (no closures), `malloc<T>`/`calloc<T>`, `map<K, V>`, `embed("path")`, `todo()`, and built-in `test "..." { ... }`.

## CLI Commands

```sh
neoc <file.nc> [program args...]                  # build into temp dir and run
neoc build <file.nc> [-o <output>] [cc flags...]  # generate C11 and compile via cc
neoc gen <file.nc> [-o <out.c>]                   # emit single self-contained C11 file
neoc gen --each <file.nc> [-o <out_dir>]          # emit one .c per .nc (Milestone 2)
neoc test [<file.nc> | <dir/>] [-f <s>] [--exact] # run tests with live elapsed timing
neoc help                                         # print usage and flags
```

## Documentation

- [SPEC.md](SPEC.md) — Frozen v1.0 language specification & exact C11 lowering contract
- [PLAN.md](PLAN.md) — Phased implementation roadmap (Milestones 1–3)
- [CHANGELOG.md](CHANGELOG.md) — Versioned commit history
- [neoc_ideation.nc](neoc_ideation.nc) — Full NeoC language showcase

## Development Rules & Tooling

- Every `.c` and `.h` file under `src/` is capped at **600 lines** (split into `src/<module>/` subdirectories when larger) and **80 characters per line**. Verified via `make check-lines`.
- Commits follow `x.y.z - message/description` (`x = 0` until v1.0.0; `y` per feature/phase; `z` per retroactive patch/bugfix).
- Build & check:
  ```sh
  make check-lines   # enforce <= 600 lines/file and <= 80 chars/line under src/
  make               # build build/neoc (-std=c11 -Wall -Wextra -Werror)
  make test          # run line-limit checks + test suite
  ```
