# Built-ins & Standard Library

NeoC keeps its compiler core lean by splitting functionality into three layers:
1. **Built-in language primitives & methods** (always available, zero `include`).
2. **On-demand C11 STD symbols** (auto-emits only the `#include <...>` headers you reference, plus `-lm` for `<math.h>`).
3. **Pure-NeoC bundled modules (`stdlib/neo/`)** via `include <neo::...>`.

---

## 1. Built-in Functions & Expressions

| Built-in | Purpose |
| --- | --- |
| `println(fmt, ...)` | Compile-time formatted stdout with trailing newline (supports `"${expr}"`). |
| `eprintln(fmt, ...)` | Compile-time formatted stderr with trailing newline. |
| `wprintln(L"...", ...)` | Compile-time formatted wide stdout (`wprintf`). |
| `fmt_buf(buf, "...")` | Formats into caller-owned `u8[]`/`u8[N]` buffer, returning `str` (truncates safely). |
| `wfmt_buf(wbuf, L"...")` | Wide equivalent returning `wstr`. |
| `to_cstr(buf, s)` | Copies `str` into `buf` with NUL terminator; returns `const char *!`. |
| `malloc<T>(n)` | Uninitialized typed allocation; returns `T *!` (`OutOfMemory` on failure). |
| `calloc<T>(n)` / `calloc<T>(n, init)` | Zero-initialized or fill-initialized typed allocation; returns `T *!`. |
| `free(ptr)` | Frees heap memory allocated by `malloc`/`calloc`. |
| `embed("path")` | Embeds file bytes at compile time as `const u8[]`. |
| `todo()` | Traps at runtime with `"not yet implemented"` and source location. |
| `bitcast<T>(expr)` | Type-punned copy via `memcpy` (safe for rvalues and lvalues). |
| `expr as T` | Explicit cast (C `(T)expr` also works). |
| `x in lo...hi` / `x in lo..<hi` | Inclusive / half-open range membership check (`bool`). |
| `typeof(expr)` | Resolves expression type at compile time. |
| `nameof(expr)` | String literal of identifier/expression name. |
| `typeinfo(T)` | Lean `nc_type_info` descriptor (`name`, `size`, `align`, `kind`). |
| `static_assert(cond, msg)` | Lowers to C11 `_Static_assert`. |
| `assert(cond)` | Standard runtime assertion (on-demand `<assert.h>`). |

### Arithmetic Operators
- **Wrapping (UB-free signed):** `+%`, `-%`, `*%`
- **Saturating (clamped to `[MIN, MAX]`):** `+|`, `-|`, `*|`

---

## 2. Built-in Type Methods

| Type | Fields / Methods |
| --- | --- |
| `str` | Unified UTF-8 string (`cap == 0` borrowed/literal, `cap > 0` owned + auto-freed): `.len`, `.ptr`, `s[i]`, `==`, `!=`, `.cstr() -> const char *`, `.push_str(str)`, `.push_char(u8)`, `.clear()`, `.free()`, `.to_wstr(wchar[]) -> wstr!` |
| `wstr` | `.len`, `.ptr`, `==`, `!=`, `.starts_with(wstr) -> bool`, `.to_utf8(u8[]) -> str!` |
| `wchar` | `.is_alpha() -> bool`, `.to_upper() -> wchar` |
| `T[N]` / `T[]` | `.len`, `.ptr`, `.sort()`, `.sort_by(fn<T, T>bool)`, `.binary_search(T) -> const T *` |
| `Error` | `.name -> const char *` |
| `nc_type_info` | `.name -> str`, `.size -> usize`, `.align -> usize`, `.kind -> i32` |
| `map<K, V>` | `.len -> usize`, `m[k]`, `m[k] = v`, `.get(K) -> V *`, `.has(K) -> bool`, `.remove(K) -> bool`, `.free()` |

---

## 3. On-Demand C11 STD Headers

Generated C11 files `#include <...>` **only** the headers required by symbols or types actually used in your program:

| Header | Triggered by (examples) |
| --- | --- |
| `<stdio.h>` | `printf`, `fprintf`, `snprintf`, `fopen`, `fread`, `fwrite`, `FILE`, `println`, `fmt_buf`, runtime traps |
| `<stdlib.h>` | `malloc`, `calloc`, `realloc`, `free`, `exit`, `abort`, `qsort`, `bsearch`, `atoi`, `strtol`, `sort` |
| `<stdint.h>` | `i8`..`i64`, `u8`..`u64`, `int8_t`..`uintptr_t`, `str` |
| `<stdbool.h>` | `bool`, `true`, `false`, `str`/`wstr` comparisons, `map<K, V>` |
| `<stddef.h>` | `size_t`, `ptrdiff_t`, `max_align_t`, `NULL`, `offsetof`, slices, `str`/`wstr`, `ReturnType!` |
| `<string.h>` | `memcpy`, `memmove`, `memset`, `memcmp`, `strlen`, `strcmp`, `strchr`, `strrchr`, `str`/`wstr` equality |
| `<math.h>` *(auto `-lm`)* | `sqrt`, `sin`, `cos`, `tan`, `pow`, `floor`, `ceil`, `fabs`, `log`, `exp` |
| `<wchar.h>` | `wchar`, `wstr`, `wchar_t`, `wcslen`, `wcscmp`, `wprintf`, `swprintf`, `to_utf8`/`to_wstr` |
| `<wctype.h>` | `iswalpha`, `iswdigit`, `towupper`, `towlower`, `wchar.is_alpha()`, `wchar.to_upper()` |
| `<errno.h>` | `errno`, `ERANGE`, `EINVAL` |
| `<time.h>` | `time`, `time_t`, `clock`, `clock_t` |
| `<assert.h>` | `assert` |
| `<limits.h>` | `CHAR_BIT`, `INT_MAX`, `INT_MIN` |
| `<stdatomic.h>` | `_Atomic`, `atomic_fetch_add`, `atomic_load`, `atomic_store` |
| `<signal.h>` | `sig_atomic_t`, `signal`, `raise` |
| `<setjmp.h>` | `jmp_buf`, `setjmp`, `longjmp` |
| `<complex.h>` | `double complex`, `I`, `creal`, `cimag` |
| `<pthread.h>` | `pthread_t`, `pthread_mutex_t`, `pthread_create`, `pthread_join`, `pthread_mutex_*` |
| `<ctype.h>` | `isalnum`, `isalpha`, `isdigit`, `isxdigit`, `isspace`, `isprint`, `tolower`, `toupper` |
| `<stdarg.h>` | `va_list`, `va_start`, `va_end`, `va_copy`, standalone `"${...}"` (`str`) |

---

## 4. Bundled Pure-NeoC Libraries (`stdlib/neo/`)

All bundled modules are written in pure NeoC, tested with `neoc test stdlib/neo/`, and map `neo::name` to `stdlib/neo/name.nc`. Core constructors are also auto-loaded lazily if referenced without an explicit `include`.

### `include <neo::arena>`
Bump-pointer arena allocator (`neo::mem` is reserved for future low-level memory utilities):
- `struct Arena { u8 *base; usize cap; usize used }`
- `Arena! arena_new(usize cap)`
- `u8*! Arena.alloc(usize bytes)` (8-byte aligned)
- `void Arena.deinit()`

### `include <neo::list>`
Contiguous generic dynamic list (optional arena backing):
- `struct List<T> { T *data; usize len; usize cap; Arena *arena }`
- `List<T> list_new<T>(Arena *arena = nil)` (defaults to heap `malloc`/`free`; pass `&arena` for arena backing)
- `void! List<T>.push_back(T value)` / `void! List<T>.push_front(T value)`
- `T List<T>.pop_back()` / `T List<T>.pop_front()`
- `T List<T>.get(usize idx)`
- `T[] List<T>.slice()`
- `List<T>! List<T>.map(fn<T>T f)` / `List<T>! List<T>.filter(fn<T>bool pred)`
- `T List<T>.reduce(T init, fn<T, T>T f)` / `bool List<T>.any(fn<T>bool pred)` / `bool List<T>.all(fn<T>bool pred)` / `void List<T>.for_each(fn<T> f)`
- `void List<T>.free()`

### `include <neo::iter>`
Functional `map`/`filter`/`reduce` operations for arrays, slices, and `map<K, V>`:
- Slices/arrays (`T[N]`, `T[]`, `const T[]`): `iter_map<T, U>`, `iter_map_into<T, U>` (zero-alloc), `iter_filter<T>`, `iter_filter_into<T>` (zero-alloc), `iter_reduce<T, U>`, `iter_any<T>`, `iter_all<T>`, `iter_count<T>`, `iter_find<T>`, `iter_for_each<T>`
- Maps (`map<K, V> *m`): `map_values<K, V, V2>`, `map_filter<K, V>`, `map_reduce<K, V, U>`, `map_keys<K, V>`, `map_vals<K, V>`

### `include <neo::time>`
Plain value-returning timestamps and monotonic timing helpers (no wrapper struct):
- `i64 time_now_unix()` — Unix epoch seconds
- `f64 time_mono_sec()` — monotonic seconds
- `f64 time_mono_ms()` — monotonic milliseconds
- `i64 time_mono_us()` — monotonic microseconds
- `f64 time_since_sec(f64 start)` — elapsed seconds since `start`
- `f64 time_since_ms(f64 start)` — elapsed milliseconds since `start`

### `include <neo::fs>`
File I/O and filesystem utilities:
- `enum FsError : Error { NotFound, OpenFailed, ReadFailed, WriteFailed, Failed }`
- `enum FileMode : u8 { read, write, append }`
- `struct File { FILE *fp }`
- `File! file_open(const str path, FileMode mode)`
- `void! File.write_all(const str data)` / `str! File.read_all()` / `str! File.read_line()`
- `void File.flush()` / `void File.close()`
- `bool fs_exists(const str path)` / `bool fs_is_dir(const str path)` / `usize! fs_file_size(const str path)`
- `str! fs_read_file(const str path)` / `void! fs_write_file(const str path, const str data)` / `void! fs_append_file(const str path, const str data)`
- `void! fs_remove(const str path)` / `void! fs_rename(const str old_p, const str new_p)` / `void! fs_mkdir(const str path)`

### `include <neo::io>`
Stream & buffered I/O utilities (distinct from `neo::fs`):
- `enum IoError : Error { Eof, WriteFailed, InvalidStream }`
- `usize io_write_stdout(const str s)` / `usize io_write_stderr(const str s)` / `void io_flush_stdout()` / `void io_flush_stderr()`
- `str! io_read_line(FILE *fp)` / `str! io_read_all(FILE *fp)`
- `struct BufWriter { FILE *fp; u8 *buf; usize len; usize cap }`
- `BufWriter! buf_writer_new(FILE *fp, usize cap = 4096)`
- `void! BufWriter.write(const str s)` / `void! BufWriter.write_byte(u8 b)` / `void! BufWriter.flush()` / `void BufWriter.free()`

### `include <neo::mem>`
Typed generic memory utilities:
- `mem_copy<T>(dst, src, count)`, `mem_move<T>(dst, src, count)`, `mem_zero<T>(dst, count)`, `mem_fill<T>(dst, count, val)`, `mem_eq<T>(a, b, count)`, `mem_swap<T>(a, b)`

### `include <neo::env>`
Cross-platform environment variable access:
- `enum EnvError : Error { NotFound, InvalidArg, Failed }`
- `str! env_get(const str key)` / `str env_get_or(const str key, const str fallback)` / `bool env_has(const str key)`
- `void! env_set(const str key, const str val)` / `void! env_unset(const str key)`

### `include <neo::path>`
Zero-alloc POSIX/Win32 path slicing and normalization:
- `bool path_is_abs(const str p)`
- `str path_basename(const str p)` / `str path_dirname(const str p)` / `str path_ext(const str p)` / `str path_stem(const str p)`
- `str path_join(const str a, const str b)` / `str path_normalize(const str p)`

### `include <neo::os>`
Process, directory, sleep, and platform helpers:
- `enum OsError : Error { Failed, BufferTooSmall }`
- `str! os_cwd()` / `void! os_chdir(const str dir)` / `str os_temp_dir()`
- `i32 os_pid()` / `void os_sleep_ms(u64 ms)` / `i32! os_exec(const str cmd)` / `const str os_platform()`

### `include <neo::sort>`
Generic slice sorting & search algorithms with ready-made primitive comparators:
- Comparators: `cmp_i32_asc`/`desc`, `cmp_i64_asc`/`desc`, `cmp_f64_asc`/`desc`, `cmp_str_asc`/`desc`
- Sorts: `sort_insertion<T>`, `sort_quick<T>`, `sort_merge<T>` (stable `O(n log n)`), `sort_heap<T>`
- Helpers: `sort_is_sorted<T>`, `sort_reverse<T>`, `sort_lower_bound<T>`, `sort_upper_bound<T>`, `sort_unique<T>`

### `include <neo::datetime>`
Civil calendar dates, Unix epoch conversion, and ISO-8601 formatting/parsing:
- `enum DateTimeError : Error { InvalidFormat, OutOfRange }`
- `struct DateTime { i32 year; i32 month; i32 day; i32 hour; i32 minute; i32 second; i32 utc_offset_sec }`
- `bool datetime_is_leap_year(i32 year)` / `i32 datetime_days_in_month(i32 year, i32 month)`
- `DateTime datetime_from_unix(i64 ts)` / `i64 DateTime.to_unix()`
- `DateTime datetime_now_utc()` / `DateTime datetime_now_local()`
- `i32 DateTime.weekday()` / `DateTime DateTime.add_seconds(i64 secs)` / `DateTime DateTime.add_days(i64 days)` / `i64 DateTime.diff_seconds(DateTime other)`
- `str DateTime.format_iso8601()` / `DateTime! datetime_parse_iso8601(const str s)`

### `include <neo::net>`
Portable POSIX / Win32 TCP and UDP networking:
- `enum NetError : Error { SocketFailed, ResolveFailed, ConnectFailed, BindFailed, ListenFailed, AcceptFailed, IoFailed, Closed }`
- `struct TcpStream { i32 fd }` — `tcp_connect(host, port)`, `write_all(data)`, `read(buf)`, `read_all()`, `set_timeout_ms(ms)`, `close()`
- `struct TcpListener { i32 fd; u16 port }` — `tcp_listen(host, port)`, `accept()`, `close()`
- `struct UdpSocket { i32 fd; u16 port }` — `udp_bind(host, port)`, `send_to(host, port, data)`, `recv(buf)`, `close()`

### `include <neo::http>`
Pure-NeoC HTTP/1.1 parser, builder, client, and server helpers built on `neo::net`:
- `enum HttpError : Error { InvalidUrl, InvalidResponse, InvalidRequest, NetFailed }`
- `HttpUrl! http_parse_url(const str raw)`
- `struct HttpResponse { i32 status; str reason; map<str, str> headers; str body }` + `HttpResponse.free()`
- `struct HttpRequest { str method; str path; str version; map<str, str> headers; str body }` + `HttpRequest.free()`
- `http_parse_response(raw)` (supports chunked decoding), `http_parse_request(raw)`, `http_build_request(...)`, `http_build_response(...)`
- `http_request(...)`, `http_get(url)`, `http_post(url, body, content_type)`, `http_read_request(conn)`, `http_write_response(conn, ...)`

### `include <neo::math>`
Scalar, integer, and complex math helpers:
- Constants: `MATH_PI`, `MATH_TAU`, `MATH_E`, `MATH_SQRT2`, `MATH_DEG2RAD`, `MATH_RAD2DEG`
- Float: `math_min_f64`, `math_max_f64`, `math_abs_f64`, `math_sign_f64`, `math_clamp_f64`, `math_lerp_f64`, `math_remap_f64`, `math_smoothstep`, `math_approx_eq`
- Int: `math_min_i64`, `math_max_i64`, `math_clamp_i64`, `math_abs_i64`, `math_gcd`, `math_lcm`, `math_is_pow2`, `math_next_pow2`
- Complex: `complex_add`, `complex_sub`, `complex_mul`, `complex_div`, `complex_conj`, `complex_abs`

### `include <neo::random>`
`xoshiro256**` PRNG seeded via `splitmix64` (OS entropy via `/dev/urandom` on POSIX):
- `rng_from_seed(u64 seed)` / `rng_new()`
- `Rng.next_u64()` / `Rng.next_u32()` / `Rng.next_bool()` / `Rng.next_f64()` / `Rng.range_i64(lo, hi)` / `Rng.fill_bytes(buf)`
- `rng_shuffle<T>(Rng *rng, T[] slice)`

### `include <neo::uuid>`
UUID v4 & RFC 9562 time-ordered UUID v7:
- `uuid_nil()`, `uuid_v4(rng)`, `uuid_v7(rng, unix_ms)`, `uuid_parse(s)`
- `Uuid.is_nil()`, `Uuid.eq(other)`, `Uuid.version()`, `Uuid.to_str()`

### `include <neo::hash>`
Non-crypto hashes, CRC32, and FIPS 180-4 / RFC 4231 digests (no hand-rolled ciphers):
- `hash_fnv1a_64`, `hash_fnv1a_32`, `hash_djb2`, `hash_crc32`, `hash_ct_eq`
- `hash_sha256`, `hash_sha256_hex`, `hash_hmac_sha256`, `hash_hmac_sha256_hex`

### `include <neo::encoding>`
- `hex_encode` / `hex_decode`, `base64_encode` / `base64_decode`, `base64url_encode` / `base64url_decode`, `url_encode` / `url_decode`

### `include <neo::collections>`
- `Stack<T>` (`stack_new`, `push`, `pop`, `peek`, `is_empty`, `clear`, `free`)
- `Queue<T>` ring buffer (`queue_new`, `push`, `pop`, `peek`, `is_empty`, `clear`, `free`)
- `Set<T>` backed by `map<T, u8>` (`set_new`, `add`, `has`, `remove`, `len`, `is_empty`, `free`)

### `include <neo::process>`
Shell-free subprocess spawning, execution, and stdout capture (POSIX `fork`/`execvp`/`pipe`):
- `enum ProcError : Error { EmptyArgs, SpawnFailed, PipeFailed, WaitFailed, KillFailed }`
- `proc_spawn(argv) -> Child!`, `Child.wait() -> i32!`, `Child.kill() -> void!`
- `proc_run(argv) -> i32!`, `proc_capture(argv) -> ProcOutput!` (`exit_code`, `stdout`, `free()`)

### `include <neo::console>`
TTY detection, ANSI styling, screen clear, and interactive prompt:
- `console_is_tty(fp)`, `console_clear()`, `console_prompt(msg, in_fp = stdin)`
- `ANSI_*` constants, `console_style`, `console_red`/`green`/`yellow`/`blue`/`cyan`/`bold`

### `include <neo::cli>`
Declarative CLI argument parser for `i32 main(const str[] args)`:
- `cli_parse(args, value_opts) -> CliArgs!` (`--flag`, `--k=v`, `--k v`, `-k v`, `--`, positionals)
- `has_flag`, `has_opt`, `get_opt(name, fallback)`, `pos_count`, `pos_at`, `free`

### `include <neo::csv>`
RFC 4180 CSV parser and formatter:
- `enum CsvError : Error { UnterminatedQuote, OutOfMemory }`
- `CsvRow` (`csv_row_new`, `push`, `get`, `free`), `CsvTable` (`csv_table_new`, `push`, `get`, `free`)
- `csv_parse_row(line, delim = ',') -> CsvRow!`, `csv_parse(text, delim = ',') -> CsvTable!`, `csv_format_row(fields, delim = ',') -> str`

### `include <neo::json>`
RFC 8259 recursive-descent JSON parser and serializer:
- `enum JsonError : Error { UnexpectedEof, UnexpectedChar, InvalidEscape, InvalidNumber, MaxDepth, OutOfMemory }`
- `enum JsonKind : u8 { Null, Bool, Number, String, Array, Object }`
- Constructors: `json_null`, `json_bool`, `json_num`, `json_str`, `json_arr`, `json_obj`
- Methods: `push`, `set`, `get`, `at`, `as_str`, `as_num`, `as_bool`, `stringify`, `free`, `json_free`
- `json_parse(input) -> JsonValue*!` (escapes + `\uXXXX` surrogate pairs -> UTF-8)

### `include <neo::regex>`
Linear-time Thompson NFA regex engine (no backtracking blowup):
- `enum RegexError : Error { InvalidPattern, UnmatchedParen, UnmatchedBracket, InvalidEscape, InvalidQuantifier, OutOfMemory }`
- `regex_compile(pattern) -> Regex!`, `Regex.free()`, `Regex.is_match(text)`, `Regex.find(text, start = 0)`, `Regex.replace_all(text, repl)`
- Convenience: `regex_match(pattern, text) -> bool!`, `regex_find(pattern, text) -> RegexMatch!`
- Supports literals, `.`, `^`, `$`, `*`, `+`, `?`, `[abc]`, `[a-z]`, `[^...]`, `\d`/`\w`/`\s`/`\D`/`\W`/`\S`, escapes, `|`, `(...)`

### `include <neo::thread>`
OS thread creation and joining:
- `struct Thread { pthread_t handle; bool active }`
- `Thread! thread_spawn<T>(fn<T *> entry, T *arg)`
- `void Thread.join()`

### `include <neo::sync>`
Mutual exclusion primitives:
- `struct Mutex<T> { pthread_mutex_t mu; T value }`
- `struct MutexGuard<T> { pthread_mutex_t *mu; T *value }`
- `Mutex<T> mutex_new<T>(T val)`
- `MutexGuard<T> Mutex<T>.lock()`
- `void MutexGuard<T>.unlock()`

### `include <neo::vec>`
2D and 3D vector types and operations:
- `struct Vec2 { f64 x; f64 y }`
- `Vec2 vec2_add(Vec2 a, Vec2 b)`, `vec2_sub`, `vec2_scale(Vec2 a, f64 s)`, `f64 vec2_dot(Vec2 a, Vec2 b)`
- `struct Vec3 { f64 x; f64 y; f64 z }`
- `Vec3 vec3_add(Vec3 a, Vec3 b)`, `f64 vec3_dot(Vec3 a, Vec3 b)`

### `include <neo::simd>`
Portable 4-lane float vector helpers:
- `struct f32x4 { f32 x; f32 y; f32 z; f32 w }`
- `f32x4 f32x4_new(f32 x, f32 y, f32 z, f32 w)`
- `f32x4 f32x4_add(f32x4 a, f32x4 b)`
- `f32x4 f32x4_mul(f32x4 a, f32x4 b)`
- `f32 f32x4_hsum(f32x4 v)`
