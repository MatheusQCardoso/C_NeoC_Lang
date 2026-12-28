# NeoC Language Guide

NeoC is a C11/C23 superset. Standard C keeps working as-is, and everything below lowers straight to plain C11 with no garbage collector.

## Semicolons and Line Endings

- `\n`, `\r\n`, and `\r` are normalized identically.
- Semicolons are optional at the end of single-statement lines.
- Both K&R and Allman braces work, and a line starting with `*p = ...` starts a new statement.

## Types, Variables, and Initialization

I kept types explicit everywhere, so there's no `let`, `var`, or `auto`:

- Signed ints: `i8`, `i16`, `i32`, `i64`, `isize`
- Unsigned ints: `u8`, `u16`, `u32`, `u64`, `usize`
- Floats: `f32`, `f64`
- Other built-ins: `bool`, `wchar`, `str`, `wstr`, `Error`, `any`
- Classic C types still work (`void`, `char`, `int`, `long`, `double`, `double complex`, `_Atomic`, `size_t`, etc.).

Variables default to zero-init unless you opt out with `= uninit`:

```nc
i32 zero_val
i32 scratch = uninit
const i32 answer = 42
```

### Discards (`_`)

Use `_` instead of `(void)unused` for unused variables, parameters, loop bindings, `catch (Error _)`, or `.Variant(T _)` bindings. It's never added to scope and you can reuse it as many times as you need. `_ = expr` evaluates `expr` and discards the value (still trapping on unhandled errors):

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

Macro calls like `_("text")` are left alone.

## Arrays and Slices

```nc
i32[4] fixed = { 1, 2, 3, 4 }
const i32[] half_open = fixed[0..<2]  // len 2
const i32[] inclusive = fixed[0...2]  // len 3
```

`T[N]` coerces to `T[]` / `const T[]`, and `T[]` coerces to `const T[]` (or decays to `T *` for C APIs). Slices are `{ ptr, len }` and come with bounds-checked `s[i]`, `.len`, `.ptr`, `.sort()`, `.sort_by()`, and `.binary_search()`.

## Strings, Wide Strings, and Interpolation

```nc
const str s = "hello"
const str raw = r"no\nescapes\here"
const str multi = """
    line 1
    line 2
    """
const wstr ws = L"NeoC"
const wchar wc = L'a'

assert(s == "hello")
assert(wc.is_alpha())
assert(wc.to_upper() == L'A')
assert(ws.starts_with(L"Neo"))
```

Inside `println`, `eprintln`, `wprintln`, `fmt_buf`, and `wfmt_buf`, `"${expr}"` / `L"${expr}"` formats at compile time with no heap allocation:

```nc
u8[64] buf
const str msg = fmt_buf(buf, "value=${42}")
println("${msg}")
```

### Unified `str`

I wanted a single UTF-8 string type instead of making you juggle borrowed vs owned types in every signature, so `str` is `{ ptr, len, cap }`:

- Literals, `fmt_buf`, and borrowed slices have `cap == 0` (no allocation, and `free` is a no-op).
- Standalone `"${expr}"`, `push_str`, and `push_char` allocate an owned buffer (`cap > 0`) that auto-frees on scope exit via an implicit `defer`.
- `return s` moves ownership without cloning. `return cond ? self.s : ""` clones `self.s` safely. `str b = a` clones only when `a.cap > 0`. Temporaries free at the end of the statement, and `str *` is never auto-freed.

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

`str` members: `.len`, `.ptr`, `.cstr()`, `.push_str(s)` (`+=`), `.push_char(c)`, `.clear()`, `.free()`, `.to_wstr(wbuf)`. Slicing `s[lo..<hi]` / `s[lo...hi]` gives a borrowed view (`cap == 0`) with bounds checks. If you store an owned `str` inside a plain struct field, you still need to call `.free()` on it yourself (same rule as `map<K, V>`). Standalone wide `L"${expr}"` isn't supported yet; use `wfmt_buf` or `wprintln` for those.

UTF-8 and native `wchar` (`UTF-16` on Win32, `UTF-32` on POSIX) conversions take caller buffers:

```nc
wchar[32] wbuf
u8[32] ubuf
const wstr w = s.to_wstr(wbuf) catch return
const str back = w.to_utf8(ubuf) catch return
```

## Pointers, `nil`, and `??`

Instead of adding optionals on top of C pointers, NeoC sticks to pointers and `nil`:

```nc
i32 fallback = 10
i32 *p = nil
const i32 val = *(p ?? &fallback)  // LHS evaluated once
```

`NULL` and `nullptr` still work as well.

## Function Pointers (`fn<...>Ret`)

```nc
i32 add(i32 a, i32 b) => a + b
i32 apply(fn<i32, i32>i32 op, i32 x, i32 y) => op(x, y)
fn<i32, i32>i32 pick() => add
```

`fn<...>` lowers to a plain C function pointer.
P.S.: I don't plan on implementing closures since they introduce so much complexity and almost force me to implement a GC.

## Structs and Methods

Methods are written as `ReturnType Type.method(...)` with an implicit `self` pointer (inferred `const Type *` when `self` is never modified). To keep member access predictable, it's always `.` on values and `->` on pointers (`self.field` inside methods):

```nc
struct Counter {
    i32 value = 0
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

`packed struct` and `alignas(N)` work on structs and fields.

### Primitive Methods

NeoC primitives (`i8`..`i64`, `isize`, `u8`..`u64`, `usize`, `f32`, `f64`, `bool`, `char`, `wchar`, `str`, `wstr`) allow read-only methods passed by value:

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

Mutating `self`, overriding built-in members, calling `T.method()` statically, or defining methods on classic C types (`int`, `long double`, etc.) are compile errors.

## Enums and Tagged Unions

```nc
enum Color : u8 { Red, Green, Blue }
enum ParseErr : Error { Empty, BadDigit }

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

Duplicate unguarded patterns and duplicate `default` arms are rejected at compile time. Guarded arms can repeat a pattern as long as there's a later fallback.

## Control Flow

### `guard`
The `else` block has to exit the enclosing scope (`return`, `fail`, `break`, `continue`, `exit(...)`, or `todo()`):

```nc
guard (ptr != nil) else { fail EmptyError }
```

### `defer`
Runs LIFO when leaving the enclosing scope. `return expr` evaluates `expr` before running defers:

```nc
defer close_resource()
defer {
    cleanup_step_2()
    cleanup_step_1()
}
```

### `switch`
Block bodies accept both classic ISO C `switch`/`case` and NeoC pattern `switch` (statements and expressions). Expression-body functions (`=> switch (...)`) expect a pattern `switch` since they evaluate to a single expression. Supported patterns: OR (`1 | 2`, `"run" | "build"`), ranges (`10..<20`, `20...30`, `..<0`), `.Variant`, tagged-union bindings, `str`/`wstr` values, and `if` guards:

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

If an expression `switch` doesn't match any arm, it traps at runtime with file/line info.

### `for` and Labels

```nc
for (i32 i in 0..<n) { /* 0 .. n-1 */ }
for (i32 i in 0...n) { /* 0 .. n */ }
for (i32 _ in 0..<n) { /* repeat n times */ }
for (i32 v in slice) { }
for (usize i, i32 v in slice) { }
for (i32 *p in slice) { *p += 1 }
for (str k, i32 v in my_map) { }
for (str _, i32 v in my_map) { }

outer:
for (i32 i in 0..<4) {
    defer outer_cleanup()
    for (i32 j in 0..<4) {
        if (j == 2) continue outer
        if (i == 3) break outer
    }
}
```

## Errors

Rather than union error sets, functions just return `ReturnType!` and can fail with any error enum variant or `EmptyError`:

```nc
enum ParseErr : Error { Empty, BadDigit }

i32! parse_pos(i32 n) {
    guard (n >= 0) else { fail ParseErr.BadDigit }
    if (n == 99) fail EmptyError
    return n
}

void! check(i32 n) {
    const i32 _ = parse_pos(n)?
}
```

`catch` forms:
- `expr catch fallback`
- `expr catch return` / `expr catch return val`
- `expr catch fail OtherErr.Variant`
- `expr catch {}`
- `expr catch { cleanup(); return -1 }`
- `expr catch (Error e) { ... }` (`Error _` and empty `{}` also allowed)
- `expr catch (Error e) switch (e) { ParseErr.Empty => 0, default => -1 }`

`{ ... }` right after `catch` is always parsed as a handler block, so write `catch Type{ ... }` or `catch ({ ... })` if you want a struct literal fallback. Unhandled `ReturnType!` results trap at runtime.

## Default Args, Named Args, and Variadics

```nc
i32 scale_add(i32 base, i32 scale = 2, i32 offset = 1) => base * scale + offset
const i32 r = scale_add(10, .offset = 5, .scale = 3)  // 35

i32 sum_all(i32... xs) {
    i32 total = 0
    for (i32 v in xs) total += v
    return total
}
const i32 s = sum_all(1, 2, 3, 4)  // stack compound literal
```

Defaults and named args also work on generics (for example, `list_new<i32>()` defaults `arena` to `nil`). Native `va_arg(ap, Type)` works for C interop; passing a non-literal `str` directly to `printf`-family or C variadic functions is rejected at compile time (use `println("${s}")` or `%.*s` with `(i32)s.len` and `s.ptr`).

## Generics and `comptime`

Generics are unconstrained AST recipes expanded on demand as `static inline` C code. If a recipe isn't used, nothing gets emitted for it:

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

Helpers: `static_assert(cond, msg)`, `typeof(expr)`, `nameof(expr)`, `typeinfo(T)` (`.name`, `.size`, `.align`, `.kind`), `embed("path")`. Type inference handles `T[N]` to `const T[]`, `map<K, V>`, and `fn<...>` pointers (including passing plain function names like `iter_map(nums, sq)`). `map` and `any` can still be used as method or field names after `.` and `->`.

## Maps (`map<K, V>`)

Open-addressing hash map with 8 inline slots before it hits the heap:

```nc
map<str, i32> scores = { "alice": 10, "bob": 20 }
scores["carol"] = 30
const i32 a = scores["alice"]         // traps if missing
const i32 *maybe = scores.get("dave") // nil if missing
assert(scores.has("bob"))
scores.remove("bob")

map<str, i32> copy = scores           // deep clone
```

Local mutable `map<K, V>` values auto-free via implicit `defer`; `map<K, V> *` is never auto-freed; returning a map moves ownership. Keys are strictly type-checked.

## Includes, `main`, and Tests

- `include "helper"`, `include "helper.nc"`, `include <neo::list>`: NeoC file (included once).
- `include "foo.h"`, `include <zlib.h>`, `include "foo.c"`: C interop and header type ingestion.
- Valid `main` signatures: `i32 main(void)`, `i32 main()`, `i32 main(i32 argc, char **argv)`, `i32 main(const str[] args)`.
- `test` blocks compile to nothing outside `neoc test`:

```nc
test "basic math" {
    assert(2 + 2 == 4)
}
```
