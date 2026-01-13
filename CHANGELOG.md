# Changelog

All commits follow `x.y.z - message/description` (`0.y.z` while pre-1.0.0).

## 0.4.0
- Implemented Phase 1.4 loader, on-demand STD registry, and semantic analyzer:
  - `src/std_map/std_map.h`, `std_map.c`: bitmask STD header tracking, `-lm` flag, lazy runtime flags, concrete slice/result/error registries, and external `#include` list.
  - `src/loader/loader.h`, `loader.c`: headerless `include "foo"` / `"foo.nc"` resolution, include-once deduplication, and C `.h`/`.c` forwarding.
  - `src/sema/sema.h`, `sema.c`, `sema_stmt.c`, `sema_expr.c`: order-independent symbols, unity `static` mangling, implicit `self` const inference, target-typed `.Variant`, strict `.` vs `->`, no static `Type.method()` calls, `guard` exit checks, `fail`/`?`/unhandled `ReturnType!` checks, and standalone interpolation checks.
  - Added `tests/unit/test_sema.c` covering multi-file loading, STD minimality, and 6 negative diagnostics.

## 0.3.0
- Implemented Phase 1.3 unified C11 + NeoC AST and recursive-descent parser:
  - `src/ast/ast.h`: arena-allocated AST types, expressions, statements, and declarations.
  - `src/parser/parser.h`, `parse_type.c`, `parse_expr.c`, `parse_stmt.c`, `parse_decl.c`: order-independent type pre-scan, `fn<...>` types, `ReturnType!`, `include`, `struct`/`packed`/`alignas`/`enum : u8`/`error`/`typedef`, implicit-`self` methods, `guard`, `defer`, classic & pattern `switch`, typed `for` (`in` ranges/slices + C 3-clause), Pratt expressions, interpolation, `embed`, `todo`, `malloc<T>`/`calloc<T>`, and `test "..." { ... }`.
  - Added `tests/unit/test_parser.c`.

## 0.2.0
- Implemented Phase 1.2 lexer under `src/lexer/`:
  - `lexer.h`, `lex_core.c`, `lex_lit.c`: CRLF/LF/CR normalization, `#!` shebang skipping, C preprocessor preservation, interned keywords (`nil`/`EmptyError` kept shadowable as `TOK_IDENT`), all C11/NeoC operators (`...`, `..<`, `+%`, `+|`, `??`, `=>`, etc.), digit separators, binary/width suffixes, hex floats, raw/multiline/wide strings, `"${expr}"` / `L"${expr}"` interpolation, and optional-semicolon newline suppression.
  - Added `tests/unit/test_lexer.c`.

## 0.1.0
- Implemented Phase 1.1 foundation:
  - `src/arena.h`, `src/arena.c`: bump-pointer arena allocator with aligned allocations and zero-init / strdup helpers.
  - `src/str.h`, `src/str.c`: `StrView`, arena-backed `InternTable` with automatic resizing, and growable `StrBuf`.
  - `src/platform.h`, `src/platform.c`: POSIX/Win32 file I/O, temp dir, `.exe` ext, monotonic timer, subprocess exec, and FNV-1a hashing.
  - `src/diag.h`, `src/diag.c`: source manager with CRLF/LF/CR line indexing and caret/hint diagnostic formatter.
  - `src/cli.h`, `src/cli.c`, `src/main.c`: full CLI parser (`run`, `build`, `gen`, `test`, `help`, `version`).
  - `tests/unit/test_foundation.c` and `tests/run_tests.sh`: unit tests and CLI smoke tests.

## 0.0.1
- Updated `src/` style limits to **600 lines max per file** and **80 characters max per line** across `PLAN.md`, `README.md`, `SPEC.md`, and `scripts/check_lines.sh` (added per-line column enforcement with CRLF stripping).

## 0.0.0
- Initialized git repository on `main`.
- Finalized and froze NeoC v1.0 language specification & C11 lowering contract (`SPEC.md`).
- Finalized full language visualization (`neoc_ideation.nc`) and electric-purple brand assets (`assets/neoc_logo.png`, `assets/neoc_file_icon.png`).
- Added phased implementation roadmap (`PLAN.md`), project overview (`README.md`), `.gitignore`, subdir-aware C11 `Makefile`, and 300-line enforcement script (`scripts/check_lines.sh`).
