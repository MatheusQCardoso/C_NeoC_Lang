/* Positive tests for read-only user-defined methods on NeoC primitives */

bool char.is_alpha() =>
    (self >= 'a' && self <= 'z') || (self >= 'A' && self <= 'Z')

char char.to_upper() =>
    (self >= 'a' && self <= 'z') ? ((self - ('a' - 'A')) as char) : self

bool i32.is_even() => self % 2 == 0

i32 i32.clamp(i32 lo = 0, i32 hi = 100) {
    if (self < lo) return lo
    if (self > hi) return hi
    return self
}

bool f64.is_pos() => self > 0.0

i32 bool.to_i32() => self ? 1 : 0

bool str.is_empty() => self.len == 0

bool str.starts_with(const str prefix) {
    if (prefix.len > self.len) return false
    for (usize i in 0..<prefix.len) {
        if (self.ptr[i] != prefix.ptr[i]) return false
    }
    return true
}

bool wchar.is_digit() => self >= L'0' && self <= L'9'

i32 main(void) {
    const char c = 'a'
    assert(c.is_alpha())
    assert('a'.to_upper().is_alpha())
    assert(c.to_upper() == 'A')
    assert(!'9'.is_alpha())

    const i32 a = 4
    const i32 b = 6
    const i32 *pa = &a
    assert(a.is_even())
    assert(pa->is_even())
    assert((a + b).is_even())
    assert((42).is_even())
    assert(!(7).is_even())

    /* Default and named args on primitive methods */
    const i32 neg = -5
    const i32 big = 250
    assert(neg.clamp() == 0)
    assert(big.clamp(.hi = 10) == 10)
    assert(a.clamp(5, 20) == 5)

    const f64 x = 3.5
    assert(x.is_pos())
    assert(!(-1.0).is_pos())

    const bool ok = true
    assert(ok.to_i32() == 1)
    assert(false.to_i32() == 0)

    const str s = "neoc"
    assert(!s.is_empty())
    assert("".is_empty())
    assert(s.starts_with("neo"))
    assert(!s.starts_with("rust"))

    const wchar wd = L'7'
    assert(wd.is_digit())
    assert(!L'x'.is_digit())

    /* Method pointer reference */
    const fn<i32>bool even_fn = i32.is_even
    assert(even_fn(8))
    assert(!even_fn(9))

    println("prim_methods: OK")
    return 0
}
