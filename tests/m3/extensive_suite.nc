/* Extensive NeoC v1.0 specification compliance & stress test suite */

include <neo::arena>
include <neo::list>
include <neo::time>
include <neo::fs>
include <neo::thread>
include <neo::sync>
include <neo::math>
include <neo::vec>
include <neo::simd>

#define EXT_FLAG 1
#if defined(EXT_FLAG)
const bool EXT_HAS_FLAG = true
#else
const bool EXT_HAS_FLAG = false
#endif

static_assert(sizeof(i64) == 8, "i64 must be 8 bytes")

/* Classic C11 types, union, bitfields, fn pointer typedef */
typedef int (*CBinOp)(int, int);

struct CPoint {
    int x
    int y
}

union CWord {
    u32 raw
    u8[4] bytes
}

struct CBits {
    u32 lo : 4
    u32 hi : 4
}

packed struct PackedHdr {
    u8 tag
    u32 val
}

alignas(16) struct Align16 {
    u8[16] buf
}

/* Enums, errors, tagged union */
enum Kind : u8 { Alpha = 1, Beta = 2, Gamma = 3 }
enum ExtErr : Error { Bad, NotFound, Overflow }

tagged union Event {
    Quit,
    Move(CPoint),
    Score(i32),
}

/* Struct with field defaults and methods */
struct Acc {
    i32 total = 10
    i32 bonus = 5
}

i32 Acc.sum() => self.total + self.bonus
void Acc.add(i32 n) {
    self.total += n
}

/* Generic struct, generic methods, lazy generic fn, unused dead recipe */
struct Pair<T> {
    T a
    T b
}

T Pair<T>.first() => self.a
void Pair<T>.swap() {
    T tmp = self.a
    self.a = self.b
    self.b = tmp
}

T ext_max<T>(T x, T y) => x > y ? x : y

T dead_generic<T>(T x) {
    return x
}

usize kind_width<T>() {
    return comptime switch (T) {
        u8 => 1,
        i32 | f32 => 4,
        default => sizeof(T),
    }
}

/* C callback */
static int c_add(int a, int b) {
    return a + b
}

static i32 apply_fn(fn<i32, i32>i32 f, i32 x, i32 y) {
    return f(x, y)
}

static fn<i32, i32>i32 get_op() => c_add

/* Default & named args */
static i32 compute_cfg(i32 base, i32 scale = 2, i32 offset = 1) {
    return base * scale + offset
}

/* Typed slice variadics */
static i32 sum_var(i32... xs) {
    i32 total = 0
    for (i32 v in xs) {
        total += v
    }
    return total
}

/* Error handling helpers */
static i32! may_fail(i32 x) {
    guard (x >= 0) else { fail ExtErr.Bad }
    if (x == 99) fail EmptyError
    return x * 3
}

static void! check_pos(i32 x) {
    guard (x > 0) else { fail ExtErr.NotFound }
}

static i32 defer_return_order(i32 *log) {
    *log = 1
    defer { *log = *log * 10 + 2 }
    defer *log = *log * 10 + 3
    return *log
}

static i32! defer_on_propagate(i32 *log, i32 x) {
    defer *log += 100
    defer *log += 10
    const i32 v = may_fail(x)?
    return v
}

static i32 side_effect_count = 0
static i32 get_bound() {
    side_effect_count += 1
    return 4
}

static i32 *get_ptr_once(i32 *p) {
    side_effect_count += 1
    return p
}

static bool cmp_desc(i32 a, i32 b) {
    return a > b
}

/* Return-move map helper */
static map<str, i32> make_map() {
    map<str, i32> m = { "one": 1, "two": 2 }
    m["three"] = 3
    return m
}

static void test_c11_superset() {
    assert(EXT_HAS_FLAG)
    int ci = 7
    unsigned long long ull = 42ULL
    volatile int vi = 3
    assert(ci + (int)ull + vi == 52)

    double complex z1 = 1.0
    double complex z2 = 2.0
    double complex z3 = z1 + z2
    assert((double)z3 == 3.0)

    CWord w
    w.raw = 0x11223344u
    assert(w.bytes[0] == 0x44 || w.bytes[0] == 0x11)

    CBits cb
    cb.lo = 5
    cb.hi = 9
    assert(cb.lo == 5 && cb.hi == 9)

    CBinOp op = c_add
    assert(op(4, 5) == 9)

    CPoint cp = (CPoint){ 3, 4 }
    assert(cp.x == 3 && cp.y == 4)

    int g = 0
    do {
        g += 1
    } while (g < 3)
    assert(g == 3)

    int sw_acc = 0
    switch (2) {
        case 1:
            sw_acc += 100
            break
        case 2:
            sw_acc += 20
        case 3:
            sw_acc += 3
            break
        default:
            sw_acc = -1
    }
    assert(sw_acc == 23)

    int jumped = 0
    goto skip_assign
    jumped = 99
skip_assign:
    assert(jumped == 0)

    int *np = NULL
    assert(np == nil)

    i32 x = 1
    i32 *xp = &x
    *xp = 99
    assert(x == 99)

    i32 uninit_v = uninit
    uninit_v = 123
    assert(uninit_v == 123)

    i32 zero_v
    assert(zero_v == 0)

    i32 total = 0
    for (int i = 0; i < 4; ++i)
    {
        total += i
    }
    assert(total == 6)

    const i32 ml =
        10
        + 20
        + 30
    assert(ml == 60)

    assert(sizeof(PackedHdr) == 5)
    assert(_Alignof(Align16) >= 16)
}

static void test_strings_and_wide() {
    const str s1 = "hello"
    const str s2 = "hello"
    const str s3 = "world"
    assert(s1 == s2 && s1 != s3)
    assert(s1.len == 5)

    const str raw = r"a\nb"
    assert(raw.len == 4)

    const str multi = """
        row1
        row2
        """
    assert(multi.len == 9)

    u8[64] fbuf
    const str formatted = fmt_buf(fbuf, "n=${42} \${esc}")
    assert(formatted == "n=42 \${esc}")

    u8[32] cbuf
    const char *cs = to_cstr(cbuf, "neo") catch return
    assert(strcmp(cs, "neo") == 0)

    const wchar wc = L'a'
    assert(wc.is_alpha())
    assert(wc.to_upper() == L'A')

    const wstr ws = L"NeoC"
    assert(ws.starts_with(L"Neo"))
    assert(ws.len == 4)

    wchar[32] wbuf
    const wstr wf = wfmt_buf(wbuf, L"v=${7}")
    assert(wf.starts_with(L"v=7"))

    /* Round-trip ASCII + multibyte UTF-8 (e-acute + euro) */
    const str utf8_src = "a\xc3\xa9\xe2\x82\xac"
    wchar[16] tmp_w
    const wstr rt_w = utf8_src.to_wstr(tmp_w) catch return
    assert(rt_w.len == 3)
    u8[16] tmp_u
    const str rt_u = rt_w.to_utf8(tmp_u) catch return
    assert(rt_u == utf8_src)
}

static i32 helper_catch_ret(i32 x) {
    const i32 v = may_fail(x) catch return -1
    return v
}

static i32! helper_catch_fail(i32 x) {
    const i32 v = may_fail(x) catch fail ExtErr.Overflow
    return v
}

static void test_errors_defer_loops() {
    assert((may_fail(4) catch 0) == 12)
    assert((may_fail(-1) catch 77) == 77)
    assert(helper_catch_ret(-5) == -1)
    assert(helper_catch_ret(3) == 9)

    i32! cf = helper_catch_fail(-2)
    i32 cf_code = cf catch (Error e) switch (e) {
        ExtErr.Overflow => 55,
        default => 0,
    }
    assert(cf_code == 55)

    may_fail(-1) catch {}
    i32 caught_empty = may_fail(99) catch (Error e) switch (e) {
        EmptyError => 88,
        default => 0,
    }
    assert(caught_empty == 88)

    i32 vp = 0
    check_pos(1) catch (Error e) { vp = 1 }
    check_pos(0) catch (Error e) { vp = 2 }
    assert(vp == 2)

    i32 dlog = 0
    const i32 ret = defer_return_order(&dlog)
    assert(ret == 1)
    assert(dlog == 132)

    i32 plog = 0
    const i32 pv = defer_on_propagate(&plog, -1) catch -1
    assert(pv == -1)
    assert(plog == 110)

    /* Labeled break & continue on range loop with inner defers */
    i32 rdef = 0
    i32 rsum = 0
outer_r:
    for (i32 i in 0..<4) {
        defer rdef += 1
        for (i32 j in 0..<4) {
            defer rdef += 10
            if (j == 1 && i == 1) continue outer_r
            if (i == 3 && j == 0) break outer_r
            rsum += 1
        }
    }
    assert(rsum == 9)
    assert(rdef == 11 * 10 + 4)

    /* Labeled break & continue on slice loop with inner defers */
    i32[4] sarr = { 1, 2, 3, 4 }
    i32 sdef = 0
    i32 ssum = 0
outer_s:
    for (i32 a in sarr) {
        defer sdef += 1
        for (i32 b in sarr) {
            defer sdef += 10
            if (a == 2 && b == 2) continue outer_s
            if (a == 4 && b == 1) break outer_s
            ssum += 1
        }
    }
    assert(ssum == 9)
    assert(sdef == 11 * 10 + 4)

    /* Single-eval range bound */
    side_effect_count = 0
    i32 rc = 0
    for (i32 i in 0..<get_bound()) {
        rc += 1
    }
    assert(rc == 4 && side_effect_count == 1)

    i32 incl = 0
    for (i32 i in 1...3) {
        incl += i
    }
    assert(incl == 6)

    /* Slice iteration: value, indexed, pointer mutation */
    i32[3] nums = { 10, 20, 30 }
    i32 isum = 0
    for (usize idx, i32 v in nums) {
        isum += (i32)idx + v
    }
    assert(isum == 63)

    for (i32 *p in nums) {
        *p += 1
    }
    assert(nums[0] == 11 && nums[2] == 31)
}

static void test_switch_and_builtins() {
    Event ev = Event.Move(CPoint{ .x = 3, .y = 7 })
    const i32 ev_val = switch (ev) {
        .Quit => -1,
        .Move(CPoint p) => p.x + p.y,
        .Score(i32 s) => s,
    }
    assert(ev_val == 10)

    const i32 n = 15
    const i32 cls = switch (n) {
        ..<0 => 0,
        1 | 2 => 1,
        10..<20 => 2,
        20...30 => 3,
        default => 9,
    }
    assert(cls == 2)

    const i32 gv = switch (5) {
        i32 x if x > 10 => 1,
        i32 x if x == 5 => x * 4,
        default => 0,
    }
    assert(gv == 20)

    assert(5 in 0...5)
    assert(4 in 0..<5)
    assert(!(5 in 0..<5))

    /* Single-eval ?? */
    i32 base = 77
    side_effect_count = 0
    i32 *got = get_ptr_once(&base) ?? &base
    assert(*got == 77 && side_effect_count == 1)
    i32 *nptr = nil
    assert(*(nptr ?? &base) == 77)

    /* malloc<T> / calloc<T> / free */
    i32 *mp = malloc<i32>(3) catch return
    mp[0] = 1
    free(mp)
    i32 *cp = calloc<i32>(3) catch return
    assert(cp[0] == 0 && cp[2] == 0)
    free(cp)
    i32 *fp = calloc<i32>(3, 9) catch return
    assert(fp[0] == 9 && fp[2] == 9)
    free(fp)

    /* Wrapping & saturating arithmetic */
    const i32 imax = 2147483647
    const i32 imin = -2147483647 - 1
    assert((imax +% 1) == imin)
    assert((imin -% 1) == imax)
    assert((imax *% 2) == -2)
    assert((imax +| 10) == imax)
    assert((imin -| 10) == imin)
    assert((imax *| 2) == imax)

    /* bitcast & as */
    const u32 fbits = bitcast<u32>(1.0f)
    assert(fbits == 0x3F800000u)
    assert((42 as i64) == 42)

    /* sort, sort_by, binary_search */
    i32[5] arr = { 5, 2, 4, 1, 3 }
    arr.sort()
    assert(arr[0] == 1 && arr[4] == 5)
    const i32 *hit = arr.binary_search(4)
    assert(hit != nil && *hit == 4)
    assert(arr.binary_search(99) == nil)
    arr.sort_by(cmp_desc)
    assert(arr[0] == 5 && arr[4] == 1)

    /* fn<...> type */
    const fn<i32, i32>i32 fop = get_op()
    assert(apply_fn(fop, 8, 9) == 17)
}

static void test_generics_args_and_maps() {
    Acc acc = Acc{}
    assert(acc.sum() == 15)
    acc.add(5)
    assert(acc.sum() == 20)

    Pair<i32> pr = Pair<i32>{ .a = 1, .b = 2 }
    assert(pr.first() == 1)
    pr.swap()
    assert(pr.first() == 2)

    assert(ext_max<i32>(3, 9) == 9)
    assert(ext_max<f64>(2.5, 1.5) == 2.5)
    assert(kind_width<u8>() == 1)
    assert(kind_width<i32>() == 4)
    assert(kind_width<i64>() == 8)

    const i32 tv = 123
    typeof(tv) tv2 = 456
    assert(tv2 == 456)
    const str nm = nameof(tv)
    assert(nm == "tv")
    const usize auto_info_sz = typeinfo(i64).size
    assert(auto_info_sz == 8)
    assert(typeinfo(i64).align >= 8)
    assert(typeinfo(i64).name.len > 0)

    /* Default & named args + slice variadics */
    assert(compute_cfg(10) == 21)
    assert(compute_cfg(10, .offset = 7, .scale = 3) == 37)
    assert(sum_var(1, 2, 3, 4, 5) == 15)

    /* map<i32, i32> stress past 8-slot SBO with updates & tombstones */
    map<i32, i32> m = {}
    for (i32 i in 0..<64) {
        m[i] = i * 10
    }
    assert(m.len == 64)
    for (i32 i in 0..<64) {
        assert(m[i] == i * 10)
    }
    for (i32 i in 0..<32) {
        assert(m.remove(i))
    }
    assert(m.len == 32)
    assert(!m.has(5) && m.get(5) == nil)
    for (i32 i in 0..<32) {
        m[i] = i * 100
    }
    assert(m.len == 64)
    i32 ksum = 0
    for (i32 k, i32 v in m) {
        assert(v == (k < 32 ? k * 100 : k * 10))
        ksum += k
    }
    assert(ksum == 63 * 64 / 2)

    /* Implicit deep clone, return-move, non-owning pointer, double free */
    map<str, i32> a = make_map()
    assert(a.len == 3 && a["three"] == 3)
    map<str, i32> b = a
    b["one"] = 999
    assert(a["one"] == 1 && b["one"] == 999)
    {
        map<str, i32> *mp = &a
        assert(mp->len == 3)
    }
    assert(a.len == 3 && a["two"] == 2)
    a.free()
    a.free()
}

static void test_stdlib_neo() {
    Arena ar = arena_new(4096) catch return
    defer ar.deinit()
    u8 *ap = ar.alloc(16) catch return
    ap[0] = 77
    assert(ap[0] == 77)

    List<i32> ls = list_new<i32>(&ar)
    defer ls.free()
    ls.push_back(10) catch return
    ls.push_front(5) catch return
    assert(ls.get(0) == 5 && ls.get(1) == 10)

    const f64 t0 = time_mono_sec()
    const f64 m0 = time_mono_ms()
    assert(time_now_unix() > 0)
    assert(time_since_sec(t0) >= 0.0)
    assert(time_since_ms(m0) >= 0.0)

    assert(math_clamp_f64(5.0, 0.0, 2.0) == 2.0)
    Complex cz = complex_add(Complex{ .re = 1.0, .im = 2.0 },
                             Complex{ .re = 3.0, .im = 4.0 })
    assert(cz.re == 4.0 && cz.im == 6.0)

    Vec2 v = vec2_add(Vec2{ .x = 1.0, .y = 2.0 }, Vec2{ .x = 3.0, .y = 4.0 })
    assert(v.x == 4.0 && v.y == 6.0)
    assert(vec3_dot(Vec3{ .x = 1.0, .y = 2.0, .z = 3.0 },
                    Vec3{ .x = 4.0, .y = 5.0, .z = 6.0 }) == 32.0)

    f32x4 s = f32x4_add(f32x4_new(2.0, 2.0, 2.0, 2.0),
                        f32x4_new(3.0, 3.0, 3.0, 3.0))
    assert(f32x4_hsum(s) == 20.0)

    Mutex<i32> mx = mutex_new<i32>(11)
    MutexGuard<i32> gd = mx.lock()
    assert(*gd.value == 11)
    gd.unlock()

    File f = file_open("/tmp/neoc_ext_io.tmp", .write) catch return
    f.write_all("neo") catch return
    f.flush()
    f.close()
    remove("/tmp/neoc_ext_io.tmp")
}

test "extensive c11 and neoc" {
    test_c11_superset()
    test_strings_and_wide()
    test_errors_defer_loops()
    test_switch_and_builtins()
    test_generics_args_and_maps()
    test_stdlib_neo()
}

i32 main(void) {
    test_c11_superset()
    test_strings_and_wide()
    test_errors_defer_loops()
    test_switch_and_builtins()
    test_generics_args_and_maps()
    test_stdlib_neo()
    println("extensive_suite: OK")
    return 0
}
