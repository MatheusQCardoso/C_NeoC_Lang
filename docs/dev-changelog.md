# Compiler Development Changelog

Internal compiler architecture, optimization, self-hosting, and tooling history for **NeoC** (`.nc`, CLI: `neoc`).
For user-facing release notes, see [`CHANGELOG.md`](CHANGELOG.md).

All commits follow `x.y.z - message/description` (`0.y.z` while pre-1.0.0).

## 1.4.6
- Updated documentation across `README.md` and `docs/` and fixed stale links in `docs/SPEC.md`.

## 1.4.5
- Moved `CHANGELOG.md` and `SPEC.md` into `docs/` (keeping `README.md` at repo root), updated internal markdown cross-links and `docs/getting-started.md`, and deleted `examples/`.

## 1.4.4
- Removed `neoc_ideation.nc`, `super_c_ideation.c`, `super_c_playground.c`, and stale `tests/tmp/`; cleaned references in `Makefile`, `tests/run_tests.sh`, `README.md`, and `SPEC.md`.

## 1.4.3
- Added `src/tools/lsp_complete_ctx.nc` (`nc_lsp_infer_dot_target`) for contextual bare-`.` completion across call args (including named args and explicit `<T>` args), struct literals, assignments/equality, `return`/`=>`, `fail`, and enclosing `switch` blocks.
- Updated `ls_blank_line_copy` in `src/tools/lsp_state.nc` to ignore `{`/`}` inside string/char literals when sanitizing incomplete lines (preventing unclosed `"${...` recovery failures).
- Wired `nc_lsp_infer_dot_target` in `src/tools/lsp_complete.nc`, added contextual `.ADD`/`.MLT` assertions in `src/tools/lsp.nc` and `tests/run_tests.sh`, and bumped `NC_CLI_VERSION` to `1.4.3`.

## 1.4.2
- Added `nc_s_type_uses_tparam` in `src/sema/sema_gen.nc` and skipped non-generic params and deferred `EX_ENUM_LIT`/`EX_COMPOUND`/tagged-ctor args during `nc_s_infer_type_args` (eliminating duplicate diagnostics on uninferred enum args).
- Updated `nc_s_check_call` in `src/sema/sema_call.nc` to skip pre-checking when explicit `<T>` type args are given, pass concrete param types as `expected` (including named args), and defer `.Variant`/compound/`T`-dependent args to post-instantiation checking.
- Added positive and negative regression tests (`p142_gen_enum.nc`, `p142_bad_enum.nc`) in `tests/run_tests.sh`.

## 1.4.1
- Split `src/tools/lsp_complete.nc` (590 lines) by extracting `CompList`, snippet helpers, `str` methods, and built-in tables into `src/tools/lsp_complete_emit.nc`.
- Emitted `filterText` + `textEdit` replacement range covering the full include path token for `include <...>`/`"..."` completions; asserted both `include <neo::` and `include <neo:` ranges in `src/tools/lsp.nc` and `tests/run_tests.sh`.

## 1.4.0
- Added `nc_lsp_analyze_for_completion` (single-line brace-preserving fallback overlay for mid-typing `p.`/`ptr->` recovery) in `src/tools/lsp_state.nc`, exported `nc_lsp_find_line`/`nc_lsp_type_name`/`nc_lsp_find_type_decl`/`nc_lsp_find_local`/`nc_lsp_find_enclosing`/`nc_lsp_collect_locals` in `src/tools/lsp_resolve.nc`, and added `src/tools/lsp_complete.nc`.
- Wired `completionProvider` (`triggerCharacters: [".", ">", "<", ":"]`) and `textDocument/completion` in `src/tools/lsp.nc`, bumped `NC_CLI_VERSION` to `1.4.0`, and extended both unit and Phase 4.3 E2E tests in `tests/run_tests.sh`.

## 1.3.0
- Added diagnostic capture/silent mode (`DiagItem`, `capture`, `silent`) in `src/diag.nc`, in-memory `VirtualFile` overlays and `nc_loader_resolve_path` in `src/loader/{c_ingest,loader}.nc`, and exported `nc_doc_fmt_type`, `nc_doc_fmt_decl_sig`, and `nc_doc_emit_block` from `src/tools/doc_gen.nc`.
- Added Tier 1 LSP implementation split across `src/tools/{lsp_json,lsp_state,lsp_resolve,lsp_intel,lsp}.nc` (wired via `CMD_LSP` in `src/cli.nc`, `src/main.nc`, and `src/driver/driver.nc`).
- Added unit test `nc lsp protocol tier1` and Phase 4.3 POSIX-framed stdio E2E test in `tests/run_tests.sh`.

## 1.2.0
- Added `CMD_FMT` (`src/cli.nc`, `src/main.nc`), `src/tools/fmt_cfg.nc`, and `src/tools/fmt.nc` (wired in `src/driver/driver.nc`).
- Added unit test `nc fmt canonical idempotent and config` and end-to-end `neoc fmt` tests in `tests/run_tests.sh`.

## 1.1.0
- Added `nc_plat_find_nc_files` (`src/platform.nc`), `CMD_DOC` (`src/cli.nc`, `src/main.nc`), `src/tools/doc_parse.nc`, and `src/tools/doc_gen.nc` (wired in `src/driver/driver.nc`).
- Added unit test `nc doc tags and markdown` and end-to-end `neoc doc stdlib/neo/ -o tests/tmp/doc_out` check in `tests/run_tests.sh`.

## 1.0.0
- Tagged **NeoC 1.0.0** release after completing Milestones 1–3, full self-hosting fixpoint (`seed == stage2 == stage3`), `stdlib/neo/` `30/30` (0 warnings, docstrings + `docs/stdlib/`), ASan/UBSan hardening (`make test-san`), and `.github/workflows/ci.yml`.
- Updated `src/cli.nc`, `tests/run_tests.sh`, `README.md`, `CHANGELOG.md`, and `bootstrap/neoc_seed.c`.

## 0.54.0
- Fixed uninitialized `malloc<T>` -> `calloc<T>` in `stdlib/neo/{cli,list,collections,sort}.nc` caught by ASan (`nc_str_assign` reading garbage `cap` on newly grown slots); added `Stack<str>`, `Queue<str>`, and `sort_merge<str>` test coverage.
- Split `src/parser/parse_decl.nc` (`parse_decl_items.nc`) and `src/sema/sema_expr.nc` (`sema_expr_ext.nc`) for headroom under the 600-line limit.
- Added `make test-san` target in `Makefile` and `.github/workflows/ci.yml` (`ubuntu-latest` GCC/Clang + `macos-latest` Clang).

## 0.53.0
- Added 31 Markdown files under `docs/stdlib/` (`README.md` + 30 per-library API docs).
- Separated user-facing release notes (`CHANGELOG.md`) from internal compiler development history (`docs/dev-changelog.md`).
- Updated `README.md`, `docs/getting-started.md`, `docs/language-guide.md`, and `docs/builtins-and-stdlib.md`.

## 0.52.0
- Added `///` docstrings for every public function and method across all 30 `stdlib/neo/*.nc` modules (all files `<= 600` lines and `<= 80` chars/line).

## 0.51.0
- Added contextual member/method names (`map`, `any`) after `.` / `->` via `nc_p_expect_member_name` (`src/parser/parse_common.nc`, `src/parser/parse_decl.nc`, `src/parser/parse_expr.nc`).
- Added functional methods to `List<T>` in `stdlib/neo/list.nc` (`map`, `filter`, `reduce`, `any`, `all`, `for_each`, preserving `self.arena`).
- Added `stdlib/neo/iter.nc` (`include <neo::iter>`, `30/30` `stdlib/neo/` tests passing, 0 warnings):
  - Arrays/slices: `iter_map`, `iter_map_into`, `iter_filter`, `iter_filter_into`, `iter_reduce`, `iter_any`, `iter_all`, `iter_count`, `iter_find`, `iter_for_each`.
  - Maps (`map<K, V> *`): `map_values`, `map_filter`, `map_reduce`, `map_keys`, `map_vals`.

## 0.50.0
- Eliminated all 16 `const`-discard warnings across `stdlib/neo/` (`29/29` tests, 0 warnings):
  - Made generated `nc_map_*_has(const m, k)` a genuinely read-only `const` probe (`src/emit/emit_map_rt.nc`).
  - Exposed `nc_s_expr_touches_self` (`src/sema/sema_expr.nc`) and tracked mutating `self` map/str/slice and non-const sibling method calls in `src/sema/sema_call.nc`.
- Full slice coercion (`T[N]` -> `T[]`/`const T[]`, `T[]` -> `const T[]`) across direct, generic, and method calls (`src/ast/ast.nc`, `src/sema/sema_call.nc`, `src/sema/sema_clone.nc`, `src/emit/emit_builtin.nc`, `src/emit/emit_expr.nc`, `src/emit/emit_call.nc`).
- Expanded generic inference (`TY_ARRAY -> TY_SLICE`, `TY_MAP`, `TY_FN` including `SYM_FUNC` ident args, and `const T[]` stripping) plus `TY_MAP`/`map<K,V>*` registration in `src/sema/sema_gen.nc`.
- Cloned non-ident `str` lvalue branches when returning `EX_TERNARY` owned `str` values (`src/emit/emit_stmt.nc`), preventing caller auto-free from freeing struct fields.

## 0.49.0
- Added 3 data-format and pattern-matching `stdlib/neo/` modules (`29/29` tests passing):
  - `neo::csv` — RFC 4180 CSV parser & formatter (`csv_parse_row`, `csv_parse`, `csv_format_row`, quoted/escaped `""` and multiline fields).
  - `neo::json` — RFC 8259 recursive-descent JSON parser & serializer (`json_parse`, `stringify`, escapes + `\uXXXX` surrogate pairs to UTF-8, nested accessors).
  - `neo::regex` — linear-time Thompson NFA regex engine (`.`, `^`, `$`, `*`, `+`, `?`, classes, `\d`/`\w`/`\s`, `|`, `(...)`, `is_match`, `find`, `replace_all`).
- Removed duplicate legacy `neo::math` section in `docs/builtins-and-stdlib.md`.

## 0.48.0
- Added 3 developer-tooling `stdlib/neo/` modules (`26/26` tests passing):
  - `neo::process` — shell-free `proc_spawn`, `proc_run`, `proc_capture`, `Child.wait`, `Child.kill`, `ProcOutput.free`.
  - `neo::console` — `console_is_tty`, ANSI color/style helpers, `console_clear`, and `console_prompt`.
  - `neo::cli` — declarative `cli_parse` (`--flag`, `--k=v`, `--k v`, `-k v`, `--`, positionals) and `CliArgs` accessors.

## 0.47.0
- Expanded `stdlib/neo/math.nc` (`MATH_E`/`SQRT2`/`DEG2RAD`/`RAD2DEG`, float/int helpers, `gcd`/`lcm`/`pow2`, full `Complex` arithmetic).
- Added 5 high-ROI `stdlib/neo/` modules (`23/23` tests passing):
  - `neo::random` (`xoshiro256**` PRNG, OS seeding, `range_i64`, `fill_bytes`, `rng_shuffle<T>`).
  - `neo::uuid` (UUID v4, RFC 9562 time-ordered UUID v7, parse/format).
  - `neo::hash` (FNV-1a, DJB2, IEEE CRC32, SHA-256, HMAC-SHA256, constant-time `hash_ct_eq`).
  - `neo::encoding` (hex, Base64, unpadded Base64URL, URL percent-encoding).
  - `neo::collections` (`Stack<T>`, circular ring-buffer `Queue<T>`, generic `Set<T>` on `map<T, u8>`).
- Fixed generic struct instantiation in `src/sema/sema_gen.nc` (`nc_s_instantiate_struct`) to register `TY_MAP`/`TY_SLICE`/`TY_RESULT` on substituted fields and methods (enabling `Set<T>`).

## 0.46.0
- Added `neoc obj <file.nc> [-o <out.o>] [cc flags...]` command (`src/cli.nc`, `src/driver/driver.nc`, `src/main.nc`): internally lowers `<file.nc>` to C11 and invokes `cc -std=c11 -fwrapv -c <tmp.c> -o <out.o>` (defaulting to `<basename>.o`, forwarding GCC/Clang flags, and omitting link-only `-lm`).
- Added CLI unit test and end-to-end `neoc obj` test (compiling a library `.nc` with `-O2 -Wall -Wextra -Werror`, checking default `<basename>.o` output, and linking the resulting `.o` into a C executable).
- Updated `README.md` and `docs/getting-started.md`.

## 0.45.0
- Added `stdlib/neo/datetime.nc` (`neo::datetime`): exact civil/Unix conversion (Howard Hinnant), leap-year/month helpers, `datetime_now_utc`/`local`, weekday, date arithmetic, and ISO-8601 format/parse with timezone offsets.
- Added `stdlib/neo/net.nc` (`neo::net`): portable POSIX/Win32 `TcpStream`, `TcpListener`, and `UdpSocket` (with ephemeral port readout and loopback test).
- Added `stdlib/neo/http.nc` (`neo::http`): HTTP/1.1 URL/request/response parsers (including chunked transfer decoding), builders, `http_get`/`http_post`/`http_request` client, and `http_read_request`/`http_write_response` server helpers (`18/18` `stdlib/neo/` tests passing).
- Split `nc_em_map_typedefs` out of `src/emit/emit_map_rt.nc` and emitted built-in-KV map structs before `nc_em_decl_bodies` in `src/emit/emit_unit.nc` and `src/emit/emit_each.nc`, allowing structs like `HttpResponse`/`HttpRequest` to embed `map<str, str>` by value.

## 0.44.0
- Expanded `stdlib/neo/` with 6 new pure-NeoC modules and a richer `neo::fs` (`15/15` tests passing):
  - `neo::mem` — typed generic `mem_copy`, `mem_move`, `mem_zero`, `mem_fill`, `mem_eq`, `mem_swap`.
  - `neo::env` — cross-platform `env_get`, `env_get_or`, `env_has`, `env_set`, `env_unset`.
  - `neo::path` — `path_is_abs`, `path_basename`, `path_dirname`, `path_ext`, `path_stem`, `path_join`, `path_normalize`.
  - `neo::os` — `os_cwd`, `os_chdir`, `os_temp_dir`, `os_pid`, `os_sleep_ms`, `os_exec`, `os_platform`.
  - `neo::io` — stream helpers (`io_write_stdout`/`stderr`, `io_flush_*`, `io_read_line`, `io_read_all`) and buffered `BufWriter`.
  - `neo::sort` — generic `sort_insertion`, `sort_quick`, `sort_merge` (stable `O(n log n)`), `sort_heap`, `sort_is_sorted`, `sort_reverse`, `sort_lower_bound`, `sort_upper_bound`, `sort_unique`, plus primitive comparators.
  - `neo::fs` — added `FsError`, `File.read_all`, `File.read_line`, `fs_exists`, `fs_is_dir`, `fs_file_size`, `fs_read_file`, `fs_write_file`, `fs_append_file`, `fs_remove`, `fs_rename`, `fs_mkdir`.
- Compiler fixes enabling the new modules:
  - Registered `nc_std_req_slice` / `nc_std_req_result` for substituted generic function params and return types in `src/sema/sema_gen.nc`.
  - Added `gmtime`, `localtime`, `rename`, `system` to `src/std_map/std_map.nc` (141 sorted symbols) and `socklen_t`, `SOCKET`, `WSADATA`, `DWORD` to `src/parser/parse_common.nc` (33 built-in C types).

## 0.43.0
- Promoted the self-hosted NeoC compiler (`src_nc/` -> `src/`) to be the **primary compiler**, archived the original C11 implementation as `src_c/`, and added checked-in `bootstrap/neoc_seed.c` so `make` builds self-hosted `build/neoc` directly with any C11 compiler.
- Updated `Makefile` with `make`, `make test`, `make bootstrap` (byte-identical `stage2.c == stage3.c` + full suite on `stage2`), `make update-seed`, `make install` (`PREFIX ?= /usr/local`), `make build-c`, and `make test-c`.
- Added `nc_plat_exe_dir` (`src/platform.nc`) and global `include <neo::...>` resolution (`$NEOC_HOME/stdlib/`, `<exe_dir>/../share/neoc/stdlib/`, `<exe_dir>/../stdlib/`, `./stdlib/`) in `src/loader/loader.nc`, so `neoc` resolves `neo::` packages from any working directory.
- Added native `va_arg(ap, Type)` parsing, sema (`NC_STD_STDARG`), and C11 emission (`EX_VA_ARG` in `src/ast/ast.nc`, `src/parser/parse_expr.nc`, `src/sema/sema_expr.nc`, `src/emit/emit_expr.nc`).
- Added forward-progress guards in `nc_parse_call_args` (`src/parser/parse_expr.nc`) and `nc_p_parse_block` (`src/parser/parse_stmt.nc`) to eliminate unbounded error-recovery loops on malformed calls/statements.
- Updated `scripts/check_lines.sh`, `tests/run_tests.sh`, and `README.md` for the `src/` / `src_c/` layout; added tests for `va_arg`, global `neo::` resolution from `/tmp`, and malformed call recovery.

## 0.42.0
- C11 adjacent string literal concatenation (`"a" "b"`, `r"a" r"b"`, `L"a" L"b"` including multi-line inside `(...)`) via `p_concat_str_lits` / `nc_p_concat_str_lits` (`src/parser/parse_expr_ext.c`, `src/parser/parse_expr.c`, `src_nc/parser/parse_expr_ext.nc`, `src_nc/parser/parse_expr.nc`). Zero-allocation fast path for single literals.
- C-array string literal initialization (`char buf[N] = "..."`, `const char arr[] = "..."`, `wchar_t w[N] = L"..."`, and `nameof` into `char[]`) in `src/emit/emit_expr.c` and `src_nc/emit/emit_expr.nc`.
- User C variadic (`...`) string literal/ternary lowering to `const char *` (`src/emit/emit_call.c`, `src_nc/emit/emit_call.nc`) plus semantic safety error when passing a non-literal `str` directly to `printf`/`fprintf`/`sprintf`/`snprintf` or user C variadic functions (`src/sema/sema_call.c`, `src_nc/sema/sema_call.nc`).
- Parameterized `tests/run_tests.sh` with `NEOC` and `SKIP_C_UNIT` and updated `make bootstrap` to run the **entire** test suite (all Milestone 1/2/3, `--each`, header audit, CLI, and negative diagnostic tests) against self-hosted `build/neoc_stage2`.

## 0.41.0
- Self-hosting Stage D (complete 3-stage bootstrap): ported `src_nc/driver/driver.nc` and `src_nc/main.nc`, achieving a **byte-identical fixpoint** (`build/neoc_stage2.c == build/neoc_stage3.c`) and full self-hosted pass across `neoc_ideation.nc`, `stdlib/neo/` (9/9), `src_nc/` (10/10), `tests/m3/extensive_suite.nc` (10/10), and `tests/m2/lang_complete.nc`.
- Added `make bootstrap` target in `Makefile` to run the 3-stage fixpoint check and stage2 verification matrix reproducibly.
- Added DFS topological emission for `struct`/`union`/`tagged union` bodies in `em_decl_bodies` / `nc_em_decl_bodies` (moved to `src/emit/emit_type.c` and `src_nc/emit/emit_type.nc` to stay under the 600-line limit), fixing by-value field ordering under arbitrary single-root and multi-file include orders.
- Fixed four self-hosting divergences caught during bootstrapping:
  - Added `include "../lexer/lex_core"` in `src_nc/loader/loader.nc`.
  - Removed `.TOK_QUESTION` from `nc_is_cont` in `src_nc/lexer/lex_core.nc` and synced operator tokens with `src/lexer/lex_core.c` (fixing postfix `?` newline termination).
  - Extracted `const char *` locals before variadic `nc_sb_printf` calls in `src_nc/emit/emit_string.nc` and `src_nc/emit/emit_map.nc` (avoiding `nc_str` ternaries in variadic args).
  - Added `nc_trim_multiline` dedent handling for triple-quoted strings in `src_nc/lexer/lex_lit.nc`.

## 0.40.0
- Self-hosting Stage C: ported the complete C11 emitter subsystem to `src_nc/emit/` (17 files: `emit_types.nc`, `emit_type.nc`, `emit_builtin.nc`, `emit_sort.nc`, `emit_string.nc`, `emit_rt.nc`, `emit_map_rt.nc`, `emit_map.nc`, `emit_call.nc`, `emit_expr.nc`, `emit_ctrl.nc`, `emit_loop.nc`, `emit_stmt.nc`, `emit_test.nc`, `emit_each.nc`, `emit_unit.nc`, `emit_verify_test.nc`).
- Added `nc emit end to end` test compiling a NeoC program (struct, method, generic, `defer`, `map<str, i32>`, owned-`str` interpolation, `ReturnType!` + `catch`) to C11, asserting minimal `#include <stdio.h>` output (no `<math.h>`/`<wchar.h>`), compiling with `cc -std=c11 -fwrapv`, and executing with exit code `0`.
- Fixed missing `case TY_MAP:` in `em_zero_init` / `nc_em_zero_init` (`src/emit/emit_type.c`, `src_nc/emit/emit_type.nc`), which previously emitted `= 0` instead of `= {0}` for bare `map<K, V>` declarations.

## 0.39.0
- Self-hosting Stage B: ported the complete semantic analysis subsystem to `src_nc/sema/` (`sema_types.nc`, `sema_prim.nc`, `sema_clone.nc`, `sema_gen.nc`, `sema_member.nc`, `sema_call.nc`, `sema_stmt.nc`, `sema_expr.nc`, `sema.nc`, `sema_test.nc`).
- Added `nc sema core and generics` test covering multi-file analysis, STD minimality, implicit `self` const inference, unity static mangling, lazy generic instantiation, default struct fields, primitive methods, and 6 negative diagnostics.

## 0.38.0
- Self-hosting Stage A — brought existing `src_nc/` foundation and front-end modules to full parity with `src/`:
  - `src_nc/cli.nc`: full CLI parsing (`--cc`, `$CC`, `extra_args` forwarding, `build`/`gen`/`test` error checks) and full help text.
  - `src_nc/platform.nc`: added `nc_plat_is_dir`, `nc_plat_now_sec`, `nc_plat_run_cmd`, `nc_plat_find_nc_tests`, and `nc_plat_file_list_free` (with `#define _POSIX_C_SOURCE 200809L` hoisted cleanly by `0.37.0`).
  - `src_nc/diag.nc`: added TTY ANSI color support (`use_color`) plus formatted `nc_diag_errorf` / `nc_diag_error_hintf`.
  - `src_nc/ast/ast.nc` & `src_nc/parser/parse_type.nc`: ported `c_tag` preservation for external C `struct`/`union`/`enum` types.
  - `src_nc/std_map/std_map.nc`: synced all 137 ASCII-sorted STD symbols, added `rt_str_own`/`rt_str_cat`/`rt_str_fmt`/`rt_sat_mask`, cached `c_name` on `SliceReq`/`ResultReq`/`MapReq` (`nc_std_req_*_cname`), and replaced fixed-256 `KeyBuf` with SBO `StrBuf`.
  - `src_nc/loader/loader.nc`: ported `AUTO_NEO` lazy auto-loading for `stdlib/neo/` modules.
- Fixed three compiler bugs uncovered during Stage A:
  - Fixed decimal float exponent/suffix lexing (e.g., `1e-9`, `3.14f`) by checking `is_hex ? isxdigit : isdigit` in `src/lexer/lex_lit.c` and `src_nc/lexer/lex_lit.nc`.
  - Registered `getenv` in `C_STR_APIS` (`src/emit/emit_call.c`) and `STD_SYMS` (`src/std_map/std_map.c`, `src_nc/std_map/std_map.nc`).
  - Added `WIN32_FIND_DATAA` and `HANDLE` to `BUILTIN_C_TYPES` (`src/parser/parse_common.c`, `src_nc/parser/parse_common.nc`) so Win32 directory traversal parses cleanly on POSIX too.

## 0.37.0
- Added pointer-free 128 B inline SBO buffer + `sb_detach` to `StrBuf` (`src/str.h`, `src/str.c`, `src/platform.c`, `src_nc/str.nc`, `src_nc/platform.nc`), eliminating most heap allocations across emitter/sema/parser/loader temporaries while staying safe under shallow struct copies.
- Replaced per-local `str`/`map` AST drop node synthesis with lightweight `DeferItem` drop entries and switched hot `ST_EXPR` / direct `ST_RETURN` emissions to `sb_append_n` (`src/emit/emit.h`, `src/emit/emit_stmt.c`).
- Switched `nc_str_reserve` to in-place `realloc` when `s->cap > 0` (`src/emit/emit_string.c`).
- Self-host prep: moved `em_prepare_usage` from `src/emit/emit_unit.c` to `src/emit/emit_rt.c`, hoisted top-level feature-test `#define`s (`_POSIX_C_SOURCE`, `_GNU_SOURCE`, `_DEFAULT_SOURCE`) above auto-generated STD `#include`s in `src/emit/emit_unit.c`, and added `pid_t`/`LARGE_INTEGER` to `BUILTIN_C_TYPES` (`src/parser/parse_common.c`, `src_nc/parser/parse_common.nc`).

## 0.36.0
- Ported Phase 1-2 compiler speed and memory optimizations to the self-hosted compiler modules under `src_nc/`:
  - `src_nc/arena.nc`: 1-byte-aligned `nc_arena_strdup` via `nc_arena_alloc_align`.
  - `src_nc/str.nc`: single-pass optimistic `nc_sb_printf` with 256 B stack fast path.
  - `src_nc/diag.nc`: lazy `line_offsets` indexing (`nc_ensure_line_offsets`).
  - `src_nc/platform.nc`: POSIX `stat()` single-allocation fast path in `nc_plat_read_file`.
  - `src_nc/lexer/`: 32 B packed `Token`, heap-owned `TokenList` (`nc_lex_free_tokens`), pre-sized token buffer, tight ASCII whitespace/comment/ident loops, length-bucketed `nc_lex_lookup_kw`, and stack-first 256 B `LitBuf`.
  - `src_nc/parser/`: O(1) open-addressing pointer-hash `TypeNameSet`, lazy call `arg_names`, and post-parse `nc_lex_free_tokens` verification in `parser_test.nc`.
  - `src_nc/loader/`: post-parse `TokenList` freeing, cached `norm_paths`, C-header ingestion dedup, and O(1) pointer-hash `kt_buckets` for `known_types`.
  - `src_nc/std_map/std_map.nc`: ASCII-sorted binary search over `syms[107]` and stack-backed `KeyBuf` for `nc_write_type_key`, `nc_std_req_slice`, `nc_std_req_result`, and `nc_std_req_map`.
  - `src_nc/ast/ast.nc`: reordered struct fields for tighter 64-bit packing and shrunk `text_len` to `u32`.
- Fixed two C11 compiler bugs uncovered while porting `src_nc/`:
  - Preserved external C `struct`/`union`/`enum` tags via a 2-bit `c_tag` field on `AstType` (0 extra bytes; `src/ast/ast.h`, `src/parser/parse_type.c`, `src/emit/emit_type.c`).
  - Synced `e->sema->cur_file_id` per file/monomorphized function during C emission so `static` functions with `const char *` parameters resolve correctly (`src/emit/emit_unit.c`, `src/emit/emit_each.c`, `src/emit/emit_test.c`).

## 0.35.0
- Packed `Symbol.kind` as `uint8_t` with `bool is_static` and `bool is_const` in `src/sema/sema.h`, shrinking `sizeof(Symbol)` from 64 B to 56 B on 64-bit targets (verified with `_Static_assert` in `tests/unit/test_sema.c`).
- Split `s_prim_owner_kind`, `s_prim_type_name`, and `s_is_builtin_prim_member` out of `src/sema/sema.c` into `src/sema/sema_prim.c` (added to `tests/run_tests.sh`).

## 0.34.0
- Added 1-byte-aligned string packing in `src/arena.c` (`arena_alloc_align`), eliminating up to 15 bytes of alignment waste per `arena_strdup`.
- Packed `Token` (`40 B -> 32 B`), allocated `TokenList` on the heap instead of the permanent arena, and added `lex_free_tokens()` called immediately after parsing in `src/loader/loader.c` and unit tests (`src/lexer/lexer.h`, `src/lexer/lex_core.c`).
- Compacted `AstType`, `AstExpr`, `AstStmt` (`src/ast/ast.h`) via ISO C11 anonymous unions + bitfield flags (and dropped 3 unused `AstExpr` fields), and compacted `Symbol` (`src/sema/sema.h`) + `SymHash` (`uint32_t` indices).
- Switched `subst_type`, `clone_expr`, and `clone_stmt` (`src/sema/sema_gen.c`) to strict kind-dispatched cloning so only active union arms are copied (also fixing `switch`/`case` cloning inside generic bodies).

## 0.33.0
- Emitted direct `return expr;` in `src/emit/emit_stmt.c` whenever no active `defer`s or statement temporaries exist (`has_active_defers`), preserving temp + defer ordering otherwise.
- Added `em_nc_str_lit` (`src/emit/emit_builtin.c`, reused in `emit_expr.c`, `emit_string.c`, and `emit_unit.c`) emitting exact numeric lengths for raw and escape-free string literals instead of duplicating them inside `sizeof("...") - 1`.
- Emitted short `#line <n>` directives when staying within the same `file_id` (`src/emit/emit_unit.c`).
- Added Phase 3.13 generated-C and runtime verification tests in `tests/run_tests.sh`.

## 0.32.0
- Switched scalar integer/enum/pointer/error `map<K, V>` hashing to Fibonacci mix (`11400714819323198485ULL`) in `src/emit/emit_map.c`.
- Combined `states`, `keys`, and `vals` in `nc_map_*_grow()` into a single aligned contiguous `malloc` (and single `free(m->states)` in `grow`/`free`), and removed the unused `put` forward declaration.
- Used 4-slot inline SBO for fat keys/values (`str`/`wstr`/struct, keeping 8-slot SBO for scalars), cutting `sizeof(map<str, str>)` from 440 B to under 300 B.
- Added empty-map fast exits (`if (m->len == 0u)`) to `get()` and `remove()`.
- Updated Phase 3.11 hash assertion and added Phase 3.12 map tests in `tests/run_tests.sh`.

## 0.31.0
- Added portable `NC_COLD_NORETURN` annotations on `nc_trap`/`nc_trap_err` and emitted `NC_UNLIKELY` whenever bounds, traps, maps, or owned strings are used (`src/emit/emit_rt.c`).
- Optimized `map<K, V>` runtime (`src/emit/emit_map.c`, `src/emit/emit_expr.c`): SplitMix64 hashing for scalar integer/enum/pointer/error keys, `malloc` (instead of `calloc`) for `nk`/`nv` arrays during `grow()` with `NC_UNLIKELY` OOM guards, and move-aware `put_mv` transferring owned `str` rvalue keys/values without clone+free.
- Added `nc_str_concat` `memcpy` fast path (`rt_str_cat`) for pure-`str` standalone interpolation (`src/std_map/std_map.h`, `src/sema/sema.h`, `src/sema/sema_stmt.c`, `src/emit/emit_string.c`), skipping `vsnprintf` and `<stdarg.h>` when unused.
- Added Phase 3.11 generated-C and runtime verification tests in `tests/run_tests.sh`.

## 0.30.0
- Split `emit_heap_sift`, `sort_cmp_name`, `em_sort_call`, and `em_bsearch_call` out of `src/emit/emit_builtin.c` into `src/emit/emit_sort.c`.
- Consolidated `em_is_str_lvalue` in `src/emit/emit_string.c` and reused it in `em_is_str_rvalue`, `str` assignment cloning, and `ST_RETURN` cloning (`src/emit/emit_stmt.c`).
- Added stack-buffered `type_key_buf` and cached `c_name` on `SliceReq`/`ResultReq`/`MapReq` (`src/std_map/std_map.h`, `src/std_map/std_map.c`, `src/emit/emit_type.c`, `src/emit/emit_map.c`), eliminating heap `StrBuf` allocations on cache hits.
- Replaced heap `StrBuf` in `em_tmp` with a stack buffer, switched `em_indent` to a single `sb_append_n` from a static space buffer, and pre-reserved `16384` bytes on `e.out` (`src/emit/emit_unit.c`).
- Sorted `C_STR_APIS` with binary search in `src/emit/emit_call.c` and skipped C-API checks whenever a NeoC user function `fdecl` is resolved.

## 0.29.0
- Replaced linked per-block `Scope` allocations in `Sema` with a flat reusable local `Symbol` stack (`locals[]`, `scope_marks[]`, `local_base`) preserving scope isolation across generic body instantiations (`src/sema/sema.h`, `src/sema/sema.c`, `src/sema/sema_gen.c`).
- Added cached canonical primitive `AstType` singletons (`s_prim_type`, `s_prim_const_type`), pre-interned hot identifiers (`id_self`, `id_nil`, `id_EmptyError`, `id_println`, etc.), and length-bucketed `s_prim_owner_kind` dispatch across `src/sema/`.
- Eliminated redundant `s_lookup` in `s_check_member`, switched `EX_COMPOUND` default-field insertion to a single `O(F)` allocation, indexed monomorphized generic functions (`mono_fn_slots`) and generic struct cache hits (`s_lookup_type`), and added a dedicated `recipe_methods` list (`src/sema/sema_gen.c`).
- Allocated `arg_names` lazily on the first named argument in `parse_call_args` (`src/parser/parse_expr.c`).
- Added local-scope-stack and default-field unit coverage in `tests/unit/test_sema.c`.

## 0.28.0
- Added stack-first `LitBuf` (256-byte inline buffer with heap spill) to `src/lexer/lex_lit.c`, eliminating per-literal `malloc`/`free` traffic across numbers, strings, multiline literals, and chars.
- Pre-sized `TokenList` to `max(64, len / 4)`, tightened whitespace/comment/ident scanning loops, and added first-char filtering in `kw_scan` (`src/lexer/lex_core.c`).
- Added cached `norm_paths`, C header ingestion caching (`ingested_hdrs` avoiding duplicate `cc -E -P` forks), pointer-hash deduplication for `known_types` (`kt_buckets`), and pre-interned `AUTO_NEO` module detection with bitmask gating (`src/loader/loader.h`, `src/loader/loader.c`, `src/loader/c_ingest.c`).
- Added >256-byte literal `LitBuf` spill test in `tests/unit/test_lexer.c`.

## 0.27.0
- Switched `sb_printf` (`src/str.c`) to single-pass optimistic formatting (in-place when buffer slack `>= 64`, 256-byte stack fast path otherwise, heap retry only on truncation).
- Added POSIX `fstat` single-allocation `fread` fast path to `plat_read_file` (`src/platform.c`).
- Made `diag_add_file` (`src/diag.c`) defer `line_offsets` construction until the first diagnostic snippet is actually printed (`ensure_line_offsets`).
- Emitted the `neoc test` platform preamble directly in `emit_unit_c` (`src/emit/emit_unit.c`), removing the full-buffer copy in `src/driver/driver.c`, and cached content-hashed `neoc test` binaries when no extra `cc` flags are passed.
- Added `sb_printf` and lazy `diag` unit assertions in `tests/unit/test_foundation.c`.

## 0.26.0
- Replaced linear scans in `Sema` global lookups (`s_lookup`, `s_lookup_type`, `s_lookup_method` in `src/sema/sema.h` and `src/sema/sema.c`) with arena-backed chained hash tables (`g_syms`, `g_types`, `g_methods`) preserving exact newest-first order and per-file `static` scoping.
- Replaced the 86-entry linear `KW_TABLE` scan in `lex_lookup_kw` (`src/lexer/lex_core.c`) with `O(1)` length-bucketed `switch (len)` dispatch and `memcmp`.
- Sorted all 136 entries in `STD_SYMS` (`src/std_map/std_map.c`) in strict `strcmp` ASCII order and replaced the linear scan in `std_mark_symbol` with binary search.
- Added open-addressing pointer-hash buckets (`buckets`, `bucket_cap`, `bucket_synced`) to `TypeNameSet` (`src/parser/parser.h`, `src/parser/parse_type.c`) with lazy rebuild on rollback.
- Updated `README.md` and added unit coverage in `tests/unit/test_lexer.c` and `tests/unit/test_sema.c`.

## 0.25.0
- Emitted native C `switch (...)` jump tables in `src/emit/emit_ctrl.c` for unguarded, range-free integer/char/enum and tagged-union `switch` statements and expressions (skipping `break`-containing statement switches to preserve loop-`break` semantics).
- Added a single-pass `char tmp[256]` stack fast path in `nc_str_fmt` (`src/emit/emit_string.c`) before falling back to a second `vsnprintf` call.
- Eliminated redundant double-temp hoisting for `TY_STR` arguments in `em_interp_arg` (`src/emit/emit_builtin.c`) by referencing `EX_IDENT` directly and reusing `em_str_temp` directly for owned rvalues.
- Added portable `NC_UNLIKELY` branch-prediction hints (`src/emit/emit_rt.c`) on runtime trap conditions in `nc_bounds_check` and `nc_slice_bounds`.
- Updated `README.md` and added Phase 3.10 generated-C assertions in `tests/run_tests.sh`.

## 0.24.0
- Added owned-`str` lifecycle management in `map<K, V>` (`src/emit/emit_map.c`, `src/emit/emit_expr.c`): deep-clones owned `str` keys/values on insert, frees old values on overwrite, frees entries on `remove()` and `free()`, and routes map literal, `get`/`has`/`remove`, and `m[k]` rvalue `str` args through `em_arg_maybe_slice` so temporaries free cleanly. Also fixed `*ptr` derefs on owned `str` to be treated as lvalues/borrows (preventing premature hoist/free in `gp != nil && *gp == ...` and cloning on copy/assign/return).
- Added tombstone-aware growth (`used` slot counter) in `map<K, V>` so heavy `put`/`remove` churn rehashes in place at the same capacity instead of growing unboundedly, and simplified `grow()` to rehash live slots directly without redundant cloning.
- Replaced `O(N^2)` insertion sort in `.sort_by()` (`src/emit/emit_builtin.c`) with zero-allocation iterative `O(N log N)` heapsort sharing a single `emit_heap_sift` helper.
- Updated `SPEC.md`, `README.md`, and added Phase 3.9 tests in `tests/run_tests.sh`.

## 0.23.0
- Added full-width wrapping (`+%`, `-%`, `*%`) and UB-free saturating (`+|`, `-|`, `*|`) arithmetic across all NeoC integer types (`i8`..`i64`, `isize`, `u8`..`u64`, `usize`), emitting helpers lazily per width actually used (`rt_sat_mask` in `src/emit/emit_rt.c`), and fixed `EX_INT` suffix typing (`s_int_lit_kind` in `src/sema/sema_stmt.c`) so typed integer literals carry their true width.
- Added front-end `const` mutation diagnostics (`s_check_const_mut` in `src/sema/sema_stmt.c`) catching `=`, `+=`, `++`, `--` on `const` variables, `*const_ptr`, `const_ptr->field`, `const` elements, and `str[i]` with caret errors + hints instead of leaking raw C errors.
- Added multi-field tagged union payloads (`Move(i32 x, i32 y)`, `Rgb(u8, u8, u8)`) and destructuring (`.Move(i32 dx, i32 _)`, guarded and unguarded arms, binding-count validation) across `src/` and `src_nc/`.
- Updated `SPEC.md`, `docs/language-guide.md`, `README.md`, and added Phase 3.8 tests in `tests/run_tests.sh`.

## 0.22.0
- Added `switch` support on `str` / `wstr` (both statements and expressions, OR patterns, guards, and owned rvalue scrutinee cleanup) and unified statement/expression pattern `switch` lowering in `src/emit/emit_ctrl.c` (eliminating ~60 lines of duplicated logic from `src/emit/emit_stmt.c`).
- Added zero-copy `str` / `wstr` slicing (`s[lo..<hi]`, `s[lo...hi]`) and real runtime slice bounds validation (`nc_slice_bounds` checking `lo <= hi` and upper bound, disabled under `-fno-bounds-check`).
- Added `str += expr` append sugar (rejecting `const str +=`), fixed `while (cond)` to re-evaluate and free per-iteration `str` temporaries, and auto-freed temporary `str` collections after `for (u8 b in expr)`.
- Updated `SPEC.md`, `docs/language-guide.md`, `README.md`, and added positive/negative tests in `tests/run_tests.sh`.

## 0.21.0
- Removed the separate `String` type and unified all UTF-8 strings onto a single `str` type (`nc_str` = `{ ptr, len, cap }` where `cap == 0` is borrowed/literal with zero allocation and `cap > 0` is heap-owned and auto-freed via implicit `defer`):
  - Standalone `"${expr}"` interpolation now directly returns `str` (so `const str Person.full_name() => "${self.first} ${self.last}"` works verbatim), while literals, `println`, and `fmt_buf` stay completely zero-allocation.
  - Added `.cstr()`, `.push_str()`, `.push_char()`, `.clear()`, and `.free()` directly on `str` (rejecting mutating methods on `const str`), temporary cleanup for rvalues (`println("${p.full_name()}")`, `p.full_name().len`, `p.full_name()[0]`, `p.full_name().is_empty()`), clone-if-owned on copy/reassignment, and move on `return`.
  - Emits zero `nc_str_free` / `nc_str_fmt` / `<stdarg.h>` when owned-str features are unused.
- Updated `SPEC.md`, `docs/language-guide.md`, `docs/builtins-and-stdlib.md`, `README.md`, `superc_vscode/syntaxes/neoc.tmLanguage.json`, `tests/m3/owned_string.nc`, and `tests/run_tests.sh`.

## 0.20.0
- Added owned, auto-freed SBO `String` type (`nc_string`, 32-byte inline small-buffer optimization with automatic heap spill) and enabled standalone `"${expr}"` interpolation returning `String` (`src/emit/emit_string.c`, `src/sema/`, `src/parser/`, `src/lexer/`, `src/std_map/`, mirrored in `src_nc/`):
  - Zero hidden heap allocation for short strings (`< 32` bytes), zero-cost implicit `defer` cleanup (`nc_string_drop` for `const String`, `nc_string_free` for mutable `String`), move on `return`, deep clone on copy/reassignment, self-push/self-assign safety, and statement-end cleanup for rvalue temporaries (`println("${p.full_name()}")`, `if (p.full_name() == "John Doe")`).
  - Added implicit coercion between `String` and `str` in calls/returns, `String` vs `str` equality, bounds-checked `s[i]` indexing, and `.len`, `.ptr`, `.as_str()`, `.cstr()`, `.push_str()`, `.push_char()`, `.clear()`, `.free()` members/methods.
  - Emits zero bytes of `nc_string` / `<stdarg.h>` when unused; assigns clear caret errors + hints when assigning standalone `"${...}"` to borrowed `str` or using standalone wide `L"${...}"`.
- Documented borrowed `str` vs owned `String` across `SPEC.md`, `docs/language-guide.md`, `docs/builtins-and-stdlib.md`, and `README.md`, and added `String` to `superc_vscode/syntaxes/neoc.tmLanguage.json`.
- Added `tests/m3/owned_string.nc` (compiled with `-Wall -Wextra -Werror`) and negative + header-audit checks in `tests/run_tests.sh`.

## 0.19.0
- Added read-only user-defined methods for the 17 NeoC primitive types (`i8`..`i64`, `isize`, `u8`..`u64`, `usize`, `f32`, `f64`, `bool`, `char`, `wchar`, `str`, `wstr`) in both the C11 compiler (`src/`) and self-hosted parser (`src_nc/`):
  - Lowers `RetType prim.method(Args)` to by-value `RetType prim__method(const <C type> self, Args)` with zero pointer indirection; supports variables, rvalues, chaining, `->` pointer deref (`*p`), default/named arguments (also enabled on struct methods via `src/sema/sema_call.c`), and `prim.method` function pointers.
  - Rejects `self` mutation / `&self`, overriding built-in `str`/`wstr`/`wchar` members, static `prim.method(...)` calls, and classic C primitive receivers (`int`, `short`, `long`, `unsigned`, `long double`, etc.).
  - Ordered `is_method_call` before hardcoded built-in emitters in `src/emit/emit_call.c` so user `char.is_alpha()`, `char.to_upper()`, and `str.starts_with()` work cleanly.
- Updated `SPEC.md §4.7`, `docs/language-guide.md`, and `README.md`.
- Added `tests/m3/prim_methods.nc` (compiled with `-Wall -Wextra -Werror`) and 5 negative diagnostic tests in `tests/run_tests.sh`.

## 0.18.0
- Replaced the `error Name { ... }` declaration syntax and removed `error` as a keyword in both the C11 compiler (`src/`) and self-hosted front-end (`src_nc/`), unifying error enums under `enum Name : Error { ... }` (freeing `error` as a normal C identifier for variables, parameters, and labels).
- Rejected explicit `= value` initializers on `enum Name : Error` variants at compile time with an actionable hint (`src/parser/parse_decl.c`, `src_nc/parser/parse_decl.nc`).
- Updated `SPEC.md`, `docs/language-guide.md`, `README.md`, `neoc_ideation.nc`, tests, and the companion `superc_vscode` grammar and snippets.
- Added positive tests for using `error` as a variable, parameter, and `goto` label, plus negative tests rejecting `= value` on error enums and the removed `error Name { ... }` syntax (`tests/run_tests.sh`).

## 0.17.1
- Updated `docs/language-guide.md` samples and notes:
  - Emphasized `_` over C's `(void)unused` idiom (including `_ = expr` trap semantics and `for`-loop discard examples).
  - Expanded the tagged-union `switch` sample to show both distinct variants (`.Move(i32 dx)` / `.Ping(i32 _)`) and guarded + unguarded fallback arms on the same variant, and added a guarded arm to the unified `switch` sample.
  - Noted that default and named arguments also work on generic functions (such as `list_new<i32>()`).
- Cleaned up stale `instant_now`, `Instant`, and `neo::mem` references in `SPEC.md` and refreshed the version and `neoc gen --each` line in `README.md`.

## 0.17.0
- Added compile-time duplicate pattern and duplicate `default` arm detection for pattern `switch` statements and expressions (`src/sema/sema.h`, `src/sema/sema_stmt.c`, `src/sema/sema_expr.c`, `SPEC.md §5.1`):
  - Rejects duplicate unguarded patterns including enum/tagged-union variants regardless of payload binding name or `_` (e.g., `.Move(i32 dx)` and `.Move(i32 _)`), qualified vs dot-shorthand variants, duplicate literals/ranges/OR entries, and arms following an earlier unguarded match of the same pattern.
  - Allows guarded arms (`if cond`) to precede subsequent guarded or unguarded fallback arms for the same pattern, and fixed tagged-union guarded arm lowering plus non-binding guards in `src/emit/emit_ctrl.c`.
- Replaced `(void)unused` casts with idiomatic `_` discards (and error-less `catch { ... }` in `stdlib/neo/fs.nc`) across `neoc_ideation.nc`, `docs/language-guide.md`, `src_nc/parser/parse_type.nc`, `src_nc/loader/c_ingest.nc`, and test files, and fixed the duplicate `.Move` example in `docs/language-guide.md`.
- Added positive guarded tagged-union fallback tests in `tests/m3/discard_catch.nc` and negative duplicate pattern/`default` diagnostic tests in `tests/run_tests.sh`.

## 0.16.1
- Made `Arena *arena = nil` the default parameter for `list_new<T>` in `stdlib/neo/list.nc` so `list_new<T>()` works with plain heap `malloc`/`free` without passing `nil` (and updated `docs/builtins-and-stdlib.md`).
- Added default/named argument and variadic support for generic function instantiations in `src/sema/sema_gen.c` (cloning `params[i].def_val`) and `src/sema/sema_call.c` (falling through to argument reordering after instantiation).

## 0.16.0
- Reorganized bundled pure-NeoC `stdlib/neo/` modules (`SPEC.md §8.4`, `src/loader/loader.c`, `neoc_ideation.nc`, `tests/m3/extensive_suite.nc`):
  - Renamed `stdlib/neo/mem.nc` → `stdlib/neo/arena.nc` (`neo::arena`; reserving `neo::mem` for future low-level memory utilities) and updated `stdlib/neo/list.nc`.
  - Split `Thread`/`thread_spawn` into `stdlib/neo/thread.nc` (`neo::thread`), leaving `Mutex<T>`/`MutexGuard<T>`/`mutex_new` in `stdlib/neo/sync.nc` (`neo::sync`).
  - Replaced `Instant`/`instant_now` in `stdlib/neo/time.nc` (`neo::time`) with plain value-returning helpers (`time_now_unix`, `time_mono_sec`, `time_mono_ms`, `time_mono_us`, `time_since_sec`, `time_since_ms`) and updated `neoc_ideation.nc` accordingly.
  - Moved `Vec2` out of `stdlib/neo/math.nc` into `stdlib/neo/vec.nc` (`neo::vec`, adding `vec2_sub`, `vec2_scale`, `Vec3`, `vec3_add`, `vec3_dot`) and expanded `neo::math` with `MATH_PI`, `MATH_TAU`, `math_clamp_f64`, and `math_lerp_f64`.
- Added user documentation under `docs/` (`getting-started.md`, `language-guide.md`, `builtins-and-stdlib.md`) and refreshed `README.md`.

## 0.15.1
- Removed the solid dark background from `assets/neoc_file_icon.png` with smooth anti-aliased RGBA transparency and edge color decontamination for both light and dark themes (synced to `superc_vscode`).

## 0.15.0
- Added `_` discard placeholder support and error-less `catch { ... }` handler blocks (`SPEC.md §3.1, §6.2`):
  - `_` is accepted for unused variables (`i32 _ = expr`), assignment discards (`_ = expr`, preserving `ReturnType!` auto-unwrap traps), function/method/generic parameters (`void cb(i32 _, i32 _)`), `for`-loop range/slice/map bindings, `catch (Error _)`, and tagged-union `.Variant(T _)` bindings without entering scope (reading `_` emits a caret error + hint; `_("text")` C macro calls remain untouched).
  - Enabled non-empty error-less `catch { stmt... }` blocks alongside `catch {}`, `catch (Error e) {}`, and `catch (Error _) { ... }` in both `src/parser/parse_expr.c` and `src_nc/parser/parse_expr.nc`.
  - Split loop lowering from `src/emit/emit_stmt.c` into `src/emit/emit_loop.c` to stay under the 600-line file limit.
  - Added `tests/m3/discard_catch.nc` (compiled with `-Wall -Wextra -Werror`) plus negative compile-time read and runtime trap checks in `tests/run_tests.sh`.

## 0.14.1
- Slimmed on-demand `str`/`wstr` runtime emission and the `main(const str[] args)` shim:
  - Added lazy `rt_str_eq`, `rt_wstr_eq`, and `rt_wstr_sw` flags in `StdUsage` (`src/std_map/std_map.h`, `src_nc/std_map/std_map.nc`) so `nc_str_eq`, `nc_wstr_eq`, `nc_wstr_starts_with`, `<stdbool.h>`, and `<string.h>` are emitted only when actually used (by `==`/`!=`, `.starts_with()`, or `map<str/wstr, V>` keys).
  - Replaced `strlen(argv[i])` in the `main(const str[] args)` shim (`src/emit/emit_unit.c`, `src/emit/emit_each.c`) with an inline loop (removing the `<string.h>` requirement and `_strlen` import) and marked `__nc_user_main` `static` in unity builds per `SPEC.md §7.7`.
  - Added a regression audit in `tests/run_tests.sh` verifying `main(const str[] args)` + `println` emits no `<stdbool.h>`, `<string.h>`, or `nc_str_eq`.

## 0.14.0
- Ported on-demand STD header registry and unified include loader to pure NeoC under `src_nc/` (Phase 3.2 Part 3):
  - Added `src_nc/std_map/std_map.nc` (header bitmask registry, `std_mark_symbol`/`std_mark_type`, slice/result/error/map deduplication).
  - Added `src_nc/loader/{c_ingest,loader,loader_test}.nc` and `nc_plat_run_capture` in `src_nc/platform.nc`.
  - Added missing multi-character operators (`+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<`, `>>`, `<<=`, `>>=`, `-%`, `*%`, `-|`, `*|`) to `src_nc/lexer/lex_core.nc` caught by loading real `src_nc/*.nc` files with the self-hosted front-end.
  - Verified `nc std_map and loader` passes via `neoc test src_nc/` (8/8 tests) and updated `tests/run_tests.sh`.

## 0.13.0
- Added extensive NeoC v1.0 specification compliance & stress suite (`tests/m3/extensive_suite.nc`) and expanded `tests/run_tests.sh` covering C11 superset, optional semicolons/CRLF/shebang, all 4 `main` forms, zero-header & `-lm` STD audits, `str`/`wstr`/UTF-8/UTF-16/UTF-32 round-trip, `error`/`guard`/`defer`/labeled loops, `fn<...>` returns, `bitcast<T>`, `sort_by`, lazy generics, 64-entry SBO-to-heap `map<K, V>` growth/tombstones/deep-clone/return-move, all 7 `stdlib/neo/` modules, `neoc gen --each`, bounds-check trap/`-fno-bounds-check`, and negative front-end diagnostics.
- Fixed six real compiler bugs uncovered by the extensive suite:
  - `src/emit/emit_stmt.c`: emitted `__nc_cnt_<label>: ;` after loop defers in `emit_block`, wired `ST_FOR_SLICE` to `emit_block(..., true, st->msg)` + `__nc_brk_<label>: ;`, fixed `em_stmt_into` buffer clobber when `dst == &e->pre` (nested `catch (Error e) { ... }` handlers), and wrapped unbraced `if`/`else` single statements in `{ ... }` so deferred statements stay guarded.
  - `src/emit/emit_unit.c`: wrapped declarator `name(params)` through `em_type` in `em_fn_sig` so functions returning `fn<...>Ret` emit valid C11 signatures.
  - `src/emit/emit_expr.c` & `src/sema/sema_expr.c`: bound `bitcast<T>(expr)` operands to a temporary (fixing rvalue literals like `bitcast<u32>(1.0f)`), typed `f`/`F`-suffixed float literals as `TY_F32` instead of `TY_F64`, and applied struct field defaults on empty `Struct{}` literals.
  - `src/emit/emit_ctrl.c`: silenced `-Wunused-value` on `catch {}` discards and `-Wparentheses-equality` on switch guard comparisons.
  - `src/cli.c` & `src/emit/emit_unit.c`: accepted `-fno-bounds-check` in `neoc gen` and emitted `#define NEOC_NO_BOUNDS_CHECK 1` when enabled.

## 0.12.0
- Ported AST and recursive-descent parser to pure NeoC under `src_nc/` (Phase 3.2 Part 2):
  - Added `src_nc/ast/ast.nc` covering all C11 and NeoC types, expressions, statements, declarations, and AST files.
  - Added `src_nc/parser/{parser,parse_common,parse_type,parse_decl,parse_stmt,parse_expr,parse_expr_ext,parser_test}.nc` porting the full C11/NeoC parser (`include`, `struct`/`union`/`tagged union`/`enum`/`error`, generics, `alignas`, `fn<...>`, `map<K, V>`, `ReturnType!`, `guard`, `defer`, pattern/C `switch`, Pratt expressions, `comptime switch`, `embed`, `todo`, interpolation).
  - Verified `nc parser core` passes via `neoc test src_nc/` (7/7 tests) and updated `tests/run_tests.sh`.

## 0.11.0
- Added self-hosting compiler readiness fixes in `src/` and `stdlib/neo/sync.nc`:
  - Added on-demand `STD_CTYPE` (`<ctype.h>`) and `STD_STDARG` (`<stdarg.h>`) plus `vsnprintf`, `vfprintf`, `fputc`, `fgetc`, `ferror`, `remove`, `popen`, `pclose`, `_popen`, `_pclose`, `strchr`, `strrchr`, and `memchr` in `src/std_map/std_map.{h,c}` and `src/emit/{emit_unit.c,emit_each.c}`.
  - Added `ST_PREPROC` in-body preprocessor pass-through, struct field `alignas(type|expr)` parsing/marking/emission with infinite-loop guard, `va_list`/`DIR` built-in C types, `EX_COMPOUND` and `ST_SWITCH_C` target-type propagation, `const void *` and C string API literal coercion (`memcmp`, `memcpy`, `memmove`, `memchr`, etc.).
  - Normalized include path deduplication in `src/loader/loader.c` and trimmed `AUTO_NEO[]` to constructor functions so user structs named `Arena`/`List`/`File`/`Thread` never collide with `stdlib/neo/`.
  - Made `Thread.join()` in `stdlib/neo/sync.nc` infer `const Thread *` (eliminating the sole remaining warning on `neoc_ideation.nc`).
  - Extended `scripts/check_lines.sh` to enforce `<= 600` lines and `<= 80` chars/line on `src_nc/**/*.nc`.
- Ported foundation and lexer modules to pure NeoC under `src_nc/` (`arena.nc`, `str.nc`, `platform.nc`, `diag.nc`, `cli.nc`, `lexer/{lexer,lex_lit,lex_core}.nc`) with 6 passing `neoc test src_nc/` unit tests wired into `tests/run_tests.sh`.

## 0.10.0
- Implemented Phase 3.1 pure-NeoC `stdlib/neo/` libraries and verbatim `neoc_ideation.nc` compilation:
  - Added `stdlib/neo/{mem,list,time,fs,sync,math,simd}.nc`, each with built-in `test "..."` blocks (`Arena`, `List<T>`, `Instant`, `File`/`FileMode`, `Thread`/`Mutex<T>`/`MutexGuard<T>`/`thread_spawn`, `Vec2`/`Complex`, `f32x4`).
  - Added on-demand `STD_PTHREAD` (`<pthread.h>` on POSIX) and `clock_t` support in `src/std_map/std_map.{h,c}`, `src/parser/parse_common.c`, and `src/emit/{emit_unit.c,emit_each.c}`.
  - Split emission ordering into `em_decl_fwd` → `em_runtime_core` → `em_decl_bodies` → `em_runtime_post` → `em_maps` → `em_prototypes` so `nc_res_Arena`/`nc_res_File`/`nc_res_Thread` always see complete struct definitions.
  - Added two-pass `register_globals` in `src/sema/sema.c` (resolving generic struct instantiations in prototypes), generic struct literal parsing `Type<T>{...}`, `EX_UNARY` `&`/`*` pointer typing + `&self->field` mutability inference, contextual `guard` variable names, `double complex`, bodyless function prototype `had_nl` handling, implicit `return (nc_res_void){ .err = NULL };` for `void!` functions, braced `return expr` emission, `EX_POSTFIX` `?` on `void!`, `DK_STATIC_ASSERT` STD checking (`CHAR_BIT`), and multiline `+` return continuation.
  - Added lazy `stdlib/neo/` auto-loading in `src/loader/loader.c` and verified `neoc neoc_ideation.nc`, `neoc test neoc_ideation.nc`, and `neoc test stdlib/neo/` all pass verbatim in `tests/run_tests.sh`.

## 0.9.0
- Implemented Phase 2.3 external C header ingestion, `neoc gen --each`, generic struct methods, and C11 language completeness:
  - `src/platform.{h,c}`: added `plat_run_capture` and `plat_mkdir`.
  - `src/loader/{loader.h,loader.c,c_ingest.c}`: pre-scans `include` statements before parsing, maps `neo::*` to `stdlib/neo/*.nc`, and ingests external C `.h` types via `cc -E -P` (with direct-read fallback) into `LoadedUnit::known_types`.
  - `src/emit/{emit.h,emit_each.c,emit_unit.c,emit_call.c,emit_expr.c,emit_builtin.c,emit_type.c,emit_rt.c,emit_ctrl.c,emit_stmt.c}`: implemented `neoc gen --each` (shared `neoc_shared.h` + per-`.nc` `.c` files with `extern` error descriptors), `a in lo...hi`/`lo..<hi`, `switch` guard binding arms with fallthrough, auto-unwrapping of `TY_RESULT` in value expressions, `to_cstr`, `.binary_search`, `_Thread_local`, `alignas(N)` on structs, declaration-order multidimensional arrays, `const fn<...>`, multiline/escape string lengths via `sizeof(...) - 1`, C string-literal API coercion, and interleaved `#if`/`#else`/`#endif`.
  - `src/parser/{parser.h,parse_common.c,parse_decl.c,parse_expr.c,parse_stmt.c}`: added `parse_file_with_types`, soft C variable names (`i8`..`u64`), `EX_IN_RANGE`, `thread_local`, and `Type x if cond =>` switch guard arms.
  - `src/sema/{sema_gen.c,sema_member.c,sema_call.c,sema_expr.c}`: generic struct method instantiation (`static inline` emission), `to_cstr`, `.binary_search`, `EX_IN_RANGE`, and `auto_unwrap`.
  - Added `tests/m2/{ext_c_lib.h,ext_c_lib.c,ext_c_user.nc,lang_complete.nc}` and `neoc gen --each` verification in `tests/run_tests.sh`.

## 0.8.0
- Implemented Phase 2.2 `tagged union`, default & named arguments, struct field defaults, typed slice variadics, and native SBO `map<K, V>`:
  - `src/ast/ast.h`, `src/std_map/std_map.{h,c}`, `src/parser/{parse_common.c,parse_decl.c,parse_type.c,parse_expr.c,parse_stmt.c}`: parsed `tagged union`, `.Variant(T bind)` switch patterns, `map<K, V>` types and `{ k: v }` literals, named call args (`.name = val`), and variadic slice parameters.
  - `src/sema/{sema.h,sema.c,sema_stmt.c,sema_expr.c,sema_member.c,sema_call.c}`: tagged union constructors/bindings, call-site default/named argument reordering, struct field default substitution, slice variadic packing, and strict-key `map<K, V>` checking with auto-free & clone/move analysis (split `sema_call.c` to stay under 600 lines).
  - `src/emit/{emit.h,emit_map.c,emit_type.c,emit_unit.c,emit_expr.c,emit_ctrl.c,emit_stmt.c}`: lazy SBO-safe open-addressing `map<K, V>` runtime (`put`, `get`, `at` trap, `has`, `remove`, `clone`, idempotent `free`), implicit `defer` cleanup with return-move skipping, stack compound-literal variadics, and tagged union lowering.
  - Added `tests/m2/m2_features.nc` plus negative tests for strict map key typing and missing-key runtime traps in `tests/run_tests.sh`.

## 0.7.0
- Implemented Phase 2.1 unconstrained lazy generics, `comptime switch (T)`, `typeof`, `nameof`, and lean `typeinfo(T)`:
  - `src/ast/ast.h`, `src/parser/{parser.h,parse_type.c,parse_decl.c,parse_expr.c,parse_expr_ext.c,parse_common.c}`: parsed generic structs/functions/methods (`<T>`), uniform call-site `<T>` type arguments, `comptime switch (T)`, `typeof(expr)`, `nameof(expr)`, and `typeinfo(T)` (split `parse_common.c` and `parse_expr_ext.c` to stay under 600 lines).
  - `src/sema/{sema.h,sema.c,sema_stmt.c,sema_expr.c,sema_gen.c,sema_member.c}`: lazy monomorphizer deduplicating `(recipe, type_args)` into `static inline` C instantiations, call-site type inference, compile-time branch pruning for `comptime switch`, `typeof` resolution, and `nc_type_info` descriptor support (split `sema_member.c` to stay under 600 lines).
  - `src/emit/{emit_rt.c,emit_type.c,emit_unit.c,emit_expr.c}`: lazy `nc_type_info` typedef, omission of uninstantiated generic recipes, and emission of concrete monomorphized structs/functions.
  - Added `tests/m2/generics_comptime.nc` and verified unused generic recipes emit zero bytes into generated C.

## 0.6.0
- Implemented Phase 1.6 `neoc test` streaming runner, directory discovery, `embed()`, `todo()`, and Milestone 1 golden suite:
  - `src/platform.h`, `src/platform.c`: added portable POSIX/Win32 recursive `plat_find_nc_tests` and `plat_file_list_free` (sorted lexicographically, matching `*_test.nc` or files containing `test "`).
  - `src/driver/driver.c`: `compile_to_c` now loads multiple entry files into a single `LoadedUnit` (deduplicating shared `include`s); `driver_test` discovers and runs directory test suites.
  - `src/emit/emit_test.c`: zero-test safety under strict `-std=c11` (dummy entry with `total = 0`).
  - Added `tests/m1/suite_test.nc` (`embed()` PNG magic check, `guard`/errors, LIFO `defer` after `return` eval, `switch` range expressions).
  - Extended `tests/run_tests.sh` to verify single-file/filtered/exact/directory `neoc test`, zero `__nc_test_` emission in `neoc gen`, failing test isolation, runtime traps (`todo()`, unhandled `ReturnType!`, unmatched expr `switch`), and negative compile-time diagnostics via `neoc build`.

## 0.5.0
- Implemented Phase 1.5 C11 emitter, lazy runtime lowering, and `neoc` run/build/gen driver:
  - `src/emit/{emit.h,emit_rt.c,emit_type.c,emit_expr.c,emit_builtin.c,emit_ctrl.c,emit_stmt.c,emit_unit.c,emit_test.c}`: strict ISO C11 emission with `#line` directives, lazy `static inline` runtime helpers (`nc_trap`, `nc_trap_err`, `nc_bounds_check`, `nc_str`, `nc_wstr`, UTF-8 conversions, saturating ops, `qsort`/insertion `sort_by`), binary (`0b...`) and width-suffixed literal lowering, `ReturnType!`/`?`/`catch`/`catch (Error err) switch (err)`/auto-trap, LIFO `defer` with `return expr` eval ordering, `guard`, `fmt_buf`/`wfmt_buf`/`println` interpolation, `embed()`, and `todo()`.
  - `src/driver/{driver.h,driver.c}` and `src/main.c`: wired `neoc <file.nc>`, `neoc build`, `neoc gen`, and single-file `neoc test` with temp caching and `-fwrapv`.
  - Fixed `sema` per-file `static` symbol isolation, unary operator precedence (`*log * 10`), error-enum static member lookup (`MathErr.Neg`), `em_stmt_into` aliasing, `pre` hoist ordering, `catch (Error err) switch (err)` parsing, and `waitpid` `EINTR` retry.
  - Added end-to-end Milestone 1 tests in `tests/m1/` (`hello_interp.nc`, `math_helper.nc`, `core_features.nc`) and generated-C STD header minimality audit in `tests/run_tests.sh`.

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
- Updated `src/` style limits to **600 lines max per file** and **80 characters max per line** across `README.md`, `SPEC.md`, and `scripts/check_lines.sh` (added per-line column enforcement with CRLF stripping).

## 0.0.0
- Initialized git repository on `main`.
- Finalized and froze NeoC v1.0 language specification & C11 lowering contract (`SPEC.md`).
- Finalized full language visualization (`neoc_ideation.nc`) and electric-purple brand assets (`assets/neoc_logo.png`, `assets/neoc_file_icon.png`).
- Added project overview (`README.md`), `.gitignore`, subdir-aware C11 `Makefile`, and 300-line enforcement script (`scripts/check_lines.sh`).
