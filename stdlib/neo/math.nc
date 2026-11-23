/* Pure-NeoC scalar and complex math helpers (include <neo::math>) */

const f64 MATH_PI = 3.14159265358979323846
const f64 MATH_TAU = 6.28318530717958647692
const f64 MATH_E = 2.71828182845904523536
const f64 MATH_SQRT2 = 1.41421356237309504880
const f64 MATH_DEG2RAD = 0.01745329251994329577
const f64 MATH_RAD2DEG = 57.2957795130823208768

/// Returns the smaller of `a` and `b`.
f64 math_min_f64(f64 a, f64 b) => (a < b) ? a : b
/// Returns the larger of `a` and `b`.
f64 math_max_f64(f64 a, f64 b) => (a > b) ? a : b
/// Returns the absolute value of `v`.
f64 math_abs_f64(f64 v) => (v < 0.0) ? -v : v

/// Returns `1.0` if `v > 0`, `-1.0` if `v < 0`, else `0.0`.
f64 math_sign_f64(f64 v) {
    if (v > 0.0) return 1.0
    if (v < 0.0) return -1.0
    return 0.0
}

/// Clamps `v` into the inclusive range `[lo, hi]`.
f64 math_clamp_f64(f64 v, f64 lo, f64 hi) {
    if (v < lo) return lo
    if (v > hi) return hi
    return v
}

/// Linearly interpolates between `a` and `b` by factor `t`.
f64 math_lerp_f64(f64 a, f64 b, f64 t) => a + (b - a) * t

/// Remaps `v` linearly from `[in_lo, in_hi]` to `[out_lo, out_hi]`.
f64 math_remap_f64(f64 v, f64 in_lo, f64 in_hi, f64 out_lo, f64 out_hi) {
    const f64 t = (v - in_lo) / (in_hi - in_lo)
    return out_lo + (out_hi - out_lo) * t
}

/// Computes Hermite smoothstep interpolation of `x` across `[edge0, edge1]`.
f64 math_smoothstep(f64 edge0, f64 edge1, f64 x) {
    const f64 t = math_clamp_f64((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
}

/// Returns true if `|a - b| <= eps` (defaults to `1e-9`).
bool math_approx_eq(f64 a, f64 b, f64 eps = 1e-9) {
    return math_abs_f64(a - b) <= eps
}

/// Returns the smaller of `a` and `b`.
i64 math_min_i64(i64 a, i64 b) => (a < b) ? a : b
/// Returns the larger of `a` and `b`.
i64 math_max_i64(i64 a, i64 b) => (a > b) ? a : b

/// Clamps `v` into the inclusive range `[lo, hi]`.
i64 math_clamp_i64(i64 v, i64 lo, i64 hi) {
    if (v < lo) return lo
    if (v > hi) return hi
    return v
}

/// Returns the absolute value of `v`.
i64 math_abs_i64(i64 v) => (v < 0) ? -v : v

/// Returns the greatest common divisor of `a` and `b` (Euclidean algorithm).
u64 math_gcd(u64 a, u64 b) {
    while (b != 0) {
        const u64 t = a % b
        a = b
        b = t
    }
    return a
}

/// Returns the least common multiple of `a` and `b` (0 if either is 0).
u64 math_lcm(u64 a, u64 b) {
    if (a == 0 || b == 0) return 0
    return (a / math_gcd(a, b)) * b
}

/// Returns true if `x` is a non-zero power of two.
bool math_is_pow2(u64 x) => x > 0 && (x & (x - 1)) == 0

/// Returns the smallest power of two >= `x` (saturating at `2^63`).
u64 math_next_pow2(u64 x) {
    if (x <= 1) return 1
    u64 p = 1
    while (p < x && p < (1ULL << 63)) {
        p = p << 1
    }
    return p
}

struct Complex {
    f64 re
    f64 im
}

/// Returns the sum `a + b`.
Complex complex_add(Complex a, Complex b) => Complex{
    .re = a.re + b.re,
    .im = a.im + b.im,
}

/// Returns the difference `a - b`.
Complex complex_sub(Complex a, Complex b) => Complex{
    .re = a.re - b.re,
    .im = a.im - b.im,
}

/// Returns the product `a * b`.
Complex complex_mul(Complex a, Complex b) => Complex{
    .re = a.re * b.re - a.im * b.im,
    .im = a.re * b.im + a.im * b.re,
}

/// Returns the complex conjugate `(a.re, -a.im)`.
Complex complex_conj(Complex a) => Complex{
    .re = a.re,
    .im = -a.im,
}

/// Returns the quotient `a / b`.
Complex complex_div(Complex a, Complex b) {
    const f64 den = b.re * b.re + b.im * b.im
    return Complex{
        .re = (a.re * b.re + a.im * b.im) / den,
        .im = (a.im * b.re - a.re * b.im) / den,
    }
}

/// Returns the magnitude (Euclidean modulus) `|a|`.
f64 complex_abs(Complex a) => sqrt(a.re * a.re + a.im * a.im)

test "scalar and complex math" {
    assert(math_clamp_f64(5.0, 0.0, 3.0) == 3.0)
    assert(math_clamp_f64(-2.0, 0.0, 3.0) == 0.0)
    assert(math_lerp_f64(10.0, 20.0, 0.5) == 15.0)
    assert(math_min_f64(2.0, 5.0) == 2.0 && math_max_f64(2.0, 5.0) == 5.0)
    assert(math_abs_f64(-4.5) == 4.5 && math_sign_f64(-9.0) == -1.0)
    assert(math_approx_eq(math_remap_f64(5.0, 0.0, 10.0, 0.0, 100.0), 50.0))
    assert(math_approx_eq(math_smoothstep(0.0, 1.0, 0.5), 0.5))
    assert(math_min_i64(3, 7) == 3 && math_max_i64(3, 7) == 7)
    assert(math_clamp_i64(99, 0, 10) == 10 && math_abs_i64(-12) == 12)
    assert(math_gcd(48, 18) == 6 && math_lcm(12, 18) == 36)
    assert(math_is_pow2(16) && !math_is_pow2(18))
    assert(math_next_pow2(19) == 32 && math_next_pow2(16) == 16)

    Complex a = { .re = 1.0, .im = 2.0 }
    Complex b = { .re = 3.0, .im = 4.0 }
    Complex c = complex_add(a, b)
    assert(c.re == 4.0 && c.im == 6.0)
    Complex d = complex_sub(b, a)
    assert(d.re == 2.0 && d.im == 2.0)
    Complex m = complex_mul(a, b)
    assert(m.re == -5.0 && m.im == 10.0)
    Complex q = complex_div(m, b)
    assert(math_approx_eq(q.re, 1.0) && math_approx_eq(q.im, 2.0))
    Complex cj = complex_conj(a)
    assert(cj.re == 1.0 && cj.im == -2.0)
    assert(math_approx_eq(complex_abs(b), 5.0))
    assert(MATH_TAU > MATH_PI && MATH_E > 2.7 && MATH_SQRT2 > 1.4)
    assert(math_approx_eq(180.0 * MATH_DEG2RAD, MATH_PI))
    assert(math_approx_eq(MATH_PI * MATH_RAD2DEG, 180.0))
}
