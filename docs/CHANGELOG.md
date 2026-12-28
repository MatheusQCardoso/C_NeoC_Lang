# Changelog

User-facing release notes for **NeoC** (`.nc`, CLI: `neoc`).
For internal compiler architecture, optimizations, and self-hosting development notes, see [`docs/dev-changelog.md`](dev-changelog.md).

All releases follow `x.y.z - message/description` (`0.y.z` while pre-1.0.0).

## 1.4.6
- Updated documentation across `README.md` and `docs/` and fixed stale links.

## 1.4.5
- Moved documentation files (`CHANGELOG.md`, `SPEC.md`) into `docs/`, updated documentation links and `docs/getting-started.md`, and removed `examples/`.

## 1.4.4
- Removed obsolete ideation files (`neoc_ideation.nc`, `super_c_ideation.c`, `super_c_playground.c`) and cleaned up their references.

## 1.4.3
- Added contextual bare-`.` autocomplete in `neoc lsp`: suggests enum/tagged-union variants (with payload snippets) and struct literal fields directly inside calls (e.g. `operate(3, 5, .|)` and `"${operate(3, 5, .|)}"`), `switch (expr) { .| }`, assignments/comparisons (`Operation x = .|`, `op == .|`), `return .|` / `=> .|`, `fail .|`, and `Pt{ .| }`.

## 1.4.2
- Fixed `.Variant` enum shorthands (and context-dependent literals) in generic calls: concrete parameter types like `Operation` in `operate<T>(T a, T b, Operation op)` now propagate to arguments (`operate(3, 5, .ADD)`), explicit type args (`id_op<Operation>(.SUB)`) and sibling-inferred args (`pair_eq(Operation.ADD, .ADD)`) work cleanly, and duplicate diagnostics are eliminated.

## 1.4.1
- Fixed `include <neo::...>` / `include "..."` autocomplete duplicating prefixes (e.g., `include <neo:neo::cli>`): completions now emit an explicit LSP `textEdit` replacement range covering the full include path token.

## 1.4.0
- Added basic autocomplete and Swift-like function/method snippet completion to `neoc lsp` (`textDocument/completion`): locals, globals, types, built-ins, keywords, `obj.`/`ptr->` fields & methods (including `str`, slices, maps, and primitive methods), `Enum.` / tagged-union payload constructors, and `include <neo::...>` modules. Selecting a function/method inserts typed argument placeholders (e.g. `add(${1:i32 a}, ${2:i32 b})`) ready to Tab through.

## 1.3.0
- Added Tier 1 `neoc lsp` Language Server (JSON-RPC over stdio): live diagnostics, hover signatures with `///`/`@tag` Markdown docs, go-to-definition (locals, fields, methods, enums, cross-file, `include <...>`), document outline (`documentSymbol`), and formatting (`neoc fmt` + `.ncfmt`).

## 1.2.0
- Added `neoc fmt <file.nc | dir/> [--check] [--stdout] [--config <path>]` canonical source formatter with optional `.ncfmt` config (`indent_width`, `use_tabs`, `max_width`, `semicolons`, `brace_style`, `final_newline`).

## 1.1.0
- Added `neoc doc <file.nc | dir/> [-o <out.md | dir/>]` Markdown documentation generator supporting `//!` module comments, `///` docstrings, and `@param`/`@parameter`, `@return`/`@returns`, `@error`/`@errors`, `@note`, `@warning`, `@deprecated`, `@since`, `@see`, and `@example` metadata tags.

## 1.0.0
- First complete release of **NeoC** (`neoc 1.0.0`):
  - Self-hosted ISO C11/C23 superset compiler with strictly on-demand STD `#include` emission, `neoc` (`run`/`build`/`obj`/`gen`/`gen --each`/`test`), and `make install`.
  - 30-module pure-NeoC standard library (`stdlib/neo/`) with inline `///` docstrings and dedicated per-library docs under [`docs/stdlib/`](stdlib/README.md).
  - Verified with zero compiler warnings, full test suite, ASan/UBSan hardening (`make test-san`), and cross-compiler CI (GCC & Clang).

## 0.54.0
- Fixed uninitialized `str` buffer allocations in [`neo::cli`](stdlib/cli.md), [`neo::list`](stdlib/list.md), [`neo::collections`](stdlib/collections.md), and [`neo::sort`](stdlib/sort.md) caught under AddressSanitizer.
- Added `make test-san` (ASan + UBSan + `-Wall -Wextra -Werror`) and GitHub Actions CI matrix (Linux GCC, Linux Clang, macOS Clang).

## 0.53.0
- Added dedicated per-library documentation for all 30 standard library modules under [`docs/stdlib/`](stdlib/README.md).
- Separated user-facing release notes (`CHANGELOG.md`) from internal compiler development history ([`docs/dev-changelog.md`](dev-changelog.md)).
- Updated [`README.md`](../README.md), [`docs/getting-started.md`](getting-started.md), [`docs/language-guide.md`](language-guide.md), and [`docs/builtins-and-stdlib.md`](builtins-and-stdlib.md) to reflect current NeoC features, `neoc obj`, `make install`, and `stdlib/neo/`.

## 0.52.0
- Added `///` docstrings to every public function and method across all 30 `stdlib/neo/` modules.

## 0.51.0
- Added functional `map`, `filter`, `reduce`, `any`, `all`, and `for_each` methods to `List<T>` (`neo::list`).
- Added [`neo::iter`](stdlib/iter.md) with generic `map`/`filter`/`reduce`, zero-allocation `*_into` helpers, predicates, and `map<K, V>` transforms (`map_values`, `map_filter`, `map_reduce`, `map_keys`, `map_vals`).
- Allowed `map` and `any` as contextual method/member names after `.` and `->`.

## 0.50.0
- Eliminated `const`-qualifier discard warnings across all `stdlib/neo/` modules.
- Enabled full slice coercion (`T[N]` → `T[]`/`const T[]` and `T[]` → `const T[]`) across direct, generic, and method calls.
- Improved generic type inference for arrays, `map<K, V>`, and `fn<...>` function pointers (including passing plain function names).
- Made returning conditional expressions (`cond ? self.s : ""`) on owned `str` fields safe without aliasing into caller-freed temporaries.

## 0.49.0
- Added [`neo::csv`](stdlib/csv.md) (RFC 4180 parser & formatter with quoted/multiline fields).
- Added [`neo::json`](stdlib/json.md) (RFC 8259 parser & serializer with escapes and `\uXXXX` surrogate pairs).
- Added [`neo::regex`](stdlib/regex.md) (linear-time Thompson NFA regex engine).

## 0.48.0
- Added [`neo::process`](stdlib/process.md) (shell-free process spawn, run, wait, kill, and stdout capture on POSIX).
- Added [`neo::console`](stdlib/console.md) (TTY detection, ANSI color/style helpers, screen clear, and line prompt).
- Added [`neo::cli`](stdlib/cli.md) (declarative `--flag`, `--k=v`, `--k v`, `-k v`, `--`, and positional parser).

## 0.47.0
- Expanded [`neo::math`](stdlib/math.md) with additional constants (`MATH_E`, `MATH_SQRT2`, `MATH_DEG2RAD`, `MATH_RAD2DEG`), scalar/integer helpers (`gcd`, `lcm`, `pow2`), and full `Complex` arithmetic.
- Added [`neo::random`](stdlib/random.md) (`xoshiro256**` PRNG, OS seeding, ranges, byte fill, Fisher-Yates shuffle).
- Added [`neo::uuid`](stdlib/uuid.md) (UUID v4 and time-ordered RFC 9562 UUID v7).
- Added [`neo::hash`](stdlib/hash.md) (FNV-1a, DJB2, CRC-32, SHA-256, HMAC-SHA256, constant-time compare).
- Added [`neo::encoding`](stdlib/encoding.md) (hex, Base64, Base64URL, URL percent-encoding).
- Added [`neo::collections`](stdlib/collections.md) (`Stack<T>`, circular ring-buffer `Queue<T>`, `Set<T>`).

## 0.46.0
- Added `neoc obj <file.nc> [-o <out.o>] [cc flags...]` to compile a NeoC file directly into a C-compatible object file.

## 0.45.0
- Added [`neo::datetime`](stdlib/datetime.md) (civil/Unix conversion, calendar math, ISO-8601 parse/format with timezone offsets).
- Added [`neo::net`](stdlib/net.md) (portable POSIX/Win32 TCP and UDP sockets).
- Added [`neo::http`](stdlib/http.md) (HTTP/1.1 URL/request/response parser with chunked decoding, builders, client, and server helpers).

## 0.44.0
- Added [`neo::mem`](stdlib/mem.md), [`neo::env`](stdlib/env.md), [`neo::path`](stdlib/path.md), [`neo::os`](stdlib/os.md), [`neo::io`](stdlib/io.md), and [`neo::sort`](stdlib/sort.md).
- Expanded [`neo::fs`](stdlib/fs.md) with `FsError`, `read_all`, `read_line`, `fs_exists`, `fs_is_dir`, `fs_file_size`, `fs_read_file`, `fs_write_file`, `fs_append_file`, `fs_remove`, `fs_rename`, and `fs_mkdir`.

## 0.43.0
- Promoted the self-hosted NeoC compiler to the default compiler (`make` builds `build/neoc` directly with any C11 compiler) and added `make install`.
- Enabled global `include <neo::...>` resolution from any working directory (`$NEOC_HOME/stdlib/`, install prefix, repo `./stdlib/`).
- Added native `va_arg(ap, Type)` support for C variadic interop.

## 0.42.0
- Added C11 adjacent string literal concatenation (`"a" "b"`, `r"a" r"b"`, `L"a" L"b"`).
- Added C-array string literal initialization (`char buf[N] = "..."`, `wchar_t w[N] = L"..."`).
- Added a clear compile error when passing a non-literal `str` directly to `printf`-family or C variadic functions.

## 0.41.0
- Completed full self-hosting bootstrap verification across the entire NeoC language and test suite.

## 0.40.0
- Fixed bare `map<K, V>` zero-initialization (`= {0}`).

## 0.23.0 – 0.39.0
- Added full-width wrapping (`+%`, `-%`, `*%`) and saturating (`+|`, `-|`, `*|`) integer arithmetic, front-end `const` mutation diagnostics, and multi-field tagged union payloads/destructuring (`0.23.0`).
- Added owned-`str` lifecycle management inside `map<K, V>` and `O(N log N)` `.sort_by()` (`0.24.0`).
- Added native C `switch` jump-table lowering and branch-prediction hints (`0.25.0`).
- Fixed decimal float exponent/suffix lexing (`1e-9`, `3.14f`) and `getenv` interop (`0.38.0`).
- *Entries `0.26.0`–`0.37.0` and `0.39.0`–`0.40.0` are internal compiler optimizations and self-hosting milestones; see [`docs/dev-changelog.md`](dev-changelog.md).*

## 0.22.0
- Added `switch` on `str`/`wstr`, zero-copy `str`/`wstr` slicing (`s[lo..<hi]`, `s[lo...hi]`), runtime slice bounds checks, and `str += expr`.

## 0.21.0
- Unified all UTF-8 strings onto a single `str` type (zero-alloc borrowed literals/views and auto-freed owned `"${expr}"` / mutable strings with `.cstr()`, `.push_str()`, `.push_char()`, `.clear()`, `.free()`).

## 0.19.0
- Added read-only user-defined methods on the 17 NeoC primitive types (`i8`..`i64`, `isize`, `u8`..`u64`, `usize`, `f32`, `f64`, `bool`, `char`, `wchar`, `str`, `wstr`).

## 0.18.0
- Replaced `error Name { ... }` with `enum Name : Error { ... }`, freeing `error` as a normal identifier.

## 0.17.0 – 0.17.1
- Added compile-time duplicate `switch` pattern and duplicate `default` arm detection (allowing guarded fallback arms) and updated language guide examples.

## 0.16.0 – 0.16.1
- Reorganized `stdlib/neo/` into `arena`, `list` (with default heap backing `list_new<T>()`), `time` (plain value-returning helpers), `fs`, `thread`, `sync`, `math`, `vec`, and `simd`.
- Added user guides under `docs/`.

## 0.15.0 – 0.15.1
- Added `_` discard placeholder and error-less `catch { ... }` handler blocks.
- Made the `.nc` file icon background transparent for both light and dark themes.

## 0.14.1
- Slimmed generated C output for `main(const str[] args)` scripts by omitting unused `<stdbool.h>`, `<string.h>`, and `nc_str_eq`.

## 0.10.0 – 0.13.0
- Added initial `stdlib/neo/` modules, `neoc_ideation.nc` end-to-end compilation, `-fno-bounds-check` on `neoc gen`, and spec conformance fixes (`0.10.0`, `0.13.0`).

## 0.9.0
- Added external C header ingestion, `neoc gen --each`, generic struct methods, `a in lo...hi`/`lo..<hi`, `to_cstr`, `.binary_search`, `thread_local`, and `alignas(N)`.

## 0.8.0
- Added `tagged union`, default & named arguments, struct field defaults, slice variadics, and native `map<K, V>`.

## 0.7.0
- Added unconstrained lazy generics (`<T>`), `comptime switch (T)`, `typeof`, `nameof`, and `typeinfo(T)`.

## 0.6.0
- Added `neoc test` runner with live timing, filtering, and directory discovery, plus `embed()` and `todo()`.

## 0.1.0 – 0.5.0
- Initial NeoC compiler implementing the v1.0 specification: CLI (`run`/`build`/`gen`/`test`/`help`/`--version`), lexer, parser, semantic checker, on-demand C11 STD header emission, `str`/`wstr`, errors/`guard`/`defer`, pattern `switch`, and C11 interop.
