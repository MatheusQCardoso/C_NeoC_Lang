include "math_helper"

static i32 helper_secret() => 7

enum Color : u8 {
    Red = 1,
    Green = 2,
    Blue = 3,
}

enum MathErr : Error {
    Neg,
    Zero,
}

struct Point {
    i32 x
    i32 y
}

i32 Point.sum() {
    return self.x + self.y
}

void Point.shift(i32 dx, i32 dy) {
    self.x += dx
    self.y += dy
}

static bool cmp_desc(i32 a, i32 b) => a > b

static i32! checked_pos(i32 n) {
    guard (n >= 0) else {
        fail MathErr.Neg
    }
    if (n == 0) {
        fail EmptyError
    }
    return n * 2
}

static i32! propagate_pos(i32 n) {
    const i32 v = checked_pos(n)?
    return v + 1
}

static i32 test_defer_order(i32 *log) {
    defer {
        *log = *log * 10 + 1
    }
    defer *log = *log * 10 + 2
    return *log + 5
}

static i32 add_fn(i32 a, i32 b) => a + b

i32 main(void) {
    assert(add_pair(3, 4) == 107)
    assert(helper_secret() == 7)

    Point p = Point{ .x = 1, .y = 2 }
    assert(p.sum() == 3)
    Point *pp = &p
    pp->shift(4, 5)
    assert(pp->sum() == 12)

    Color c = .Green
    const i32 cval = switch (c) {
        .Red => 10,
        .Green => 20,
        default => 30,
    }
    assert(cval == 20)

    i32 dlog = 0
    const i32 dret = test_defer_order(&dlog)
    assert(dret == 5)
    assert(dlog == 21)

    i32 sum = 0
    for (i32 i in 0..<5) {
        sum += i
    }
    assert(sum == 10)

    i32 sum2 = 0
    for (i32 i in 1...4) {
        sum2 += i
    }
    assert(sum2 == 10)

    i32[4] arr = { 4, 1, 3, 2 }
    arr.sort()
    assert(arr[0] == 1 && arr[3] == 4)
    arr.sort_by(cmp_desc)
    assert(arr[0] == 4 && arr[3] == 1)

    i32 fsum = 0
    for (i32 v in arr) {
        fsum += v
    }
    assert(fsum == 10)

    i32 defv = 99
    i32 *maybe = nil
    assert(*(maybe ?? &defv) == 99)
    maybe = &arr[0]
    assert(*(maybe ?? &defv) == 4)

    fn<i32, i32>i32 op = add_fn
    assert(op(8, 9) == 17)

    const i32 okv = checked_pos(5)
    assert(okv == 10)
    const i32 fb = checked_pos(-1) catch 77
    assert(fb == 77)
    const i32 prop = propagate_pos(3) catch -1
    assert(prop == 7)
    const i32 sw_err = checked_pos(0) catch (Error err) switch (err) {
        MathErr.Neg => 11,
        EmptyError => 22,
        default => 33,
    }
    assert(sw_err == 22)

    i32 *heap = malloc<i32>(4) catch return 1
    heap[0] = 0b1010_u8
    heap[1] = 20_i32
    assert(heap[0] == 10 && heap[1] == 20)
    free(heap)

    i32 *zbuf = calloc<i32>(3) catch return 1
    assert(zbuf[0] == 0 && zbuf[1] == 0 && zbuf[2] == 0)
    free(zbuf)

    u8[64] fbuf
    const str formatted = fmt_buf(fbuf, "p=${p.x},${p.y}")
    assert(formatted == "p=5,7")

    wchar[32] wbuf
    const wstr ws = formatted.to_wstr(wbuf) catch return 2
    assert(ws.starts_with(L"p=5"))
    u8[64] ubuf
    const str round = ws.to_utf8(ubuf) catch return 3
    assert(round == "p=5,7")

    const bool neg = !false
    assert(neg)
    const i32 bitinv = ~0
    assert(bitinv == -1)

    println("core_features: OK")
    return 0
}
