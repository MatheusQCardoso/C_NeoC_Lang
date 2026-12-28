# Built-ins & Standard Library

I split NeoC's standard functionality into three layers so the compiler core stays small and generated C output only pulls in what you use:

1. Built-ins and built-in type methods (always available, no `include`).
2. On-demand C11 STD headers (emitted only when referenced, plus `-lm` for `<math.h>`).
3. Bundled pure-NeoC modules under `stdlib/neo/`, imported via `include <neo::...>` ([Standard Library Reference](stdlib/README.md)).

## Built-in Functions and Expressions

| Built-in | Purpose |
| --- | --- |
| `println(fmt, ...)` | Formatted stdout with trailing newline (`"${expr}"`). |
| `eprintln(fmt, ...)` | Formatted stderr with trailing newline. |
| `wprintln(L"...", ...)` | Wide stdout (`wprintf`). |
| `fmt_buf(buf, "...")` | Formats into caller-owned `u8[]`/`u8[N]`, returning `str`. |
| `wfmt_buf(wbuf, L"...")` | Wide equivalent returning `wstr`. |
| `to_cstr(buf, s)` | Copies `str` into `buf` with NUL terminator; returns `const char *!`. |
| `malloc<T>(n)` | Uninitialized allocation; returns `T *!`. |
| `calloc<T>(n)` / `calloc<T>(n, init)` | Zero- or value-initialized allocation; returns `T *!`. |
| `free(ptr)` | Frees `malloc`/`calloc` allocations. |
| `embed("path")` | Embeds file bytes at compile time as `const u8[]`. |
| `todo()` | Traps at runtime with source location. |
| `bitcast<T>(expr)` | Type-punned copy via `memcpy`. |
| `expr as T` | Explicit cast (C `(T)expr` also works). |
| `x in lo...hi` / `x in lo..<hi` | Inclusive / half-open range check (`bool`). |
| `typeof(expr)` | Compile-time expression type. |
| `nameof(expr)` | String literal of identifier/expression name. |
| `typeinfo(T)` | `nc_type_info` descriptor (`name`, `size`, `align`, `kind`). |
| `static_assert(cond, msg)` | Lowers to C11 `_Static_assert`. |
| `assert(cond)` | Runtime assertion (`<assert.h>`). |
| `va_arg(ap, Type)` | C variadic argument extraction (`<stdarg.h>`). |

Operators: wrapping `+%`, `-%`, `*%`; saturating `+|`, `-|`, `*|`.

## Built-in Type Methods

| Type | Fields / Methods |
| --- | --- |
| `str` | `.len`, `.ptr`, `s[i]`, `s[lo..<hi]`, `s += x`, `==`, `!=`, `.cstr()`, `.push_str(str)`, `.push_char(u8)`, `.clear()`, `.free()`, `.to_wstr(wchar[]) -> wstr!` |
| `wstr` | `.len`, `.ptr`, `s[i]`, `s[lo..<hi]`, `==`, `!=`, `.starts_with(wstr)`, `.to_utf8(u8[]) -> str!` |
| `wchar` | `.is_alpha() -> bool`, `.to_upper() -> wchar` |
| `T[N]` / `T[]` | `.len`, `.ptr`, `.sort()`, `.sort_by(fn<T, T>bool)`, `.binary_search(T) -> const T *` |
| `Error` | `.name -> const char *` |
| `nc_type_info` | `.name -> str`, `.size -> usize`, `.align -> usize`, `.kind -> i32` |
| `map<K, V>` | `.len`, `m[k]`, `m[k] = v`, `.get(K) -> V *`, `.has(K) -> bool`, `.remove(K) -> bool`, `.free()` |

## On-Demand C11 STD Headers

| Header | Triggered by (examples) |
| --- | --- |
| `<stdio.h>` | `printf`, `fprintf`, `snprintf`, `fopen`, `fread`, `fwrite`, `FILE`, `println`, `fmt_buf`, runtime traps |
| `<stdlib.h>` | `malloc`, `calloc`, `realloc`, `free`, `exit`, `abort`, `qsort`, `bsearch`, `atoi`, `strtol`, `getenv`, `system`, `sort` |
| `<stdint.h>` | `i8`..`i64`, `u8`..`u64`, `int8_t`..`uintptr_t`, `str` |
| `<stdbool.h>` | `bool`, `true`, `false`, `str`/`wstr` comparisons, `map<K, V>` |
| `<stddef.h>` | `size_t`, `ptrdiff_t`, `max_align_t`, `NULL`, `offsetof`, slices, `str`/`wstr`, `ReturnType!` |
| `<string.h>` | `memcpy`, `memmove`, `memset`, `memcmp`, `strlen`, `strcmp`, `strchr`, `strrchr`, `str`/`wstr` equality |
| `<math.h>` (`-lm`) | `sqrt`, `sin`, `cos`, `tan`, `pow`, `floor`, `ceil`, `fabs`, `log`, `exp` |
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

## Bundled Modules (`stdlib/neo/`)

See the [Standard Library Reference](stdlib/README.md) for the index and docs for all 30 `neo::*` modules.
