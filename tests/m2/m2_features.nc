tagged union Value {
    None,
    Int(i64),
    Float(f64),
    Text(str),
}

struct Config {
    i32 width = 80
    i32 height = 24
    i32 scale = 1
}

static i32 scale_and_add(i32 value, i32 factor = 2, i32 offset = 0) {
    return value * factor + offset
}

static i32 sum_variadic(const i32... nums) {
    i32 total = 0
    for (i32 n in nums) {
        total += n
    }
    return total
}

static map<str, i32> make_scores() {
    map<str, i32> m = { "x": 7, "y": 8 }
    return m
}

i32 main(void) {
    /* Tagged union construction & pattern switch binding */
    const Value v0 = .None
    const Value v1 = .Int(42)
    const Value v2 = Value.Text("hello")
    const i32 r0 = switch (v0) {
        .None => 0,
        .Int(i64 x) => x as i32,
        .Float(f64 f) => f as i32,
        .Text(str s) => s.len as i32,
    }
    const i32 r1 = switch (v1) {
        .None => 0,
        .Int(i64 x) => x as i32,
        .Float(f64 f) => f as i32,
        .Text(str s) => s.len as i32,
    }
    const i32 r2 = switch (v2) {
        .None => 0,
        .Int(i64 x) => x as i32,
        .Float(f64 f) => f as i32,
        .Text(str s) => s.len as i32,
    }
    assert(r0 == 0 && r1 == 42 && r2 == 5)

    /* Default & named arguments */
    assert(scale_and_add(4) == 8)
    assert(scale_and_add(4, .offset = 3) == 11)
    assert(scale_and_add(4, .offset = 1, .factor = 5) == 21)

    /* Struct field defaults */
    Config cfg = Config{ .width = 100 }
    assert(cfg.width == 100 && cfg.height == 24 && cfg.scale == 1)

    /* Typed slice variadics */
    assert(sum_variadic() == 0)
    assert(sum_variadic(1, 2, 3) == 6)
    assert(sum_variadic(10, 20) == 30)

    /* Native map<str, i32> */
    map<str, i32> scores = { "alice": 10, "bob": 20 }
    scores["charlie"] = 30
    assert(scores.len == 3)
    assert(scores["alice"] == 10)
    assert(scores.has("bob"))
    assert(!scores.has("dave"))

    /* Deep clone independence */
    map<str, i32> copy = scores
    copy["alice"] = 99
    assert(scores["alice"] == 10 && copy["alice"] == 99)

    /* Remove & .get() / ?? */
    assert(scores.remove("bob"))
    assert(!scores.has("bob"))
    assert(scores.len == 2)
    i32 fb = -1
    assert(*(scores.get("bob") ?? &fb) == -1)
    assert(*(scores.get("charlie") ?? &fb) == 30)

    /* Mutable value iteration */
    i32 total = 0
    for (const str k, i32 *v in scores) {
        (void)k
        *v += 1
        total += *v
    }
    assert(total == 42)

    /* Return-move map without use-after-free */
    map<str, i32> moved = make_scores()
    assert(moved["x"] == 7 && moved["y"] == 8)

    /* Heap growth past SBO (8 slots) */
    map<i32, i32> big = {}
    for (i32 i in 0..<32) {
        big[i] = i * 3
    }
    assert(big.len == 32)
    assert(big[0] == 0 && big[15] == 45 && big[31] == 93)

    println("m2_features: OK")
    return 0
}
