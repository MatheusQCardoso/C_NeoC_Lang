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
| `str` | `.len`, `.ptr`, `==`, `!=`, `.to_wstr(wchar[]) -> wstr!` |
| `String` | Owned 32-byte SBO UTF-8 string (auto-freed on scope exit): `.len`, `.ptr`, `s[i]`, `==`, `!=` (vs `String`/`str`), `.as_str() -> str`, `.cstr() -> const char *`, `.push_str(str)`, `.push_char(u8)`, `.clear()`, `.free()` |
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
| `<stdarg.h>` | `va_list`, `va_start`, `va_end`, `va_copy`, standalone `"${...}"` (`String`) |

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
- `void List<T>.free()`

### `include <neo::time>`
Plain value-returning timestamps and monotonic timing helpers (no wrapper struct):
- `i64 time_now_unix()` — Unix epoch seconds
- `f64 time_mono_sec()` — monotonic seconds
- `f64 time_mono_ms()` — monotonic milliseconds
- `i64 time_mono_us()` — monotonic microseconds
- `f64 time_since_sec(f64 start)` — elapsed seconds since `start`
- `f64 time_since_ms(f64 start)` — elapsed milliseconds since `start`

### `include <neo::fs>`
Lightweight file I/O wrapper:
- `enum FileMode : u8 { read, write, append }`
- `struct File { FILE *fp }`
- `File! file_open(const str path, FileMode mode)`
- `void! File.write_all(const str data)`
- `void File.flush()`
- `void File.close()`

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

### `include <neo::math>`
Scalar constants/helpers and complex numbers:
- `const f64 MATH_PI`, `const f64 MATH_TAU`
- `f64 math_clamp_f64(f64 v, f64 lo, f64 hi)`
- `f64 math_lerp_f64(f64 a, f64 b, f64 t)`
- `struct Complex { f64 re; f64 im }`
- `Complex complex_add(Complex a, Complex b)`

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
