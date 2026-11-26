# NeoC Language Guide

NeoC is a strict ISO C11/C23 superset: existing C code continues to work unchanged, while modern ergonomics are available everywhere with zero garbage collection and zero hidden allocations.

## Optional Semicolons & Line Endings

- `\n`, `\r\n` (CRLF), and `\r` are normalized identically.
- Semicolons are optional at the end of single-statement lines.
- Both Allman and K&R braces work, and lines starting with `*p = ...` remain separate statements.

## Types, Variables & Initialization

Types are always explicit (no `let`, `var`, or `auto`):

- Signed integers: `i8`, `i16`, `i32`, `i64`, `isize`
- Unsigned integers: `u8`, `u16`, `u32`, `u64`, `usize`
- Floats: `f32`, `f64`
- Other built-ins: `bool`, `wchar`, `str`, `wstr`, `Error`, `any`
- Classic C types remain valid: `void`, `char`, `short`, `int`, `long`, `float`, `double`, `double complex`, `_Atomic`, `size_t`, etc.

Variables are zero-initialized by default unless opted out with `= uninit`:

```nc
i32 zero_val          // 0
i32 scratch = uninit  // uninitialized (C semantics)
const i32 answer = 42
```

### Discard Placeholder (`_`)

Use `_` instead of C's `(void)unused` idiom for unused variables, parameters, loop bindings, `catch (Error _)`, or tagged-union `.Variant(T _)` bindings. `_` is never added to scope (reading it is a compile error), and multiple `_` bindings never collide. `_ = expr` evaluates `expr` and discards its result (still trapping if an unhandled `ReturnType!` fails):

```nc
void callback(i32 _, i32 _, i32 *out) {
    *out = 1
}

const i32 _ = compute()
_ = side_effect()
for (usize _, i32 v in items) {
    total += v
}
```

Legacy C macro calls like `_("localized")` remain untouched.

## Arrays & Slices

```nc
i32[4] fixed = { 1, 2, 3, 4 }
const i32[] half_open = fixed[0..<2]  // len = 2 (elements 0, 1)
const i32[] inclusive = fixed[0...2]  // len = 3 (elements 0, 1, 2)
```

- `T[N]` implicitly coerces to `T[]` / `const T[]`, and `T[]` implicitly coerces to `const T[]`, across direct, generic, and method calls (or decays to `T *` for C APIs).
- Slices carry `{ ptr, len }` and support bounds-checked `s[i]`, `.len`, `.ptr`, `.sort()`, `.sort_by()`, and `.binary_search()`.

## Strings, Wide Strings & Interpolation

```nc
const str s = "hello"
const str raw = r"no\nescapes\here"
const str multi = """
    line 1
    line 2
    """
const wstr ws = L"NeoC"
const wchar wc = L'a'

assert(s == "hello")         // value equality
assert(wc.is_alpha())
assert(wc.to_upper() == L'A')
assert(ws.starts_with(L"Neo"))
```

Compile-time interpolation (`"${expr}"` / `L"${expr}"`) inside `println`, `eprintln`, `wprintln`, `fmt_buf`, and `wfmt_buf` performs zero hidden heap allocation (escape literal `$` with `\$`):

```nc
u8[64] buf
const str msg = fmt_buf(buf, "value=${42}, literal=\${x}")
println("${msg}")
```

### Unified `str` (Borrowed & Owned)

NeoC has **one** UTF-8 string type, `str` (`{ ptr, len, cap }`):

- **Literals, `fmt_buf`, and borrowed views** set `cap = 0` — zero heap allocation, `free` is a no-op, and copying is just a 24-byte value copy.
- **Standalone `"${expr}"`** (and mutating methods `push_str` / `push_char`) allocates an owned buffer (`cap > 0`) that auto-frees on scope exit via implicit `defer` (`return s` moves without cloning; `return cond ? self.s : ""` clones `self.s` safely instead of aliasing into the caller's temporary; `str b = a` deep-clones only if `a.cap > 0`; temporaries like `println("${p.full_name()}")` free at the end of the statement; `str *` pointers are never auto-freed).

```nc
struct Person {
    str first
    str last
    i32 age
}

const str Person.full_name() => "${self.first} ${self.last}"
bool Person.is_adult() => self.age >= 18

Person p = { "John", "Doe", 35 }
println("${p.full_name()} is an adult? ${p.is_adult()}")

str greeting = "Hello"
greeting.push_str(", ")
greeting.push_str(p.full_name())
greeting.push_char('!')
assert(greeting == "Hello, John Doe!")
```

`str` methods: `.len`, `.ptr`, `.cstr()` (for C APIs), `.push_str(s)` (or `s += expr`), `.push_char(c)`, `.clear()`, `.free()`, `.to_wstr(wbuf)`. Slicing `s[lo..<hi]` / `s[lo...hi]` returns a zero-copy borrowed `str` (`cap = 0`) with runtime bounds checks. Mutating methods (`push_str`, `push_char`, `clear`, `+=`) require mutable `str` (not `const str`). Storing an owned interpolated `str` inside a plain C struct field requires calling `.free()` manually (same rule as `map<K, V>`). Standalone wide `L"${expr}"` still requires `wfmt_buf` or `wprintln`.

Convert between UTF-8 and native `wchar` (`UTF-16` on Win32, `UTF-32` on POSIX) using caller-provided buffers:

```nc
wchar[32] wbuf
u8[32] ubuf
const wstr w = s.to_wstr(wbuf) catch return
const str back = w.to_utf8(ubuf) catch return
```

## Pointers, `nil` & `??`

NeoC uses pointers + `nil` instead of optionals:

```nc
i32 fallback = 10
i32 *p = nil
const i32 val = *(p ?? &fallback)  // single-eval LHS
```

`NULL` and `nullptr` remain valid in C interop.

## Function Pointers (`fn<...>Ret`)

```nc
i32 add(i32 a, i32 b) => a + b

i32 apply(fn<i32, i32>i32 op, i32 x, i32 y) => op(x, y)

fn<i32, i32>i32 pick() => add
```

No closures are allocated; `fn<...>` lowers to a plain 1-pointer C function pointer.

## Structs, Methods & `.` vs `->`

Methods are declared as `ReturnType Type.method(...)` with an implicit `self` pointer (inferred `const Type *` when `self` is never mutated). Member access is strictly `.` on values and `->` on pointers (inside methods, `self.field` is shorthand):

```nc
struct Counter {
    i32 value = 0  // default field value used by Counter{}
}

i32 Counter.get() => self.value
void Counter.add(i32 n) {
    self.value += n
}

Counter c = Counter{}
c.add(5)
Counter *cp = &c
assert(cp->get() == 5)
```

Use `packed struct` and `alignas(N)` (on structs or fields) for explicit layout control.

### Primitive Methods (Read-Only)

NeoC primitives (`i8`..`i64`, `isize`, `u8`..`u64`, `usize`, `f32`, `f64`, `bool`, `char`, `wchar`, `str`, `wstr`) support read-only user-defined methods passed by value (`const T self`):

```nc
bool char.is_alpha() => (self >= 'a' && self <= 'z') || (self >= 'A' && self <= 'Z')
bool i32.is_even() => self % 2 == 0
bool str.is_empty() => self.len == 0

const i32 n = 4
const i32 *p = &n
assert(n.is_even() && p->is_even() && (42).is_even())
assert('z'.is_alpha() && "".is_empty())

const fn<i32>bool even_fn = i32.is_even
assert(even_fn(8))
```

Mutating `self`, overriding built-in members (like `str.len`), static `T.method(...)` calls, and defining/calling methods on classic C types (like `int` or `long double`) are rejected at compile time.

## Enums & Tagged Unions

```nc
enum Color : u8 { Red, Green, Blue }
enum ParseErr : Error { Empty, BadDigit }  // error enum (no `= value`)

void paint(Color c) {
    switch (c) {
        .Red => println("red"),
        .Green | .Blue => println("cool"),
    }
}

tagged union Event {
    Quit,
    Move(i32 x, i32 y),
    Ping(i32),
}

Event ev = Event.Move(10, 20)
const i32 code = switch (ev) {
    .Quit => -1,
    .Move(i32 dx, i32 dy) => dx + dy,
    .Ping(i32 _) => 0,
}

const i32 clamped = switch (ev) {
    .Quit => -1,
    .Move(i32 dx, i32 _) if dx > 0 => dx,
    .Move(i32 _, i32 _) => 0,
    .Ping(i32 _) => 0,
}
```

Repeating the same unguarded pattern (such as `.Move(i32 dx)` followed by `.Move(i32 _)`) or repeating `default` in a pattern `switch` is a compile-time error; an earlier arm with an `if` guard may be followed by another guarded or unguarded fallback arm for the same pattern.

## Control Flow: `guard`, `defer`, `switch`, `for`

### `guard`
The `else` block must exit the enclosing scope (`return`, `fail`, `break`, `continue`, `exit(...)`, or `todo()`):

```nc
guard (ptr != nil) else { fail EmptyError }
```

### `defer`
Runs in LIFO order when leaving the enclosing scope. `return expr` evaluates `expr` *before* running deferred statements:

```nc
defer close_resource()
defer {
    cleanup_step_2()
    cleanup_step_1()
}
```

### Unified `switch`
Supports classic C `switch`/`case` as well as NeoC pattern `switch` (statements and expressions) with OR patterns (`1 | 2`, `"run" | "build"`), ranges (`10..<20`, `20...30`, `..<0`), `.Variant`, tagged-union bindings, `str`/`wstr` equality, and guard arms (`i32 x if x > 0 =>`):

```nc
const str label = switch (n) {
    ..<0 => "negative",
    0 => "zero",
    1 | 2 => "small",
    3...10 => "medium",
    i32 x if x > 100 => "huge",
    default => "large",
}
```

Duplicate unguarded patterns (and duplicate `default` arms) are rejected at compile time. Unmatched expression `switch` arms trap cleanly at runtime with file/line info.

### `for` Loops & Labels

```nc
for (i32 i in 0..<n) { /* 0 .. n-1 */ }
for (i32 i in 0...n) { /* 0 .. n   */ }
for (i32 _ in 0..<n) { /* repeat n times */ }
for (i32 v in slice) { /* by value */ }
for (usize i, i32 v in slice) { /* indexed */ }
for (i32 *p in slice) { *p += 1 } /* in-place mutation */
for (str k, i32 v in my_map) { /* map entries */ }
for (str _, i32 v in my_map) { /* discard key */ }

outer:
for (i32 i in 0..<4) {
    defer outer_cleanup()
    for (i32 j in 0..<4) {
        if (j == 2) continue outer
        if (i == 3) break outer
    }
}
```

## Open Error Handling

```nc
enum ParseErr : Error { Empty, BadDigit }

i32! parse_pos(i32 n) {
    guard (n >= 0) else { fail ParseErr.BadDigit }
    if (n == 99) fail EmptyError
    return n
}

void! check(i32 n) {
    const i32 _ = parse_pos(n)?   // propagates error after running defers
}
```

All `catch` forms:
- `expr catch fallback`
- `expr catch return` / `expr catch return val`
- `expr catch fail OtherErr.Variant`
- `expr catch {}` (explicit discard)
- `expr catch { cleanup(); return -1 }` (error-less handler block)
- `expr catch (Error e) { ... }` (also `catch (Error e) {}` and `catch (Error _) { ... }`)
- `expr catch (Error e) switch (e) { ParseErr.Empty => 0, default => -1 }`

Note: `{ ... }` after `catch` is always a handler block; use `catch Type{ ... }` or `catch ({ ... })` for struct literal fallbacks. Leaving a `ReturnType!` result unhandled automatically traps with error name and source location.

## Default Args, Named Args & Slice Variadics

```nc
i32 scale_add(i32 base, i32 scale = 2, i32 offset = 1) => base * scale + offset

const i32 r = scale_add(10, .offset = 5, .scale = 3)  // 35

i32 sum_all(i32... xs) {
    i32 total = 0
    for (i32 v in xs) total += v
    return total
}
const i32 s = sum_all(1, 2, 3, 4)  // stack compound literal, zero heap
```

Default and named arguments also work on generic functions (for example, `list_new<i32>()` uses `Arena *arena = nil` by default). For C variadic interop, native `va_arg(ap, Type)` is supported directly; passing a non-literal `str` directly to `printf`-family or C variadic functions is rejected at compile time (use `println("${s}")` or `%.*s` with `(i32)s.len` and `s.ptr`).

## Unconstrained Lazy Generics & `comptime`

Generics are AST recipes expanded on demand as `static inline` C code (unused recipes emit zero bytes):

```nc
struct Box<T> { T val }
T Box<T>.get() => self.val

T nc_max<T>(T a, T b) => a > b ? a : b

usize width<T>() => comptime switch (T) {
    u8 => 1,
    i32 | f32 => 4,
    default => sizeof(T),
}
```

Compile-time helpers: `static_assert(cond, msg)`, `typeof(expr)`, `nameof(expr)`, `typeinfo(T)` (`.name`, `.size`, `.align`, `.kind`), `embed("path")`. Generic type inference also handles `T[N]` → `const T[]`, `map<K, V>`, and `fn<...>` function-pointer arguments (including passing plain function names directly, such as `iter_map(nums, sq)`). The keywords `map` and `any` may also be used as contextual method/member names after `.` and `->` (e.g., `list.map(f)`, `list.any(pred)`).

## Native Maps (`map<K, V>`)

Open-addressing hash map with inline small-buffer storage (8 slots) before heap growth:

```nc
map<str, i32> scores = { "alice": 10, "bob": 20 }
scores["carol"] = 30
const i32 a = scores["alice"]    // traps if missing
const i32 *maybe = scores.get("dave")  // returns nil if missing
assert(scores.has("bob"))
scores.remove("bob")

map<str, i32> copy = scores      // implicit deep clone
```

Local mutable `map<K, V>` values are auto-freed on scope exit via implicit `defer` (pointers `map<K, V> *` are never auto-freed; returning a map moves ownership). Keys are strictly type-checked at compile time.

## Multi-File `include`, `main` Forms & `test`

- `include "helper"` / `include "helper.nc"` / `include <neo::list>` → NeoC file (include-once deduplicated).
- `include "foo.h"` / `include <zlib.h>` / `include "foo.c"` → C interop pass-through & header type ingestion.
- Valid `main` signatures: `i32 main(void)`, `i32 main()`, `i32 main(i32 argc, char **argv)`, `i32 main(const str[] args)`.
- Built-in tests (emitted as zero bytes outside `neoc test`):

```nc
test "basic math" {
    assert(2 + 2 == 4)
}
```
