# Built-ins & Standard Library

NeoC keeps its compiler core lean by splitting functionality into three layers:
1. **Built-in language primitives & methods** (always available, zero `include`).
2. **On-demand C11 STD symbols** (auto-emits only the `#include <...>` headers you reference, plus `-lm` for `<math.h>`).
3. **Pure-NeoC bundled modules (`stdlib/neo/`)** via `include <neo::...>` — see the [Standard Library Reference](stdlib/README.md).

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
| `va_arg(ap, Type)` | Standard C variadic argument extraction (on-demand `<stdarg.h>`). |

### Arithmetic Operators
- **Wrapping (UB-free signed):** `+%`, `-%`, `*%`
- **Saturating (clamped to `[MIN, MAX]`):** `+|`, `-|`, `*|`

---

## 2. Built-in Type Methods

| Type | Fields / Methods |
| --- | --- |
| `str` | Unified UTF-8 string (`cap == 0` borrowed/literal, `cap > 0` owned + auto-freed): `.len`, `.ptr`, `s[i]`, `s[lo..<hi]`, `s += x`, `==`, `!=`, `.cstr() -> const char *`, `.push_str(str)`, `.push_char(u8)`, `.clear()`, `.free()`, `.to_wstr(wchar[]) -> wstr!` |
| `wstr` | `.len`, `.ptr`, `s[i]`, `s[lo..<hi]`, `==`, `!=`, `.starts_with(wstr) -> bool`, `.to_utf8(u8[]) -> str!` |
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
| `<stdlib.h>` | `malloc`, `calloc`, `realloc`, `free`, `exit`, `abort`, `qsort`, `bsearch`, `atoi`, `strtol`, `getenv`, `system`, `sort` |
| `<stdint.h>` | `i8`..`i64`, `u8`..`u64`, `int8_t`..`uintptr_t`, `str` |
| `<stdbool.h>` | `bool`, `true`, `false`, `str`/`wstr` comparisons, `map<K, V>` |
| `<stddef.h>` | `size_t`, `ptrdiff_t`, `max_align_t`, `NULL`, `offsetof`, slices, `str`/`wstr`, `ReturnType!` |
| `<string.h>` | `memcpy`, `memmove`, `memset`, `memcmp`, `strlen`, `strcmp`, `strchr`, `strrchr`, `str`/`wstr` equality |
| `<math.h>` *(auto `-lm`)* | `sqrt`, `sin`, `cos`, `tan`, `pow`, `floor`, `ceil`, `fabs`, `log`, `exp` |
| `<wchar.h>` | `wchar`, `wstr`, `wchar_t`, `wcslen`, `wcscmp`, `wprintf`, `swprintf`, `to_utf8`/`to_wstr` |
| `<wctype.h>` | `iswalpha`, `iswdigit`, `towupper`, `towlower`, `wchar.is_alpha()`, `wchar.to_upper()` |
| `<errno.h>` | `errno`, `ERANGE`, `EINVAL` |
| `<time.h>` | `time`, `time_t`, `clock`, `clock_t`, `gmtime`, `localtime` |
| `<assert.h>` | `assert` |
| `<limits.h>` | `CHAR_BIT`, `INT_MAX`, `INT_MIN` |
| `<stdatomic.h>` | `_Atomic`, `atomic_fetch_add`, `atomic_load`, `atomic_store` |
| `<signal.h>` | `sig_atomic_t`, `signal`, `raise` |
| `<setjmp.h>` | `jmp_buf`, `setjmp`, `longjmp` |
| `<complex.h>` | `double complex`, `I`, `creal`, `cimag` |
| `<pthread.h>` | `pthread_t`, `pthread_mutex_t`, `pthread_create`, `pthread_join`, `pthread_mutex_*` |
| `<ctype.h>` | `isalnum`, `isalpha`, `isdigit`, `isxdigit`, `isspace`, `isprint`, `tolower`, `toupper` |
| `<stdarg.h>` | `va_list`, `va_start`, `va_end`, `va_copy`, `va_arg`, standalone `"${...}"` (`str`) |

---

## 4. Bundled Pure-NeoC Libraries (`stdlib/neo/`)

All 30 bundled modules are written in pure NeoC with inline `///` docstrings, tested with `neoc test stdlib/neo/`, and imported with `include <neo::name>`. See the full [Standard Library Reference](stdlib/README.md) or jump straight to a module:

- **Memory & Collections:** [`arena`](stdlib/arena.md) · [`mem`](stdlib/mem.md) · [`list`](stdlib/list.md) · [`collections`](stdlib/collections.md) · [`sort`](stdlib/sort.md) · [`iter`](stdlib/iter.md)
- **I/O, Filesystem & System:** [`fs`](stdlib/fs.md) · [`io`](stdlib/io.md) · [`path`](stdlib/path.md) · [`env`](stdlib/env.md) · [`os`](stdlib/os.md) · [`process`](stdlib/process.md) · [`console`](stdlib/console.md) · [`cli`](stdlib/cli.md)
- **Time & Date:** [`time`](stdlib/time.md) · [`datetime`](stdlib/datetime.md)
- **Networking:** [`net`](stdlib/net.md) · [`http`](stdlib/http.md)
- **Data Formats, Text & Encoding:** [`csv`](stdlib/csv.md) · [`json`](stdlib/json.md) · [`regex`](stdlib/regex.md) · [`encoding`](stdlib/encoding.md) · [`hash`](stdlib/hash.md) · [`uuid`](stdlib/uuid.md)
- **Math, Random & SIMD:** [`math`](stdlib/math.md) · [`random`](stdlib/random.md) · [`vec`](stdlib/vec.md) · [`simd`](stdlib/simd.md)
- **Concurrency:** [`thread`](stdlib/thread.md) · [`sync`](stdlib/sync.md)
