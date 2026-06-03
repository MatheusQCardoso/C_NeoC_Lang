# NeoC Language Specification & C11 Lowering Contract

> **Status:** Frozen v1.0 (ready for Milestone 1).
> **Language / extension / CLI:** **NeoC** (`.nc`, CLI: `neoc`).
> **Companion visualization:** [neoc_ideation.nc](file:///Users/matheusquirino/Documents/Workspace/superc/neoc_ideation.nc).
> **Implementation strategy:** Front-end compiler written in **C11**, lowering to clean **ISO C11**, compiled by the system C compiler (`cc`/`clang`/`gcc`).

---

## 1. Overview & Core Principles

1. **Strict ISO C11/C23 superset:** Every valid C program and header remains valid syntax with identical ABI, struct layout, calling conventions, and linker behavior.
2. **Single unified `include` rule & standard C linkage:** No `module` system, no `pub` keyword, no `extern "C"` wrapper required, and **no `.h` files needed for NeoC code**. `include "foo"`, `include "foo.nc"`, and `include <neo::list>` include NeoC `.nc` files (automatic include-once deduplication). `include "foo.h"`, `include <zlib.h>`, and `include "foo.c"` include C headers/sources. `static` is file-private; non-`static` has external linkage. Legacy `#include` and standard C `extern` remain valid for untouched C code.
3. **Strictly on-demand STD:** User code **never** needs to include `<stdio.h>`, `<stdint.h>`, `<stdlib.h>`, `<math.h>`, `<wchar.h>`, etc. The compiler tracks every STD symbol referenced during semantic analysis and emits `#include <...>` into the generated `.c` file **only** for headers actually used. Non-STD headers (project and third-party) must still be explicitly included.
4. **Optional semicolons (Unix + Win32):** Single-statement lines may end with `\n`, `\r\n`, or `;`. Explicit `;` always remains valid (and is used for multiple statements per line or C 3-clause `for` loops).
5. **Explicit static typing everywhere:** Every variable declaration and `for` loop header states its exact type (`Type name = value`). No weak typing, no implicit type-inference keywords (`let`, `var`, `auto`), and no inline `if` expressions (use ternary `cond ? a : b`).
6. **Consistent build semantics:** The language does not silently flip optimizations or semantics between "debug" and "release" modes. Users control builds explicitly with flags forwarded to `cc` (e.g. `-DDEBUG=1`, `-O2`, `-g`, `-fno-bounds-check`). `neoc` passes `-fwrapv` by default to `cc` so signed integer overflow (`+`, `-`, `*`) does not trigger surprise C UB miscompilations.
7. **Zero NeoC function modifiers:** No `[[...]]` annotations, and no `inline` or `noreturn` modifiers on NeoC functions (the C optimizer handles `=>` one-liners and lazy generics automatically; `void` suffices for non-returning functions). Layout/type keywords kept are `packed`, `alignas(N)`, `thread_local`, and `tagged`. Legacy C `inline`, `_Noreturn`, `extern`, `restrict`, and `register` remain valid pass-throughs for C compatibility.
8. **Zero hidden runtime:** No garbage collector, no separate runtime library to link. Minimal helper functions are emitted lazily as `static inline` C code **only** when referenced.

---

## 2. CLI Specification (`neoc`)

| Command | Behavior |
| --- | --- |
| `neoc <file.nc> [program args...]` | Generates C11, compiles into OS temp dir (`$TMPDIR` / `/tmp` on POSIX, `%TEMP%` on Win32, `.exe` suffix on Win32), runs immediately, and forwards program args and exit code. |
| `neoc build <file.nc> [-o <output>] [cc flags...]` | Generates C11 and compiles via `cc` (passing `-fwrapv` by default; respecting `CC` env var or `--cc <path>`), forwarding standard flags (`-O2`, `-g`, `-DDEBUG=1`, `-I...`, `-L...`, `-l...`, `-fno-bounds-check`). |
| `neoc gen <file.nc> [-o <out.c>]` | Emits a **single self-contained unity C11 file** (default) with `#line` directives pointing back to each original `.nc` file. |
| `neoc gen --each <file.nc> [-o <out_dir>]` | *(Milestone 2)* Emits one `.c` file per referenced `.nc` file plus a shared internal declarations/runtime header for incremental per-file builds. |
| `neoc test [<file.nc> \| <dir/>] [-f <substr>] [--exact]` | Runs `test "..."` blocks in a single file, directory, or recursively across the project. Filters by `-f` / `--exact`, live pretty-printing `[PASS]` / `[FAIL]` with elapsed seconds as each test completes, and exits non-zero on failure. |
| `neoc help` *(also `-h`, `--help`)* | Prints usage, commands, and compiler flags. |

**Shebang support:** If line 1 starts with `#!`, the lexer skips the entire line so `#!/usr/bin/env neoc` scripts execute directly on POSIX systems.

---

## 3. Lexical Structure, Optional Semicolons & Literals

### 3.1 New Keywords & Predeclared Identifiers

| Category | Identifiers |
| --- | --- |
| Primitive types | `i8`, `i16`, `i32`, `i64`, `u8`, `u16`, `u32`, `u64`, `isize`, `usize`, `f32`, `f64`, `bool`, `wchar` |
| Built-in text / meta / collection types | `str`, `wstr`, `map`, `any`, `Error` |
| Includes & linkage | `include` (first-class statement; `#include` stays valid) |
| Error & control flow | `fail`, `catch`, `defer`, `guard`, `tagged`, `in`, `test`, `todo` *(`error` is a normal identifier for C interop)* |
| Functions & type keywords | `fn`, `packed`, `alignas`, `alignof`, `static_assert`, `thread_local` *(legacy C `inline`, `_Noreturn`, `extern`, `restrict`, `register` pass through unchanged)* |
| Metaprogramming | `comptime`, `typeof`, `nameof`, `typeinfo`, `embed` |
| Conversions & init | `as`, `bitcast`, `uninit` |
| Predeclared constants | `nil` (shadowable by legacy C identifiers; `NULL` / `nullptr` stay valid), `EmptyError` |

> **Compatibility rule for `nil`:** `nil` is predeclared in the root scope as a pointer-compatible null constant rather than a hard parser keyword. Legacy C headers containing `int nil;` or `struct { int nil; }` continue to compile unchanged.

> **Discard placeholder (`_`):** `_` may be used wherever a variable, function/method parameter, `for`-loop binding, `catch (Error _)`, or tagged-union `.Variant(T _)` binding is declared, as well as the target of `_ = expr`. It is never added to scope (reading `_` emits a front-end error), multiple `_` bindings in the same signature or block never collide (lowering to unique hidden C11 names like `__nc_up_<idx>` / `__nc_u_<id>` with `(void)` suppression, or `(void)(expr)` for `_ = expr`), and legacy C macro calls like `_("text")` remain untouched.

### 3.2 Optional Semicolons & Line Ending Rules

1. **Line-ending normalization:** Lexer normalizes `\r\n` (Win32), `\n` (Unix), and `\r` to a single logical `NEWLINE` token.
2. **Ignored newlines:**
   - Inside `(...)` and `[...]` (multiline calls, parameter lists, index expressions).
   - Immediately after continuation tokens: `+`, `-`, `*`, `/`, `%`, `+%`, `-%`, `*%`, `+|`, `-|`, `*|`, `&`, `|`, `^`, `<<`, `>>`, `=`, `+=`, `-=`, etc., `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `??`, `?`, `:`, `,`, `=>`, `.`, `->`, `catch`, `return` *(only when not bare — see below)*.
   - Before `{` or `else` after `if`, `for`, `while`, `switch`, and function/struct/enum headers (preserves Allman brace style).
3. **Statement termination:**
   - Outside parens/brackets, any non-ignored `NEWLINE` ends the current statement identically to `;`.
   - Leading `*` or `-` on a new line starts a new statement (e.g. `i32 a = b\n*p = 5` parses as two statements, never multiplication).
   - Bare `return` followed by `NEWLINE` parses as `return;`.
   - Explicit `;` is always valid and required for multiple statements on one line or C 3-clause `for (int i = 0; i < n; i++)`.

### 3.3 Literals

| Literal | Example | Notes |
| --- | --- | --- |
| Integer with separators | `1_000_000` | Underscores stripped during lexing |
| Binary / hex integer | `0b1010_0101_u8`, `0xFF_80_00_u32` | Optional `_u8`, `_i32`, etc. width suffix |
| Hex float | `0x1.8p1` | Passed straight through to C11 |
| Raw string | `r"C:\Users\dev\a.txt"` | Backslashes treated literally; never interpolates `${...}` |
| Interpolated string | `"value=${x}"`, `L"wide=${w}"` | `\$` escapes literal `$`; compile-time formatted in `println`/`eprintln`/`wprintln`/`fmt_buf`/`wfmt_buf` |
| Multiline string | `"""..."""` | Common leading indentation trimmed at lex time |
| Wide char / wide string | `L'Ω'`, `L"wide"` | Native `wchar` / `wstr` literals (null-terminated) |

### 3.4 Operators & Punctuation

| Token | Meaning |
| --- | --- |
| `...` | Closed range (`lo...hi` includes `hi`) |
| `..<` | Half-open range (`lo..<hi` excludes `hi`; `..<0` open lower bound in `switch`) |
| `+%`, `-%`, `*%` | Explicit wrapping integer arithmetic |
| `+|`, `-|`, `*|` | Explicit saturating integer arithmetic |
| `??` | Pointer null-coalescing (evaluates LHS exactly once) |
| `=>` | Pattern `switch` arm / single-expression function body |
| `!` (type suffix) | Open error return type (`T!`, `void!`) |
| `?` (postfix) | Error propagation inside a `ReturnType!` function |
| `in` | Range membership (`a in 0...10`) and `for` iteration (`for (i32 k in 0..<n)`) |
| `(Type)expr` / `as` / `bitcast<T>` | C-style cast (always valid) / explicit numeric conversion / bit-preserving reinterpretation |
| `cond ? a : b` | Ternary conditional expression (no inline `if` expressions) |

---

## 4. Type System & Exact C11 Lowering

### 4.1 Primitive Types & Default Initialization

| NeoC | C11 | Header emitted on demand |
| --- | --- | --- |
| `i8` .. `i64` | `int8_t` .. `int64_t` | `<stdint.h>` |
| `u8` .. `u64` | `uint8_t` .. `uint64_t` | `<stdint.h>` |
| `isize` | `ptrdiff_t` | `<stddef.h>` |
| `usize` | `size_t` | `<stddef.h>` |
| `f32` / `f64` | `float` / `double` | *(none)* |
| `bool` | `bool` | `<stdbool.h>` |
| `wchar` | `wchar_t` | `<wchar.h>` |

**Implicit primitive conversions:**
- Just like C, all primitive numeric types (`i8..u64`, `isize`, `usize`, `f32`, `f64`, `bool`, `wchar`, `int`, etc.) convert and operate implicitly with each other. `str` and `wstr` stay strictly typed. C-style `(Type)expr` casts, `as`, and `bitcast<T>` are all valid.

**Zero-initialization rule:**
- File-scope and local declarations without `= expr` emit `= {0}` (aggregates/arrays) or `= 0` (scalars).
- Declarations with `= uninit` omit the initializer completely (no store emitted):
  ```c
  // NeoC:
  u8 scratch = uninit
  i32 count
  // C11:
  uint8_t scratch;
  int32_t count = 0;
  ```

### 4.2 Wrapping & Saturating Arithmetic

| NeoC | C11 Lowering |
| --- | --- |
| `a +% b` (signed `i32`) | `(int32_t)((uint32_t)(a) + (uint32_t)(b))` (avoids signed-overflow UB) |
| `a -% b` / `a *% b` | Same unsigned-domain calculation cast back to signed type |
| `a +| b` / `a -| b` / `a *| b` | Lazy `static inline` helper clamping to `[MIN, MAX]` |

### 4.3 Arrays & Slices (`T[N]`, `T[]`, `const T[]`)

- Fixed array syntax `T[N] name` lowers to C `T name[N]`.
- Slice types emit one `typedef` per element type actually used:
  ```c
  typedef struct { int32_t *ptr;       size_t len; } nc_slice_i32;
  typedef struct { const int32_t *ptr; size_t len; } nc_slice_const_i32;
  ```
- **Implicit coercion:**
  - Passing or assigning `T[N]` where `T[]` / `const T[]` is expected lowers to `(nc_slice_T){ .ptr = arr, .len = N }`.
  - Passing `T[N]` where a raw C pointer `T *` is expected decays to `T *` as in C.
- **Subslicing & pointer lifting:**
  - `a[lo..<hi]` → bounds-checked `(nc_slice_T){ .ptr = a.ptr + lo, .len = nc_slice_bounds(lo, hi, a.len, 0, __FILE__, __LINE__) }`.
  - `a[lo...hi]` → bounds-checked `(nc_slice_T){ .ptr = a.ptr + lo, .len = nc_slice_bounds(lo, hi, a.len, 1, __FILE__, __LINE__) }`.
  - `str[lo..<hi]` / `wstr[lo..<hi]` (and `...`) → zero-copy bounds-checked borrowed `str` (`cap = 0`) / `wstr`.
  - `ptr[lo..<hi]` → `(nc_slice_T){ .ptr = ptr + lo, .len = hi - lo }`.
- **Slice indexing:** `s[i]` lowers to `s.ptr[nc_bounds_check(i, s.len, __FILE__, __LINE__)]`. Passing `-fno-bounds-check` replaces `nc_bounds_check(i, len, f, l)` with `(i)`.
- **Native in-place sorting:** Fixed arrays (`T[N]`) and slices (`T[]`) have built-in `sort()` (ascending) and `sort_by(fn<T, T>bool cmp)` methods emitted lazily on-demand — zero include needed. Growable operations (`push_back`, `push_front`, `pop_back`, `pop_front`) live in `include <neo::list>`.

### 4.4 Strings (`str`, `wstr`) & Native Wide Text

```c
typedef struct { const uint8_t *ptr; size_t len; size_t cap; } nc_str;
typedef struct { const wchar_t *ptr; size_t len; } nc_wstr;
```

- **Single unified `str` type (`cap` ownership tag):**
  - `cap == 0`: borrowed / literal view (`"John"`, `fmt_buf`, `main(const str[] args)`) — zero heap allocation, `free` is a no-op, cloning is just a 24-byte copy.
  - `cap > 0`: heap-owned, always NUL-terminated UTF-8 buffer (produced by standalone `"${expr}"` interpolation or mutating methods `push_str` / `push_char`).
  - Local `str` values auto-free at scope exit via implicit `defer` when `cap > 0` (using non-mutating `nc_str_drop` for `const str`). Direct `return s` moves ownership without cloning; `str b = a` deep-clones **only** when `a.cap > 0`; rvalue temporaries (like `println("${p.full_name()}")`, `if (p.full_name() == "John Doe")`, or `p.full_name().len`) auto-free at the end of the enclosing statement. `str *` pointers are **never** auto-freed.
  - Storing an *owned* interpolated `str` inside a plain C struct field requires calling `.free()` manually (just like `map<K, V>`).
  - Methods: `.len`, `.ptr`, `.cstr()` (NUL-terminated `const char *`), `.push_str(str)` (also `s += expr`), `.push_char(u8)`, `.clear()`, `.free()` (idempotent), `.to_wstr(wchar[])`. Mutating methods (`push_str`, `push_char`, `clear`, `+=`) are rejected on `const str`.
- String literals `"hello"` and `L"wide"` are always null-terminated.
  - In `str` / `wstr` context: `(nc_str){ (const uint8_t *)"hello", 5, 0 }` / `(nc_wstr){ L"wide", 4 }`.
  - In raw C pointer context (`const char *` / `const wchar_t *`): passed straight through as `"hello"` / `L"wide"`.
- Value equality `a == b` lowers to:
  ```c
  (a.len == b.len && (a.len == 0 || memcmp(a.ptr, b.ptr, a.len * sizeof(*a.ptr)) == 0))
  ```
- Built-in `wchar`/`wstr` utilities (`wc.is_alpha()`, `wc.to_upper()`, `ws.starts_with(...)`, `ws.to_utf8(buf)`, `s.to_wstr(wbuf)`, `wfmt_buf(wbuf, ...)`, `wprintln(...)`) are emitted lazily as `static inline` helpers using `<wchar.h>` / `<wctype.h>`.
- **String interpolation (`"${expr}"` / `L"${expr}"`):**
  - Inside `println`, `eprintln`, `wprintln`: lowers directly to `printf`/`fprintf(stderr, ...)`/`wprintf` calls using the expression's known static type (zero buffer / zero heap allocation).
  - Inside `fmt_buf(buf, "...")` / `wfmt_buf(wbuf, L"...")`: writes into the caller-provided buffer and truncates safely like `snprintf` (`cap = 0`, zero heap allocation).
  - Standalone `"${expr}"` allocates an exact-sized owned `str` (`cap = len + 1`) via `nc_str_fmt`, which auto-frees cleanly on scope exit or statement end.
  - Standalone wide `L"${expr}"` remains disallowed (use `wfmt_buf` or `wprintln`).
  - Raw strings (`r"..."`) never interpolate; `\$` escapes a literal `$`.
- **UTF-8 indexing:** `str.len` is O(1) UTF-8 byte length and `s[i]` yields a `u8` byte (character-level indexing uses native `wstr` / `wchar`).

### 4.5 Pointers, `nil` & `??` (No Optionals)

- NeoC has **no `T?` optional types** and no `none` keyword. Absence is represented by `nil` pointers (or `ReturnType!` errors for value-returning operations).
- `nil` lowers to `((void *)0)` (`NULL`).
- `expr ?? fallback` evaluates `expr` **strictly once** via a hoisted temporary in pure ISO C11 (no GNU statement-expression extension required):
  ```c
  // NeoC:
  const i32 *p = maybe_ptr ?? &fallback
  // C11:
  const int32_t *__nc_t0 = (maybe_ptr);
  const int32_t *p = (__nc_t0 != NULL) ? __nc_t0 : (&fallback);
  ```

### 4.6 First-Class Function Pointer Types (`fn<>`, `fn<Args>`, `fn<Args>Ret`)

| NeoC | C11 |
| --- | --- |
| `fn<>` | `void (*)(void)` |
| `fn<const str>` | `void (*)(nc_str)` |
| `fn<i32>i32` | `int32_t (*)(int32_t)` |
| `typedef fn<i32, i32>i32 BinaryOp` | `typedef int32_t (*BinaryOp)(int32_t, int32_t);` |

- **Pure 1-pointer C ABI (no closures / anonymous functions):** `fn<...>` holds a pointer to an existing **named function** (e.g. `apply(vals, increment)`) or **struct method** (e.g. `const fn<const Rectangle *>f64 area_fn = Rectangle.area`, lowering directly to `&Rectangle__area`). Pass state/context explicitly via a pointer parameter (e.g. `thread_spawn(bump_shared, &shared)`).

### 4.6b Typed Allocation Built-ins (`malloc<T>`, `calloc<T>`, plain `free`)

The `<T>` type parameter disambiguates typed allocation from raw C `<stdlib.h>` calls (which remain completely untouched without `<T>`):

| NeoC | Return type | Semantics |
| --- | --- | --- |
| `malloc<T>(usize n)` | `T*!` | Allocates `n` **uninitialized** elements of `T`; fails on OOM |
| `calloc<T>(usize n)` | `T*!` | Allocates `n` **zero-initialized** elements of `T`; fails on OOM |
| `calloc<T>(usize n, T init_val)` | `T*!` | Allocates `n` elements initialized to `init_val`; fails on OOM |
| `free(ptr)` | `void` | Plain C `free` already accepts any `T *` (no `<T>` needed) |

### 4.6c Native Maps (`map<KeyType, ValueType>`)

Lazily emitted `static inline` open-addressing (Robin Hood) hash table per `(K, V)` pair actually used — zero bytes emitted if unused. Auto-generates hash and equality functions for primitives, `str`, `wstr`, pointers, enums, and plain structs.

```c
map<str, i32> scores = { "alice": 10, "bob": 20 }
// Local mutable `map<K, V>` values auto-free at scope exit via implicit `defer`.

scores["charlie"] = 30          // insert or update (auto-grows)
const i32 v = scores["alice"]   // read; traps at runtime if key is missing
i32 fallback = 0
const i32 safe = *(scores.get("dave") ?? &fallback) // .get() returns `V *` or `nil`
const bool exists = scores.has("bob")
scores.remove("bob")

for (const str k, i32 val in scores) { ... }   // read-only value copy
for (const str k, i32 *ptr in scores) { ... }  // mutable pointer to value
```

- **Strict key type checking:** `my_map[key]` enforces exact `KeyType` at compile time (wrong key type is a compile error, never coerced silently).
- **Missing-key behavior:** Reading `my_map[missing_key]` traps with file and line (consistent with out-of-bounds slice indexing and unmatched expression `switch`). Use `my_map.get(key)` when absence is expected (returns `ValueType *` or `nil`).
- **Memory & automatic scope-exit cleanup:**
  - `const map<K, V>` literals live in static/read-only memory — zero heap allocation, never freed.
  - Small mutable maps use inline Small-Buffer Optimization (no heap allocation until growth).
  - Local mutable `map<K, V>` values push an implicit `defer m.free()` onto the block's existing `defer` stack (suppressed on direct `return m`).
  - **Implicit deep clone on value copy:** `map<str, i32> b = a` allocates an independent copy of `a`'s entries so both safely auto-free with zero double-frees (pointer values are copied as pointers; `return a` moves without cloning; passing `&a` borrows with zero copy).
  - **`map<K, V> *` pointers are NEVER auto-freed** on scope exit (pass mutable maps by pointer to avoid aliasing).
  - **Owned `str` keys/values:** When `str` ownership is active, `map` deep-clones inserted keys/values, frees old values on overwrite, frees both key and value on `remove()`, and releases all live entries on `free()`/scope exit.
  - **Tombstone-aware growth:** Maps track occupied slots (`used`) separately from live entries (`len`) so heavy `put`/`remove` churn purges tombstones at the same capacity without unbounded table growth.
  - `m.free()` is idempotent (resets pointer/len to `NULL`/`0`), so manual early release is always double-free-safe. `scores.len` holds the current entry count.

### 4.7 Structs, Implicit-`self` Methods & Strict `.` vs `->`

- `struct Foo { ... }` automatically emits `typedef struct Foo Foo; struct Foo { ... };`.
- Field defaults (`f64 x = 0.0`) are substituted into struct compound literals for omitted fields.
- **Struct literal forms:** Both C syntax (`{ 3.0, 4.0 }`, `{ .x = 3.0, .y = 4.0 }`, `(Point){ ... }`) and NeoC shorthand (`Point{ 3.0, 4.0 }`, `Point{ .x = 3.0, .y = 4.0 }`, `Aligned{}`) are valid.
- **No custom operator overloading:** `[]` is strictly built-in for arrays, slices, pointers, and `map<K, V>`. Library containers like `List<T>` use methods (`list.get(i)`, `list.slice()`).
- **No tuple / multiple return values:** To avoid colliding with C's `(a, b)` comma operator, use plain structs with `{ ... }` literals for multi-value returns (and `ReturnType!` for errors).
- `packed struct Flags { ... }` uses a portable `NC_PACKED` macro (GCC/Clang `__attribute__((packed))` or MSVC `#pragma pack(push, 1)`).
- `alignas(16) struct Aligned { ... }` emits `_Alignas(16)` as required by C11.
- **Methods (strictly instance methods — NO static `Type.method()` calls):**
  - `RetType Struct.method(Args)` lowers to `RetType Struct__method([const] Struct *self, Args)`.
  - **`const`-ness of `self` is inferred from the method body:** if the body never mutates `self->*` or passes `self` to a mutating function/method, `self` is `const Struct *` (callable on both `const Struct` and `Struct`). Otherwise `self` is `Struct *`.
  - Bodyless forward prototypes accept an optional trailing `const` (`f64 Rectangle.area() const`).
  - There are **no static `Type.method()` calls** in NeoC. Constructors and factory helpers are plain C-style free functions (`arena_new`, `list_new`, `file_open`, `time_mono_sec`, `mutex_new`, `thread_spawn`). Referencing `Rectangle.area` without `()` therefore unambiguously names the method pointer.
- **Strict member access rule:** `.` always operates on values (`r.area()` → `Rectangle__area(&r)`), `->` always operates on pointers (`rp->area()` → `Rectangle__area(rp)`). No auto-deref.
- **Primitive methods (read-only, NeoC primitives only):**
  - User-defined methods are supported on the 17 NeoC primitive types: `i8`, `i16`, `i32`, `i64`, `isize`, `u8`, `u16`, `u32`, `u64`, `usize`, `f32`, `f64`, `bool`, `char`, `wchar`, `str`, `wstr` (not classic C types like `int`, `short`, `long`, `unsigned`, or `long double`).
  - `RetType prim.method(Args)` lowers to `RetType prim__method(const <C type> self, Args)` (by value, never pointer). `self` is strictly read-only — mutating `self` or taking `&self` is a compile-time error.
  - On pointers (`prim *p`), `p->method(...)` passes `*p`. Rvalue expressions (`(a + b).is_even()`, `'a'.is_alpha()`, `"hi".is_empty()`) work directly; numeric literals require parens (`(42).is_even()`) because `42.` is a C float literal.
  - Built-in primitive members (`str.len`, `str.ptr`, `str.to_wstr`, `wstr.len`, `wstr.ptr`, `wstr.starts_with`, `wstr.to_utf8`, `wchar.is_alpha`, `wchar.to_upper`) cannot be overridden.
  - `prim.method` without `()` yields a `fn<...>` function pointer; static `prim.method(...)` calls are disallowed.

### 4.8 Enums & Implicit Member Syntax (`.Variant`)

```c
// NeoC:
enum Color : u8 { Red, Green = 4, Blue }
// C11 (compatible with all C11 compilers):
typedef uint8_t Color;
enum { Color__Red = 0, Color__Green = 4, Color__Blue = 5 };
```

- **Target-typed `.Variant`:** When the type checker has an expected enum or tagged-union type (function argument, variable initializer, assignment, `==`/`!=` operand, struct field initializer, `switch` arm), `.Green` resolves directly to `Color__Green`.
- If no expected type exists (e.g. an untyped `any` variadic argument or `.Red == .Blue`), emit a compile error asking for explicit `Color.Red`.
- Explicit `Color.Green` is always valid. Classic C unscoped `enum` syntax remains valid for legacy C code.
- **Error enums (`enum Name : Error`):** Declares an error enum whose variants receive automatic unique identities (see §6). Explicit `= value` initializers are rejected at compile time.

### 4.9 Tagged Unions

```c
// NeoC (0, 1, or multiple payload fields with optional names):
tagged union Value { None, Int(i64), Float(f64), Text(str), Point(i32 x, i32 y) }
// C11:
typedef enum { Value__Tag_None, Value__Tag_Int, Value__Tag_Float, Value__Tag_Text } Value__Tag;
typedef struct {
    Value__Tag tag;
    union {
        int64_t Int;
        double Float;
        nc_str Text;
    } data;
} Value;
static inline Value Value__None(void) { return (Value){ .tag = Value__Tag_None }; }
static inline Value Value__Int(int64_t v) { return (Value){ .tag = Value__Tag_Int, .data.Int = v }; }
```

---

## 5. Control Flow & `defer` Lowering

### 5.1 Unified `switch`

- Classic C `switch (x) { case 0: ... break; default: ... }` passes straight through to C11.
- Pattern `switch` (`=>` arms, no fallthrough) lowers to an `if` / `else if` chain (or a C `switch` when all arms are constant integer/enum literals) after evaluating the scrutinee once into a temp variable:
  - Ranges: `a...b` → `(__s >= a && __s <= b)`, `a..<b` → `(__s >= a && __s < b)`, `..<0` → `(__s < 0)`.
  - OR patterns: `1 | 2` → `(__s == 1 || __s == 2)`.
  - Guards: `i32 x if x < 100` → bind `int32_t x = __s;` and test `x < 100`.
  - Tagged union arms: `.Int(i64 x)` → test `__s.tag == Value__Tag_Int`, bind `int64_t x = __s.data.Int;`.
  - `str` / `wstr` arms: `"foo" | "bar" => ...` lower to `nc_str_eq` / `nc_wstr_eq` value equality (rvalue `str` scrutinees are freed automatically).
- **Duplicate arm checking:**
  - Duplicate unguarded patterns (including duplicate enum/tagged-union variants regardless of payload binding name or `_`, duplicate literals/ranges, and duplicates within an OR pattern `|`) and duplicate `default` arms in a pattern `switch` are compile-time errors.
  - Guarded arms (`if cond`) may share a pattern with subsequent guarded or unguarded fallback arms.
- **Non-exhaustive semantics:**
  - *Statement `switch`:* unmatched value with no `default` simply does nothing.
  - *Expression `switch`:* unmatched value with no `default` emits:
    ```c
    else { nc_trap("unmatched switch expression", __FILE__, __LINE__); }
    ```

### 5.2 Typed `for` Loops & Labeled `break`/`continue`

- `for (T k in lo..<hi)` → hoists `hi` into a temp once, emits `for (T k = lo; k < __hi; ++k)`.
- `for (T k in lo...hi)` → hoists `hi` into a temp once, emits `for (T k = lo; k <= __hi; ++k)`.
- `for (T v in slice)` / `for (usize i, T v in slice)` / `for (T *v in slice)` → index loop over `0 ..< slice.len`.
- Labeled `break label` / `continue label` → C `goto __nc_break_label;` / `goto __nc_cont_label;` (after running defers active inside the exited scopes).

### 5.3 `defer { ... }` & Single-Statement `defer stmt`

- Each lexical block maintains a compile-time stack of deferred statements/blocks.
- Active defers run in **LIFO order** at every exit path from that block:
  1. Normal fallthrough at `}`
  2. `return` / `return expr`
  3. `fail expr`
  4. `expr?` early error return
  5. `break` / `continue` (only defers strictly inside the exited loop)
- **Critical `return` rule:** For `return expr`, evaluate `expr` into a temporary `__ret` **before** emitting the active defers, then `return __ret;`.

### 5.4 Guard Statements (`guard (cond) else { ... }`)

```c
guard (input.len > 0) else { fail ParseError.Empty }
guard (target != nil) else { return }
```

- Lowers directly to `if (!(cond)) { ... }`.
- The compiler verifies that the `else` block exits the enclosing scope (`return`, `fail`, `break`, `continue`, `exit(...)`, or `todo()`), keeping the happy path flat without nesting.

---

## 6. Open Error Handling (`ReturnType!`, `EmptyError`, `fail`, `?`, `catch`)

### 6.1 Linker-Safe `nc_error` Representation

Each error variant is a unique global symbol whose **address** is its error identity:

```c
typedef struct { const char *name; } nc_error_info;
typedef const nc_error_info *nc_error; /* NULL = no error */

/* Built-in EmptyError (emitted once when referenced) */
const nc_error_info NC_ERR_EmptyError = { "EmptyError" };

/* User error enum: `enum ParseError : Error { Empty, InvalidSyntax, OutOfRange }` */
extern const nc_error_info NC_ERR_ParseError_Empty;
const nc_error_info NC_ERR_ParseError_Empty = { "ParseError.Empty" };
```

Benefits:
- **Zero hash collisions** across separately compiled `.nc` files (the linker guarantees unique addresses).
- **Zero-cost comparison:** `err == &NC_ERR_ParseError_Empty` is a single pointer compare.
- **Free diagnostics:** `err.name` (lowering to `err->name`) gives `"ParseError.Empty"` or `"EmptyError"`.

### 6.2 Result Struct & Keywords

```c
typedef struct { nc_error err; int64_t val; } nc_res_i64;
typedef struct { nc_error err; } nc_res_void;
```

| NeoC | C11 Lowering (active `defer`s inserted before every `return`) |
| --- | --- |
| `fail ParseError.Empty` | `return (nc_res_i64){ .err = &NC_ERR_ParseError_Empty };` |
| `fail EmptyError` | `return (nc_res_i64){ .err = &NC_ERR_EmptyError };` |
| `return val` (in `i64!`) | `return (nc_res_i64){ .err = NULL, .val = (val) };` |
| `return` / fallthrough (in `void!`) | `return (nc_res_void){ .err = NULL };` |
| `const i64 n = parse_i64(t)?` | `nc_res_i64 __r = parse_i64(t); if (__r.err != NULL) { /* defers */ return (nc_res_Outer){ .err = __r.err }; } const int64_t n = __r.val;` |
| `expr catch fallback` | `nc_res_T __r = (expr); T x = (__r.err == NULL) ? __r.val : (fallback);` |
| `expr catch (Error err) ...` | `nc_res_T __r = (expr); if (__r.err != NULL) { nc_error err = __r.err; /* handler */ }` *(also accepts `catch (Error err) {}` and `catch (Error _) { ... }`)* |
| `expr catch { stmt... }` | `nc_res_T __r = (expr); if (__r.err != NULL) { /* handler without naming error */ }` *(`{ ... }` after `catch` is always a handler block; struct literal fallbacks use `catch Type{ ... }` or `catch ({ ... })`)* |
| `expr catch {}` | Explicitly discards an error without crashing |
| `expr` *(unhandled `ReturnType!`)* | `nc_res_T __r = (expr); if (__r.err != NULL) { nc_trap_err(__r.err, __FILE__, __LINE__); }` (allowed; auto-traps immediately on failure) |

> Inside a `ReturnType!` function, `fail` requires either `EmptyError` or a qualified `ErrorEnum.Variant` (no implicit `.Variant` for open `fail` sites). Unhandled errors never fail silently: calling a `ReturnType!` function without `?`, `catch`, or `catch {}` prints the error name and source location and aborts.

---

## 7. First-Class `include`, Functions, Generics & `main`

### 7.1 Headerless Multi-File `include` & Unity Mangling

- **Unified `include` extension rule:**
  - `include "foo"`, `include "foo.nc"`, or `include <neo::list>` → NeoC `.nc` file (AST-level, automatic include-once deduplication, no `.h` needed).
  - `include "foo.h"`, `include <zlib.h>`, or `include "foo.c"` → C header/source (C interop / `#include` pass-through + C declaration ingestion).
  - Legacy `#include` stays valid strictly for untouched C files.
- Resolves relative to the including file (then `-I` paths).
- **Single-file unity emission (`neoc gen`, `neoc build`, `neoc <file.nc>`):**
  - All included `.nc` files are emitted into one `.c` file with `#line` directives preserving each original `.nc` filename and line number.
  - File-scope `static` symbols in included files are mangled per file index (`__nc_f1__helper`, `__nc_f2__helper`) so two `.nc` files can each define `static i32 helper()` without colliding.
- **Per-file emission (`neoc gen --each`, Milestone 2):**
  - Emits one `.c` per `.nc` plus a shared internal header containing non-`static` declarations, types, `extern` `nc_error_info` descriptors, and `static inline` runtime helpers.

### 7.2 Order-Independent Declarations & C Emission Order

1. `#include <...>` (strictly on-demand STD headers) and explicit non-STD `#include`s
2. Minimal on-demand runtime helpers (`nc_trap`, `nc_bounds_check`, `nc_str`, `nc_slice_*`, `nc_res_*`, etc.)
3. Type definitions (`enum`, `struct`, `union`, `tagged union`, `typedef`, `fn<...>`)
4. Error descriptor definitions (`nc_error_info`)
5. Auto-generated forward prototypes for all functions & methods
6. Lazy monomorphized generic instantiations (`static inline` to prevent duplicate-symbol link errors)
7. Function and method definitions (with `#line` directives pointing back to each `.nc` source)
8. Optional `main` shim (only when user wrote `i32 main(const str[] args)`)

### 7.3 Default & Named Arguments

Any parameter with a default value is optional at call sites. `scale_and_add(4, .offset = 3)` resolves at the call site to positional C arguments: `scale_and_add(4, 2, 3)`.

### 7.4 Typed Slice Variadics (`Type... name`)

```c
// NeoC:
i32 sum_variadic(const i32... nums) { ... }
i32 s = sum_variadic(1, 2, 3)
// C11 (zero heap allocation):
int32_t s = sum_variadic((nc_slice_const_i32){ .ptr = (const int32_t[]){ 1, 2, 3 }, .len = 3 });
// Empty call `sum_variadic()`:
int32_t s0 = sum_variadic((nc_slice_const_i32){ .ptr = NULL, .len = 0 });
```

For heterogeneous variadics (`const any... args`, used by `println` / `fmt_buf`), the compiler emits a stack slice of `{ const nc_type_info *type; const void *ptr; }`. Legacy C `va_list` / `...` remains valid when calling existing C APIs.

### 7.5 Unconstrained Lazy Generics

- Generic functions (`T nc_min<T>(T a, T b)`) and generic types (`List<T>`, `Mutex<T>`) are **unconstrained AST recipes**.
- No C code is emitted for a recipe unless instantiated with concrete type(s).
- Instantiations are deduplicated per `(recipe, type_args)` and emitted as `static inline` in C (`nc_min__i32`), type-checking operations like `<` or `*` during expansion.
- Explicit type arguments use uniform `<T>` syntax with no `::` turbofish: `square<i32>(6)` (or `square(6)` when inferred).

### 7.6 `comptime` & Reflection

- Plain `const` with a constant initializer (file-scope or local) is automatically compile-time evaluable — no `comptime const` prefix needed.
- `comptime switch (T)`: selects one branch at compile time based on the concrete type `T`.
- `static_assert(cond, msg)` → C11 `_Static_assert(cond, msg)`.
- `typeof(expr)` → resolved AST type (usable in type positions).
- `nameof(expr)` → string literal of the identifier/expression name.
- `typeinfo(T)` → pointer to a lazily emitted, intentionally lean `const nc_type_info` descriptor (`{ str name; usize size; usize align; TypeKind kind }`, emitted only when used).
- `embed("path")` → reads the file at compile time (relative to the source file) and emits a static `const uint8_t[]` array wrapped as `nc_slice_const_u8` (`const u8[] data = embed("assets/neoc_logo.png")`).
- `todo()` → lowers to `nc_trap("not yet implemented", __FILE__, __LINE__)`. Use standard C `exit(code)` for explicit process exits (no `unreachable()` keyword).

### 7.7 Entrypoint `main` Forms

All four are valid:
- `i32 main(void)` → emitted verbatim as C `int main(void)`
- `i32 main()` → emitted verbatim as C `int main(void)`
- `i32 main(i32 argc, char **argv)` (or `int main(int argc, char *argv[])`) → emitted verbatim
- `i32 main(const str[] args)` → renames user function to `static int32_t __nc_user_main(nc_slice_const_str args)` and emits a stack-allocated C `int main(int argc, char **argv)` shim converting each `argv[i]` to `{ (const uint8_t *)argv[i], strlen(argv[i]) }`

### 7.8 Built-in Unit Tests (`test "name" { ... }` & `neoc test`)

```c
test "divmod basic" {
    const DivMod dm = divmod(17, 5)
    assert(dm.q == 3 && dm.r == 2)
}
```

- **Zero production cost:** `test "..." { ... }` blocks are completely stripped (0 bytes emitted) in `neoc build`, `neoc gen`, and `neoc <file.nc>`.
- **Runner lowering under `neoc test`:** Each test lowers to `static void __nc_test_N(void)` registered in `{ const char *file; const char *name; void (*fn)(void); }`. User `main()` is omitted and replaced by a tiny generated runner that:
  1. Accepts a single file (`neoc test math_test.nc`), a directory (`neoc test tests/`), or bare `neoc test` (recursively discovering `*_test.nc` / `.nc` files containing `test` blocks).
  2. Filters tests with `-f <substr>` (substring match) or `--exact` (exact match).
  3. Streams pretty-printed `[PASS]` / `[FAIL]` lines with elapsed time in seconds as each test finishes, followed by a summary and non-zero exit code if any test failed.

---

## 8. On-Demand STD Table, Win32 Portability & External Headers

### 8.1 Strictly On-Demand STD Mapping

| Referenced symbols / types | Emitted C11 header |
| --- | --- |
| `printf`, `fprintf`, `snprintf`, `fopen`, `FILE`, `stderr`, `stdout`, `puts` | `<stdio.h>` |
| `malloc`, `calloc`, `realloc`, `free`, `exit`, `EXIT_SUCCESS`, `EXIT_FAILURE`, `qsort`, `bsearch`, `strtol` | `<stdlib.h>` |
| `i8..u64`, `int8_t..uint64_t` | `<stdint.h>` |
| `bool`, `true`, `false` | `<stdbool.h>` |
| `usize`, `isize`, `size_t`, `ptrdiff_t`, `max_align_t`, `offsetof`, `NULL` | `<stddef.h>` |
| `memcpy`, `memmove`, `memset`, `memcmp`, `strlen`, `strcmp`, `strncat` | `<string.h>` |
| `sqrt`, `sin`, `cos`, `pow`, ... | `<math.h>` *(+ `-lm` link flag on Unix if needed)* |
| `wchar`, `wchar_t`, `wcslen`, `wstr` helpers | `<wchar.h>` |
| `iswalpha`, `towupper` (`wchar.is_alpha`, `wchar.to_upper`) | `<wctype.h>` |
| `errno`, `ERANGE`, ... | `<errno.h>` |
| `time`, `time_t`, `clock`, `clock_t` | `<time.h>` |
| `assert` | `<assert.h>` |
| `CHAR_BIT`, `INT_MAX`, ... | `<limits.h>` |
| `atomic_*`, `_Atomic` *(C11 pass-through; `atomic<T>` in `<neo::sync>`)* | `<stdatomic.h>` |
| `sig_atomic_t`, `signal`, `raise` | `<signal.h>` |
| `jmp_buf`, `setjmp`, `longjmp` | `<setjmp.h>` |
| `double complex`, `I`, `creal`, `cimag` *(C11 pass-through; `complex<T>` in `<neo::math>`)* | `<complex.h>` |
| `thrd_*`, `mtx_*` *(C11 pass-through; `Thread`/`Mutex<T>` in `<neo::sync>`)* | `<pthread.h>` (POSIX/macOS) or `<windows.h>` (Win32) |

### 8.2 Win32 Portability Contract

- **Line endings:** `\r\n`, `\n`, and `\r` normalized identically in the lexer.
- **Temp runs (`neoc file.nc`):** Uses `%TEMP%` and `.exe` suffix on Windows, `$TMPDIR`/`/tmp` on POSIX.
- **Wide text (`wchar`/`wstr`):** `to_utf8` / `to_wstr` handle both `sizeof(wchar_t) == 2` (UTF-16 surrogate pairs on Win32) and `sizeof(wchar_t) == 4` (UTF-32 on POSIX).
- **Struct packing:** Emits `NC_PACKED` expanding to `#pragma pack` on `_MSC_VER` and `__attribute__((packed))` on GCC/Clang.
- **Threading:** `Thread` / `Mutex<T>` wrap `<pthread.h>` on POSIX/macOS and `<windows.h>` on Win32.

### 8.3 External C Header Strategy

- Non-STD C headers (`include "lib.h"` / `include <zlib.h>` / `#include "..."`) are forwarded to the output C and deduplicated by canonical path.
- **Milestone 1:** Support headerless `include "file.nc"` natively and forward external C `#include`s through to `cc`.
- **Milestone 2:** Invoke `cc -E` (or integrate a preprocessor + lenient C declaration reader / optional `libclang`) to ingest arbitrary third-party C headers directly into the semantic symbol table.

### 8.4 Bundled NeoC Libraries (`include <neo::...>`)

Post-compiler standard libraries written in **pure NeoC** live under `stdlib/neo/` (`::` maps to `/`, e.g. `include <neo::arena>` → `stdlib/neo/arena.nc`). This keeps the compiler core lean while dogfooding NeoC itself:

| Include | Contents (plain functions + instance methods) |
| --- | --- |
| `include <neo::arena>` | `Arena`, `arena_new` (`neo::mem` is reserved for future low-level memory utilities) |
| `include <neo::list>` | `List<T>`, `list_new<T>` (contiguous storage: `push_back`, `push_front`, `pop_back`, `pop_front`, `get`, `sort`, `sort_by`, `slice`, `free`) |
| `include <neo::time>` | Plain value-returning time functions (`time_now_unix`, `time_mono_sec`, `time_mono_ms`, `time_mono_us`, `time_since_sec`, `time_since_ms`) |
| `include <neo::fs>` | `File`, `FileMode`, `file_open` |
| `include <neo::thread>` | `Thread`, `thread_spawn<T>` |
| `include <neo::sync>` | `Mutex<T>`, `MutexGuard<T>`, `mutex_new<T>` |
| `include <neo::math>` | `MATH_PI`, `MATH_TAU`, `math_clamp_f64`, `math_lerp_f64`, `Complex`, `complex_add` |
| `include <neo::vec>` | `Vec2`, `Vec3`, `vec2_add`, `vec2_sub`, `vec2_scale`, `vec2_dot`, `vec3_add`, `vec3_dot` |
| `include <neo::simd>` | `f32x4` and portable SIMD vector helpers |

Built-in on-demand STD stays focused on C STD headers plus minimal NeoC primitives (`str`/`wstr`, array/slice `sort()`/`sort_by()`, `println`/`eprintln`/`fmt_buf`/`wprintln`/`wfmt_buf`, `malloc<T>`/`calloc<T>`/`free`, `map<K, V>`).

---

## 9. Compiler Architecture, Bootstrap & Milestones

### 9.1 Host Language: C11 (Incremental Self-Hosting)

The bootstrap compiler (`neoc`) is written in **clean ISO C11** built with `cc` + `make` (zero external dependencies). Because NeoC is a strict C superset, **self-hosting requires zero rewrite**: once Milestone 2 is stable, individual compiler `.c` files can be renamed to `.nc` and upgraded one file at a time.

### 9.2 Pipeline & Proposed Layout

> See [PLAN.md](PLAN.md) for the phased roadmap (every `.c`/`.h` file under `src/` is capped at **600 lines** and **80 characters per line**, splitting oversized files into `src/<module>/` subdirectories, enforced by `scripts/check_lines.sh`).

```text
source (.nc)
  -> lexer      (tokens, \r\n normalization, optional `;` NEWLINEs, shebang, literals)
  -> parser     (full AST; handles C + NeoC syntax + first-class `include`)
  -> sema       (symbol table, types, implicit self, .Variant, STD & generic usage)
  -> lower      (desugars defer, switch, ReturnType!, slices, variadics, generics)
  -> c_emit     (clean C11 + #line directives + strictly on-demand #include <...>)
  -> driver     (CLI: run / build / gen / gen --each / help; invokes `cc`)
```

```text
neoc/
  SPEC.md
  Makefile
  src/
    main.c        # CLI driver (`neoc`, `build`, `gen`, `help`) & `cc` invocation
    arena.c/.h    # Fast compiler-internal arena allocator
    str.c/.h      # Length-prefixed string view & interning
    lexer.c/.h    # Tokenizer (Unix/Win32 newlines, shebang, literals)
    ast.h         # AST node & type definitions
    parser.c/.h   # Recursive-descent parser (with Pratt expressions)
    sema.c/.h     # Type checking, implicit self, .Variant, STD tracker
    lower.c/.h    # Desugaring & lazy generic monomorphization
    c_emit.c/.h   # C11 code emitter with #line support
    std_map.c/.h  # On-demand STD symbol -> C header registry
  tests/
    run_tests.sh  # Compile-and-run golden tests
```

### 9.3 Milestones

- **Milestone 1 — End-to-End Vertical Slice:**
  - CLI (`neoc <file.nc>`, `neoc build`, `neoc gen`, `neoc test [-f] [--exact]`, `neoc help`), `#!` shebang, optional semicolons (`\n`/`\r\n`/`;`), first-class `include "file.nc"`, primitives + implicit C numeric conversions, `(Type)expr` + `as` + `bitcast<T>` casts, zero-init / `= uninit`, explicit declarations, `nil` / `??`, `T[]` + implicit `T[N]` coercion, `str` / `wstr` (`L"..."`), string interpolation (`"${expr}"` / `L"${expr}"`), string-literal C coercion, `println`/`eprintln`/`fmt_buf`/`wprintln`/`wfmt_buf`/`to_utf8`/`to_wstr`, `malloc<T>`/`calloc<T>`/`free`, first-class `fn<...>` function/method pointers (no closures), structs with implicit-`self` methods (`.` vs `->`), enums + `.Variant`, classic & pattern `switch` (with runtime trap on unmatched expression `switch`), typed `for` loops, `guard (...) else { ... }`, `defer { ... }` / `defer stmt`, `ReturnType!` + `EmptyError` + `fail`/`?`/`catch`/`catch {}` + auto-trap on unhandled error, `embed("path")`, `todo()`, `test "..." { ... }` runner (streaming pretty-print with seconds), all 4 `main` forms, on-demand STD `#include` tracking, `#line` directives, and `cc` invocation.
  - **Exit criterion:** Compile and run a real multi-file `.nc` program end-to-end with zero `.h` files and zero STD includes; verify the emitted C11 only includes referenced headers.
- **Milestone 2 — Power Features, Full C Superset & `--each`:**
  - Unconstrained lazy on-demand generics (`static inline` monomorphization), `tagged union`, default & designated named args, typed slice variadics (`Type... name`), `comptime` functions / `comptime switch (T)` / lean `typeinfo(T)` / `nameof`, `map<K, V>` (with implicit clone & auto-free for local values), `neoc gen --each`, and external C header ingestion (`cc -E` / declaration importer).
  - **Exit criterion:** Compile [neoc_ideation.nc](file:///Users/matheusquirino/Documents/Workspace/superc/neoc_ideation.nc) and existing C11 test programs verbatim.
- **Milestone 3 — Incremental Self-Hosting & Bundled `<neo::...>` Libraries:**
  - Port compiler source files incrementally from `.c` to `.nc` and verify bootstrap fixpoint (`stage1` compiles `stage2`, `stage2` compiles `stage3`, identical output).
  - Build bundled pure-NeoC libraries under `stdlib/neo/` (`include <neo::arena>`, `<neo::list>`, `<neo::time>`, `<neo::fs>`, `<neo::thread>`, `<neo::sync>`, `<neo::math>`, `<neo::vec>`, `<neo::simd>`).
