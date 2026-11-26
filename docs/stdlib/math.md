# `neo::math`

```nc
include <neo::math>
```

Scalar floating-point and integer math helpers, common constants, bit-width power-of-two utilities, and `Complex` arithmetic.

## Constants & Types

| Constant | Value |
| --- | --- |
| `MATH_PI` | `3.14159265358979323846` |
| `MATH_TAU` | `6.28318530717958647692` |
| `MATH_E` | `2.71828182845904523536` |
| `MATH_SQRT2` | `1.41421356237309504880` |
| `MATH_DEG2RAD` | `0.01745329251994329577` |
| `MATH_RAD2DEG` | `57.2957795130823208768` |

```nc
struct Complex { f64 re; f64 im }
```

## Functions

### Floating-Point & Integer

| Signature | Description |
| --- | --- |
| `f64 math_min_f64(f64 a, f64 b)` | Returns the smaller of `a` and `b`. |
| `f64 math_max_f64(f64 a, f64 b)` | Returns the larger of `a` and `b`. |
| `f64 math_abs_f64(f64 v)` | Returns the absolute value of `v`. |
| `f64 math_sign_f64(f64 v)` | Returns `1.0`, `-1.0`, or `0.0`. |
| `f64 math_clamp_f64(f64 v, f64 lo, f64 hi)` | Clamps `v` into `[lo, hi]`. |
| `f64 math_lerp_f64(f64 a, f64 b, f64 t)` | Linear interpolation `a + (b - a) * t`. |
| `f64 math_remap_f64(f64 v, f64 in_lo, f64 in_hi, f64 out_lo, f64 out_hi)` | Remaps `v` linearly from `[in_lo, in_hi]` to `[out_lo, out_hi]`. |
| `f64 math_smoothstep(f64 edge0, f64 edge1, f64 x)` | Hermite smoothstep interpolation across `[edge0, edge1]`. |
| `bool math_approx_eq(f64 a, f64 b, f64 eps = 1e-9)` | Returns `true` if `|a - b| <= eps`. |
| `i64 math_min_i64(i64 a, i64 b)` | Returns the smaller of `a` and `b`. |
| `i64 math_max_i64(i64 a, i64 b)` | Returns the larger of `a` and `b`. |
| `i64 math_clamp_i64(i64 v, i64 lo, i64 hi)` | Clamps `v` into `[lo, hi]`. |
| `i64 math_abs_i64(i64 v)` | Returns the absolute value of `v`. |
| `u64 math_gcd(u64 a, u64 b)` | Greatest common divisor (Euclidean algorithm). |
| `u64 math_lcm(u64 a, u64 b)` | Least common multiple (`0` if either input is `0`). |
| `bool math_is_pow2(u64 x)` | Returns `true` if `x` is a non-zero power of two. |
| `u64 math_next_pow2(u64 x)` | Smallest power of two `>= x` (saturating at `2^63`). |

### Complex

| Signature | Description |
| --- | --- |
| `Complex complex_add(Complex a, Complex b)` | Complex sum `a + b`. |
| `Complex complex_sub(Complex a, Complex b)` | Complex difference `a - b`. |
| `Complex complex_mul(Complex a, Complex b)` | Complex product `a * b`. |
| `Complex complex_conj(Complex a)` | Complex conjugate `(a.re, -a.im)`. |
| `Complex complex_div(Complex a, Complex b)` | Complex quotient `a / b`. |
| `f64 complex_abs(Complex a)` | Euclidean magnitude `|a|`. |

## Example

```nc
include <neo::math>

i32 main(void) {
    assert(math_gcd(48, 18) == 6)
    assert(math_approx_eq(math_lerp_f64(0.0, 10.0, 0.25), 2.5))
    return 0
}
```
