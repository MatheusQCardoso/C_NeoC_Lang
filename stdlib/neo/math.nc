/* Pure-NeoC scalar and complex math helpers (include <neo::math>) */

const f64 MATH_PI = 3.14159265358979323846
const f64 MATH_TAU = 6.28318530717958647692

f64 math_clamp_f64(f64 v, f64 lo, f64 hi) {
    if (v < lo) return lo
    if (v > hi) return hi
    return v
}

f64 math_lerp_f64(f64 a, f64 b, f64 t) => a + (b - a) * t

struct Complex {
    f64 re
    f64 im
}

Complex complex_add(Complex a, Complex b) => Complex{
    .re = a.re + b.re,
    .im = a.im + b.im,
}

test "scalar and complex math" {
    assert(math_clamp_f64(5.0, 0.0, 3.0) == 3.0)
    assert(math_clamp_f64(-2.0, 0.0, 3.0) == 0.0)
    assert(math_lerp_f64(10.0, 20.0, 0.5) == 15.0)
    Complex a = { .re = 1.0, .im = 2.0 }
    Complex b = { .re = 3.0, .im = 4.0 }
    Complex c = complex_add(a, b)
    assert(c.re == 4.0 && c.im == 6.0)
    assert(MATH_TAU > MATH_PI)
}
