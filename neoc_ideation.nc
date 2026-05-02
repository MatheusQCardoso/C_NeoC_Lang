#!/usr/bin/env neoc
/*
 * NeoC — Modern C Superset Language Visualization
 *
 * CLI commands:
 *   neoc neoc_ideation.nc [args...]     # build into temp dir and run immediately
 *   neoc build neoc_ideation.nc -o app  # generate C11 and compile via cc/clang/gcc
 *   neoc gen neoc_ideation.nc -o out.c  # emit single self-contained C11 file
 *   neoc gen --each neoc_ideation.nc    # emit one .c per .nc (Milestone 2)
 *   neoc test neoc_ideation.nc [-f str] # run `test` blocks (streams timing in s)
 *   neoc help                           # show usage and flags
 *
 * Design pillars:
 *  1. Strict C Superset: All valid ISO C (C11/C23) remains valid syntax with
 *     direct C ABI compatibility and zero hidden GC or runtime overhead.
 *     Uses standard C linkage (`static` = file-private, non-`static` = external)
 *     and headerless `include "file.nc"` (with automatic include-once dedup).
 *  2. On-Demand STD (NO std includes): Every C and NeoC standard library type,
 *     constant, and function (stdio, stdlib, stdint, stdbool, math, string,
 *     stdatomic, errno, time, assert, limits, stdarg, setjmp, signal, complex,
 *     wchar, threads, etc.) is resolved lazily on-demand by the compiler. Only
 *     referenced C STD `#include <...>` headers are emitted into the output C.
 *  3. First-Class `include` Statements: Project `.nc` files and third-party C
 *     headers are included with `include "file.nc"` / `include <lib.h>`.
 *     Legacy `#include` directives remain valid for C compatibility.
 *  4. Optional Semicolons & Cross-Platform Newlines: Single-statement lines may
 *     omit `;` on both Unix (`\n`) and Win32 (`\r\n`). Explicit `;` stays valid
 *     (and is used for multiple statements per line or C 3-clause `for` loops).
 *  5. Explicit Types & Clean C Ergonomics: No weak typing, no implicit type
 *     inference keywords, no bracket annotations, no inline `if` expressions.
 *     `T[]`, `str`, native `wchar`/`wstr`, implicit `T[N]` -> `T[]` slice
 *     coercion, string literal C-pointer coercion, `nil` + pointers + `??`
 *     (no optionals), `ReturnType!` + `EmptyError`, implicit-`self` methods
 *     (`.` on values, `->` on pointers), `tagged union`, pattern `switch`,
 *     `defer { ... }`, `fn<...>`, lazy generics, and `comptime`.
 */

/*
 * Bundled NeoC libraries (post-compiler pure-NeoC layer; zero C STD includes):
 *   include <neo::arena>  // Arena, arena_new
 *   include <neo::list>   // List<T>, list_new, push_back/front, pop_back/front, get, sort/sort_by
 *   include <neo::time>   // time_now_unix, time_mono_sec/ms/us, time_since_sec/ms
 *   include <neo::fs>     // File, FileMode, file_open
 *   include <neo::thread> // Thread, thread_spawn
 *   include <neo::sync>   // Mutex<T>, MutexGuard<T>, mutex_new
 *   include <neo::math>   // MATH_PI, MATH_TAU, math_clamp_f64, math_lerp_f64, Complex
 *   include <neo::vec>    // Vec2, Vec3 vector helpers
 *   include <neo::simd>   // f32x4, portable SIMD helpers
 *
 * Project / third-party files use the same single `include` statement:
 *   include "local_helpers"      // extensionless -> NeoC .nc file
 *   include "local_helpers.nc"   // explicit .nc  -> NeoC .nc file
 *   include <third_party/zlib.h> // .h / .c       -> C header/source
 */

/* 1. Constants, Lazy Generics & Comptime (replacing fragile preprocessor hacks) */
const i32 NC_VERSION = 1
const str NC_CONFIG  = "default"

const bool NC_IS_64BIT  = sizeof(usize) == 8
const str NC_ARCH_LABEL = NC_IS_64BIT ? "64-bit" : "32-bit"

/*
 * Unconstrained lazy generics: recipes expanded on-demand into C only for
 * the concrete types actually called (zero unused instantiations emitted).
 */
T nc_min<T>(T a, T b) => (a < b) ? a : b

/* Compile-time file embedding (like C23 #embed) and assertions replace _Static_assert. */
/* const u8[] logo_bytes = embed("assets/neoc_logo.png") */
static_assert(CHAR_BIT == 8, "expects 8-bit bytes")
static_assert(sizeof(u32) == 4, "u32 must be 4 bytes")

/* No NC_COUNT(a) macro needed: arrays and slices have `.len`. */
/* No NC_LOG do { ... } while (0) macro needed: string interpolation + `eprintln`. */
void nc_log(const str msg)
{
    eprintln("log: ${msg}")
}

/* Classic C preprocessor directives remain valid when you genuinely need them. */
#define NC_LEGACY_FLAG 1
#if defined(NC_LEGACY_FLAG)
const bool NC_HAS_LEGACY_FLAG = true
#else
const bool NC_HAS_LEGACY_FLAG = false
#endif

/* 2. Fundamental Types, Literals, Qualifiers & Declarations */
/*
 * Every declaration carries an explicit C-style type.
 * File-scope and local variables are zero-initialized by default.
 * Opt out explicitly with `= uninit` when writing performance-critical buffers.
 */
i8  s8_val
u8  u8_val
i16 s16_val
u16 u16_val
i32 s32_val
u32 u32_val
i64 s64_val
u64 u64_val
isize diff_val
usize size_val
f32 f32_val
f64 f64_val
bool flag
wchar wch_val /* built-in native wide character (C wchar_t ABI-compatible) */

/* Modern literals with digit separators, binary, hex floats, raw & wide strings. */
const i32 million      = 1_000_000
const u8  mask         = 0b1010_0101_u8
const u32 color_hex    = 0xFF_80_00_u32
const f64 hex_float    = 0x1.8p1
const wchar wide_ch    = L'Ω'
const str raw_path     = r"C:\Users\dev\neoc\notes.txt"
const wstr wide_banner = L"NeoC native wide string"
const str banner       = """
    NeoC keeps C's mental model,
    without C's footguns or boilerplate.
    """

/* Qualifiers and explicit linkage */
const i32 answer = 42
volatile sig_atomic_t signal_flag
i32 *restrict restricted_ptr
u8 scratch_byte = uninit

/* Standard C linkage: `static` is file-private, non-`static` has external linkage. */
static i32 internal_counter = 1
i32 external_value = 2

/* 3. Operators & Expressions */
i32 operators_demo(i32 a, i32 b)
{
    i32 r = 0
    r = a + b
    r = a - b
    r = a * b
    if (b != 0) {
        r += a / b
        r += a % b
    }

    /* Explicit wrapping and saturating integer arithmetic */
    const i32 wrap_sum = a +% b
    const i32 sat_sum  = a +| b
    r += wrap_sum - sat_sum

    /* Bitwise, shifts, comparisons, and closed range membership (`lower...upper`) */
    r = +r; r = -r; r = !r; r = ~r /* `;` separates multiple statements on one line */
    ++r
    r--
    r += (a << 1) + (b >> 1)
    r += (a & b) + (a | b) + (a ^ b)
    if (a in 0...10) r += 1

    /* Ternary operator and null-coalescing on pointers with `nil` */
    const i32 chosen = (a > b) ? a : b
    i32 fallback_bonus = 0
    const i32 *maybe_bonus = nil
    r += chosen + *(maybe_bonus ?? &fallback_bonus)

    /* Explicit casts: C-style `(Type)expr`, `as`, and `bitcast<T>` all work. */
    const f64 as_f64 = r as f64
    const i32 c_cast = (i32)as_f64
    const u32 bits   = bitcast<u32>(r)
    r += c_cast - (bits as i32)

    r += (sizeof(r) + alignof(max_align_t)) as i32
    return r
}

/* 4. Arrays, Slices, Strings & Pointers */
const i32[5] fixed_array = {1, 2, 3, 4, 5}
i32[8] zero_array /* guaranteed zero-initialized */
i32[8] sparse_array = { [2] = 10, [5] = 20 } /* array designated initializers */
const i32[2][3] matrix = {
    {1, 2, 3},
    {4, 5, 6},
}
const str[3] words = {"one", "two", "three"}

void write_out(i32 **target, i32 *value)
{
    guard (target != nil) else { return }
    *target = value
}

i32 pointer_and_slice_demo()
{
    i32[4] a = {10, 20, 30, 40}

    /* Fixed arrays T[N] coerce directly to T[] slices (preserving .len). */
    i32[] whole = a
    i32[] mid   = a[1..<3] /* elements at indices 1, 2 */
    mid[0] = 25

    /* Closed slice range `lower...upper` includes the upper index. */
    const i32[] tail_pair = a[1...3] /* elements at indices 1, 2, 3 */

    /* Mutate via pointer-to-element or C pointer arithmetic. */
    i32 *p = a.ptr
    const i32 *p_to_const = a.ptr
    i32 *const const_p = a.ptr
    const ptrdiff_t delta = &a[3] - &a[0]

    /* `nil` is the unified absent/null pointer constant (`NULL`/`nullptr` stay valid). */
    i32 *selected = nil
    write_out(&selected, p)

    /* Lift a raw C pointer + length back into a checked slice. */
    const i32[] lifted = p_to_const[0..<a.len]

    /* `str` is a UTF-8 slice `{ const u8 *ptr; usize len; }` with O(1) .len and `==`. */
    const str hello = "hello"
    const str world = "world"
    u8[64] buf
    const str greeting = fmt_buf(buf, "${hello} ${world}")
    const bool same = (greeting == "hello world")

    /*
     * Built-in native `wchar` and `wstr` (`{ const wchar *ptr; usize len; }`).
     * `L"..."` and `L'...'` remain native literals with O(1) .len, `==`,
     * character helpers, interpolation formatting, and UTF-8 conversion built in.
     */
    const wstr wide = L"wide"
    wchar[64] wbuf
    const wstr wgreeting = wfmt_buf(wbuf, L"hello ${wide}")
    const bool wsame = (wgreeting == L"hello wide") && wgreeting.starts_with(L"hello")

    usize alpha_count = 0
    for (wchar wc in wgreeting) {
        if (wc.is_alpha()) alpha_count += 1
    }
    const wchar upper_ch = wide_ch.to_upper()
    (void)upper_ch

    /* Built-in UTF-8 <-> `wstr` conversion (passing fixed arrays directly as slices). */
    u8[64] utf8_buf
    const str utf8_view = wgreeting.to_utf8(utf8_buf) catch ""
    wchar[64] roundtrip_buf
    const wstr wide_roundtrip = greeting.to_wstr(roundtrip_buf) catch L""

    /* String literals (`"..."` / `L"..."`) coerce implicitly to C pointers for C APIs. */
    const usize wide_len = wcslen(L"wide")

    i32 total = whole[0] + mid[0] + tail_pair[2] + const_p[0] + lifted[2]
    total += (delta + greeting.len + wide.len + wide_len + alpha_count) as i32
    total += (utf8_view.len + wide_roundtrip.len) as i32
    total += (selected != nil) ? *selected : 0
    total += same ? 1 : 0
    total += wsame ? 1 : 0
    return total
}

/* 5. Structs, Tagged Unions, Enums, Methods, Bit-Fields & Opaque Types */
/* No `typedef struct Foo { ... } Foo;` boilerplate needed. */
enum Color : u8 {
    Red,
    Green = 4,
    Blue,
}

/* Implicit member syntax: `.Red`/`.Green`/`.Blue` infer `Color` from context. */
void log_painted(const str message, Color c)
{
    const str code = switch (c) {
        .Red   => "\x1b[31m",
        .Green => "\x1b[32m",
        .Blue  => "\x1b[34m",
    }
    println("${code}${message}\x1b[0m")
}

struct Point {
    f64 x = 0.0
    f64 y = 0.0
}

struct Rectangle {
    Point origin
    f64 width  = 1.0
    f64 height = 1.0
}

/*
 * Methods receive implicit `self` (const-ness inferred from the body).
 * Strict C access rules: `.` on values, `->` on pointers for fields and methods.
 */
f64 Rectangle.area() => self.width * self.height

void Rectangle.scale(f64 factor)
{
    self.width *= factor
    self.height *= factor
}

/* Raw C untagged union stays valid for bit-level layouts and ABI interop. */
union Number {
    i32 integer
    f32 real
    u8[sizeof(f32)] bytes
}

/* Tagged union adds type-safe sum types with zero-boilerplate pattern switching. */
tagged union Value {
    None,
    Int(i64),
    Float(f64),
    Text(str),
}

packed struct Flags {
    u8 readable:1
    u8 writable:1
    u8 executable:1
    u8 reserved:5
}

struct Node {
    i32 value
    Node *next
}

struct ByteBuffer {
    usize length
    u8[] data /* or C flexible array member `u8 data[];` */
}

/* Opaque struct pattern for clean API boundaries */
struct Handle

i32 aggregate_demo()
{
    /* Struct literals: C `{ ... }`, designated `{ .x = ... }`, and `Type{ ... }` all work. */
    const Point p     = { 3.0, 4.0 }
    const Rectangle r = Rectangle{ .origin = p, .width = 8.0, .height = 6.0 }
    const Number n    = Number{ .integer = 123 }
    const Flags flags = Flags{ .readable = 1, .writable = 1 }
    /* Target-typed `.Variant` omits repeating the type name (explicit `Color.Green` stays valid). */
    const Color color = .Green
    const Value val   = .Int(42)
    const bool is_green = (color == .Green)
    log_painted("aggregate ready", .Red)

    /* Compound literal & explicit field bindings */
    const Point tmp  = Point{ 7.0, 9.0 }
    const f64 width  = r.width
    const f64 height = r.height

    const i32 v_num = switch (val) {
        .None         => 0,
        .Int(i64 x)   => x as i32,
        .Float(f64 x) => x as i32,
        .Text(str s)  => s.len as i32,
    }

    /* Strict `.` on values and `->` on pointers for both fields and methods */
    Rectangle mutable_r = r
    Rectangle *rp = &mutable_r
    rp->scale(2.0)
    const f64 scaled = rp->area()

    return (r.area() + scaled + width + height + tmp.x) as i32
         + n.integer + flags.readable + (color as i32) + v_num + (is_green ? 1 : 0)
}

/* 6. Functions, Order-Independence, Callbacks, Variadics & Generics */
/* Order-independent declarations: compiler auto-emits C forward prototypes per file. */
u64 factorial(u32 n) => (n < 2) ? 1 : (n as u64) * factorial(n - 1)

/* Multi-value returns use plain structs (avoids colliding with C's comma operator). */
struct DivMod {
    i32 q
    i32 r
}

DivMod divmod(i32 a, i32 b) => { a / b, a % b }

/* Default parameters are optional at call sites; C-style designated named args work. */
i32 scale_and_add(i32 value, i32 factor = 2, i32 offset = 0) => value * factor + offset

/*
 * First-class function pointer types (no closures/anonymous functions):
 *   fn<>                   -> void function taking no arguments
 *   fn<Arg1, ArgN>         -> void function taking arguments
 *   fn<Arg1, ArgN>RetType  -> non-void function taking arguments
 * Holds a pure 1-pointer reference to an existing named function or method.
 */
typedef fn<i32, i32>i32 BinaryOp

i32 increment(i32 x) => x + 1

void run_hook(fn<> hook)
{
    if (hook != nil) hook()
}

void invoke_logger(fn<const str> sink, const str msg)
{
    if (sink != nil) sink(msg)
}

void apply(i32[] values, fn<i32>i32 transform)
{
    for (i32 *v in values) {
        *v = transform(*v)
    }
}

/*
 * Typed slice variadics replace C `va_list`: `nums` is a real `const i32[]`
 * slice backed by a stack array with exact `.len` and free indexing/looping.
 */
i32 sum_variadic(const i32... nums)
{
    i32 total = 0
    if (nums.len == 0) return 0
    for (i32 n in nums) total += n
    return total
}

/* Unconstrained lazy generic function (explicit `<i32>` optional when inferable). */
T square<T>(T x) => x * x

i32 calculate(BinaryOp op, i32 a, i32 b) => op(a, b)
i32 add(i32 a, i32 b) => a + b

void panic(const str message)
{
    eprintln("fatal: ${message}")
    exit(EXIT_FAILURE)
}

void unimplemented_feature()
{
    /* Built-in trap with file & line; use standard C `exit(code)` for explicit exits. */
    todo()
}

/* 7. Control Flow & Unified `switch` */
void trace_cleanup(bool *done)
{
    if (done != nil) *done = true
}

i32 control_flow_demo(i32 input)
{
    /* Classic C statement `switch` with `case`/`break` remains 100% valid. */
    i32 bias = 0
    switch (input) {
        case 0: bias = 1; break
        case 1: case 2: bias = 2; break
        default: bias = 0; break
    }

    /*
     * Expression/pattern `switch` uses `=>` arms (no fallthrough) and
     * unifies value, range (`..<0`), OR (`1 | 2`), guard, and tagged-union switching.
     * Arms are NOT required to be exhaustive: unmatched statement `switch` does
     * nothing; unmatched expression `switch` without `default` traps at runtime.
     */
    i32 total = bias + switch (input) {
        ..<0             => -input,
        0                => 10,
        1 | 2            => input + 2,
        i32 x if x < 100 => x + 3,
        default          => 100,
    }

    /* Pointers + `nil` replace optionals cleanly */
    i32 extra_val = 5
    const i32 *maybe_extra = &extra_val
    if (maybe_extra != nil) {
        total += *maybe_extra
    }

    /* Explicitly typed range & indexed slice loops */
    for (i32 k in 0..<3) total += k
    const i32[4] items = {1, 2, 3, 4}
    for (usize idx, i32 item in items) {
        if (idx == 1) continue
        total += item
    }

    /* Labeled break replaces nested flag variables or cleanup gotos. */
    outer: for (i32 row in 0..<3) {
        for (i32 col in 0..<3) {
            if (row == 1 && col == 2) break outer
            total += row + col
        }
    }

    /*
     * Scoped `defer { ... }` runs deterministically at scope exit (LIFO),
     * replacing `goto cleanup:`. Single-statement `defer stmt` is also allowed.
     */
    bool cleaned = false
    defer {
        trace_cleanup(&cleaned)
    }

    if (total < 0) return total
    return total
}

/* 8. Memory Management, `defer`, Arenas & Dynamic Containers */
i32 memory_demo()
{
    /* Typed `calloc<T>` (zeroed, or filled with 2nd arg) and `malloc<T>` (uninit). */
    /* Plain C `free(ptr)` handles any pointer type; raw C malloc/calloc stay valid. */
    i32 *single = calloc<i32>(1) catch return -1
    defer free(single)
    single[0] = 42

    i32 *raw = malloc<i32>(2) catch return -1
    defer free(raw)
    raw[0] = 1
    raw[1] = 2

    i32 *filled = calloc<i32>(2, 10) catch return -1
    defer free(filled)

    /* Scoped `defer { ... }` block handles multi-step teardown cleanly. */
    Arena arena = arena_new(4096) catch return -1
    defer {
        arena.deinit()
    }

    /* Dynamic contiguous list from `include <neo::list>` (no operator overloading; use `.get()`). */
    List<i32> list = list_new<i32>(&arena)
    for (i32 k in 0..<8) {
        list.push_back(k) catch return -1
    }
    list.push_front(-1) catch return -1
    const i32 popped = list.pop_front()
    const i32 list_val = list.get(7) + popped

    /*
     * Native `map<K, V>`: strict key subscripting, typed iteration.
     * Local mutable map values auto-free at scope exit via implicit `defer`
     * (`map *` pointers are never auto-freed; `const map` literals are static).
     * Value assignment `b = a` performs an implicit deep clone.
     */
    map<str, i32> scores = { "alice": 10, "bob": 20 }
    scores["charlie"] = 30
    map<str, i32> scores_copy = scores /* independent deep copy */
    const i32 alice = scores_copy["alice"] /* traps at runtime if key missing */
    i32 fallback = 0
    const i32 maybe = *(scores.get("dave") ?? &fallback)
    i32 map_sum = alice + maybe
    for (const str k, i32 *v in scores) {
        (void)k
        *v += 1
        map_sum += *v
    }

    return single[0] + raw[0] + filled[1] + list_val + map_sum
}

/* 9. Scope, Linkage, Thread-Local Storage & C Interop */
thread_local u32 thread_local_counter

void storage_demo()
{
    static i32 persistent_local = 0
    persistent_local += 1
    internal_counter += persistent_local + external_value
}

/*
 * No `extern "C"` wrapper needed: NeoC shares C's ABI and linkage directly.
 * Standard C `extern` declarations remain valid when needed.
 */
i32 external_c_hook(i32 code)

/* 10. Atomics, Compile-Time Reflection, Assertions & Alignment */
/* C11 `_Atomic` works natively on-demand; NeoC `atomic<T>` lives in `include <neo::sync>`. */
_Atomic u32 atomic_counter

alignas(16) struct Aligned {
    u8[16] bytes
}

/* Replaces C11 `_Generic` macro chains with readable compile-time `switch`. */
comptime str friendly_type_name<T>() => comptime switch (T) {
    i32     => "int32",
    i64     => "int64",
    f32     => "float32",
    f64     => "float64",
    default => typeinfo(T).name,
}

i32 reflection_and_atomic_demo()
{
    const u32 prev = atomic_fetch_add(&atomic_counter, 1)
    thread_local_counter += 1

    const i32 value = 12
    const str type_name = friendly_type_name<typeof(value)>()
    const Aligned data = Aligned{}

    assert(value == 12)
    return (prev + thread_local_counter) as i32
         + (type_name.len as i32)
         + (data.bytes[0] as i32)
}

/* 11. Open Error Handling (replacing errno globals & setjmp/longjmp) */
error ParseError {
    Empty,
    InvalidSyntax,
    OutOfRange,
}

/*
 * `ReturnType!` can fail with ANY error enum value (explicitly qualified)
 * or the built-in `EmptyError` constant when no specific error is needed.
 */
i64! parse_i64(const str input)
{
    guard (input.len > 0) else { fail ParseError.Empty }

    /* On-demand C interop still works: wrap errno + strtol safely. */
    errno = 0
    u8[64] cbuf
    const char *cstr = to_cstr(cbuf, input) catch fail ParseError.OutOfRange
    char *end = nil
    const long val = strtol(cstr, &end, 10)
    guard (errno != ERANGE) else { fail ParseError.OutOfRange }
    guard (end != nil && *end == '\0') else { fail ParseError.InvalidSyntax }
    return val as i64
}

i32! require_positive(i32 n)
{
    guard (n > 0) else { fail EmptyError }
    return n
}

i64! double_parsed(const str text)
{
    /* `?` propagates any error to the caller cleanly. */
    const i64 n = parse_i64(text)?
    return n * 2
}

i32 error_demo()
{
    const i64 ok = double_parsed("123") catch (Error err) switch (err) {
        ParseError.Empty         => 0,
        ParseError.InvalidSyntax => -1,
        ParseError.OutOfRange    => -2,
        default                  => -3,
    }
    /* Unhandled `ReturnType!` is allowed and auto-traps on failure (use `catch {}` to ignore). */
    const i32 pos = require_positive(5)
    return (ok as i32) + pos
}

/* 12. On-Demand Standard Library: I/O, Files, Sorting, Math & Time */
i32! write_greeting(const str path)
{
    File file = file_open(path, .write)?
    defer {
        file.flush()
        file.close()
    }
    file.write_all("hi from NeoC\n")?
    return 0
}

static bool cmp_desc(i32 a, i32 b) => a > b

i32 library_demo()
{
    const i32 answer_val = 42
    u8[32] buf
    const str text = fmt_buf(buf, "value=${answer_val}")
    println("${text}")
    const wstr ok_w = L"ok"
    wprintln(L"wide=${ok_w}")

    /* Native array/slice sorting (`sort` and `sort_by`) — zero include needed. */
    i32[4] values = {4, 1, 3, 2}
    values.sort()
    values.sort_by(cmp_desc)
    values.sort()
    i32 fallback = 0
    const i32 *found = values.binary_search(3)
    const i32 found_val = *(found ?? &fallback)

    /* On-demand math and time (zero #include <math.h> / <time.h>) */
    const f64 math_sum = sqrt(81.0) + sin(0.5) + cos(0.5) + pow(2.0, 3.0)
    const f64 now_sec = time_mono_sec()
    const i64 epoch = time_now_unix()
    (void)now_sec
    (void)epoch

    /* File I/O helper left opt-in just like the original playground. */
    /* write_greeting("example.txt") catch {} */

    return found_val + (math_sum as i32)
}

/* 13. Safe Stack Buffers, Complex/SIMD, Concurrency & Raw C11 Interop */
i32 bounded_stack_buffer_demo(usize n)
{
    /* Safer than unbounded C99 VLAs: explicit upper bound with arena fallback. */
    if (n == 0 || n > 128) return 0
    i32[128] stack_buf = uninit
    i32[] slice = stack_buf[0..<n]
    for (usize k, i32 *slot in slice) {
        *slot = k as i32
    }
    return slice[n - 1]
}

f64 complex_and_simd_demo()
{
    /* C11 `double complex` works natively on-demand; `complex<T>` / `f32x4` live in `neo::math` / `neo::simd`. */
    const double complex z = 1.0 + 2.0 * I
    return creal(z) + cimag(z)
}

static void bump_shared(Mutex<i32> *m)
{
    MutexGuard<i32> guard = m->lock()
    defer {
        guard.unlock()
    }
    *guard.value += 5
}

i32 concurrency_demo()
{
    Mutex<i32> shared = mutex_new<i32>(10)
    /* `fn<...>` holds pointers to named functions/methods; pass context explicitly. */
    const Thread worker = thread_spawn(bump_shared, &shared) catch return -1
    worker.join()

    MutexGuard<i32> guard = shared.lock()
    defer {
        guard.unlock()
    }
    return *guard.value
}

/*
 * Strict C Superset proof: untouched C11 code (with semicolons!) compiles
 * verbatim in the same file — still with ZERO `#include <stdio.h>` / `<stdlib.h>`.
 */
static int cmp_ints_c(const void *a, const void *b)
{
    int x = *(const int *)a;
    int y = *(const int *)b;
    return (x > y) - (x < y);
}

static int legacy_c_interop_demo(void)
{
    size_t n = 4;
    int *items = (int *)malloc(n * sizeof(*items));
    if (!items) return -1;
    items[0] = 4; items[1] = 1; items[2] = 3; items[3] = 2;
    qsort(items, n, sizeof(items[0]), cmp_ints_c);
    int out = items[3];
    free(items);
    return out;
}

static void noop_hook() {}
static void noop_log(const str s) { (void)s }

/*
 * Built-in unit tests: stripped completely in `neoc build`/`neoc gen`.
 * Run with `neoc test neoc_ideation.nc [-f filter] [--exact]` (streams timings in s).
 */
test "divmod basic" {
    const DivMod dm = divmod(17, 5)
    assert(dm.q == 3 && dm.r == 2)
}

test "parse_i64 valid and error" {
    assert(parse_i64("42") == 42)
    const i64 bad = parse_i64("abc") catch -1
    assert(bad == -1)
}

/*
 * All standard entrypoints are valid:
 *   i32 main(const str[] args), i32 main(i32 argc, char **argv), i32 main(), i32 main(void)
 */
i32 main(const str[] args)
{
    i32 result = 0
    result += operators_demo(7, 3) + pointer_and_slice_demo() + aggregate_demo()
    result += add(2, 3) + (factorial(5) as i32) + calculate(add, 4, 5)

    const DivMod dm = divmod(17, 5)
    result += dm.q + dm.r + scale_and_add(4, .offset = 3)
    result += nc_min(10, 20) + square<i32>(6) + sum_variadic(1, 2, 3)

    result += control_flow_demo(4) + memory_demo() + reflection_and_atomic_demo()
    result += error_demo() + library_demo() + bounded_stack_buffer_demo(4)
    result += (complex_and_simd_demo() as i32) + concurrency_demo()
    result += legacy_c_interop_demo()

    i32[3] callback_values = {1, 2, 3}
    apply(callback_values, increment)
    result += callback_values[0]

    /* Methods can also be referenced directly as `fn<...>` pointers. */
    const fn<const Rectangle *>f64 area_fn = Rectangle.area
    (void)area_fn

    run_hook(noop_hook)
    invoke_logger(noop_log, "ready")
    storage_demo()

    /* Touch representative metadata & declarations */
    (void)NC_VERSION; (void)NC_CONFIG; (void)NC_ARCH_LABEL; (void)NC_HAS_LEGACY_FLAG
    (void)million; (void)mask; (void)color_hex; (void)hex_float; (void)raw_path; (void)banner
    (void)answer; (void)signal_flag; (void)restricted_ptr; (void)scratch_byte
    (void)s8_val; (void)u8_val; (void)s16_val; (void)u16_val
    (void)s32_val; (void)u32_val; (void)s64_val; (void)u64_val
    (void)diff_val; (void)size_val; (void)f32_val; (void)f64_val; (void)flag; (void)wch_val
    (void)wide_ch; (void)wide_banner
    (void)fixed_array; (void)zero_array; (void)sparse_array; (void)matrix; (void)words
    (void)args.len; (void)nameof(result)

    println("NeoC result (${NC_ARCH_LABEL}): ${result}")
    return EXIT_SUCCESS
}

/*
 * NeoC compiler & language contract summary:
 * - Zero STD includes: compiler lazily imports only referenced C/NeoC STD
 *   symbols into the emitted C11 file (faster compiles, zero header bloat).
 * - Single unified `include` statement: `include "foo"` / `include "foo.nc"` /
 *   `include <neo::list>` = NeoC (include-once); `.h` / `.c` = C header/source.
 * - Optional semicolons: `\n` / `\r\n` or `;` terminates statements cleanly.
 * - Strict C11/C23 superset: existing C code compiles unmodified and shares the
 *   exact same ABI, calling conventions, struct layout, and linker model.
 * - Explicit static typing everywhere: C-style `Type name = value` for all
 *   variables and `for` loop headers; no weak typing or implicit declarations.
 * - Unified `switch`: classic C `case`/`break` and `=>` pattern arms (non-exhaustive;
 *   unmatched expression `switch` without `default` traps at runtime).
 * - Implicit member syntax: target-typed `.Variant` for enums and tagged unions
 *   (arguments, declarations, comparisons, `switch`).
 * - String interpolation: `"value=${x}"` / `L"wide=${w}"` desugared at compile
 *   time in `println`/`eprintln`/`wprintln`/`fmt_buf`/`wfmt_buf` (C `printf` stays valid).
 * - Open error returns (`ReturnType!`): fail with `ErrorEnum.Variant` or built-in
 *   `EmptyError`, propagate with `?`, handle with `catch (Error err)`, discard
 *   with `catch {}`; unhandled failures auto-trap with error name and file/line.
 * - Typed allocation: `malloc<T>(n)` (uninit), `calloc<T>(n[, init])` (zero/filled),
 *   and plain C `free(ptr)` (raw C `malloc`/`calloc` remain untouched).
 * - Unified `nil` + pointers + `??` (no optionals; `NULL`/`nullptr` stay valid).
 * - Implicit-`self` instance methods (const-ness inferred from body); `.` on values
 *   and `->` on pointers. No static `Type.method()` calls — use plain functions.
 * - Range syntax: `lower...upper` (closed) and `lower..<upper` (half-open).
 * - Implicit slice coercion: fixed arrays `T[N]` pass directly as `T[]` slices.
 * - String literal coercion: `"..."` / `L"..."` coerce to C pointers for C APIs.
 * - Native wide text: built-in `wchar`/`wstr` (`L"..."`) with UTF-8 conversion
 *   and character/string utilities alongside UTF-8 `str`.
 * - Guard statements: `guard (cond) else { ... }` keeps happy paths flat.
 * - Built-in tests: `test "name" { ... }` (0 bytes in builds; `neoc test` runs
 *   files/dirs/filters and streams pretty-printed results with elapsed seconds).
 * - Compile-time embed & stub: `embed("path")` returns a static `const u8[]`;
 *   `todo()` traps with file/line (keep C `exit(code)` for explicit exits).
 * - Scoped `defer { ... }` blocks (plus optional single-statement `defer stmt`).
 * - First-class function pointer types (`fn<>`, `fn<Args>`, `fn<Args>ReturnType`)
 *   holding pointers to named functions/methods (no closures).
 * - Native maps (`map<KeyType, ValueType>`): lazy C hash table, strict-key
 *   `m[key]` subscripting (traps if missing on read), `.get()` returning `V *`/`nil`,
 *   typed `for (K k, V v in m)` iteration, implicit deep clone on `b = a`, and
 *   auto-free on scope exit for local values (`map *` pointers never auto-freed;
 *   `const map` literals live in static memory).
 * - Native sorting on arrays/slices: `sort()` and `sort_by(cmp)` built in.
 * - Bundled NeoC libraries (post-compiler pure NeoC): `include <neo::arena>`,
 *   `<neo::list>`, `<neo::time>`, `<neo::fs>`, `<neo::thread>`, `<neo::sync>`,
 *   `<neo::math>`, `<neo::vec>`, `<neo::simd>`.
 * - No operator overloading on structs; no tuple returns (use plain structs).
 * - Casts: C-style `(Type)expr`, `as`, and `bitcast<T>` all remain valid.
 * - Zero NeoC function modifiers (no `inline`/`noreturn`); keep `packed`, `alignas(N)`,
 *   `thread_local`, `tagged`.
 * - Implicit C-compatible primitive conversions (`str`/`wstr` stay strictly typed).
 * - Standard C linkage (`static`/external); no module or `extern "C"` needed.
 * - Consistent build semantics: same optimizations/behavior across user-defined flags
 *   (e.g., `-DDEBUG=1`); C STD `#include`s emitted strictly on-demand.
 * - Typed slice variadics (`Type... name`): backed by stack slices with `.len`
 *   and free indexing/looping, replacing C `va_list`.
 * - Zero-cost metaprogramming: `comptime`, `typeinfo(T)`, and unconstrained lazy
 *   on-demand generics (recipes emitted into C only for concrete types actually
 *   used) replace brittle preprocessor macro tricks and `_Generic` boilerplate.
 */
