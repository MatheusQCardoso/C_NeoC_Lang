/* Pure-NeoC math helpers (include <neo::math>) */

struct Vec2 {
    f64 x
    f64 y
}

Vec2 vec2_add(Vec2 a, Vec2 b) => Vec2{ .x = a.x + b.x, .y = a.y + b.y }
f64 vec2_dot(Vec2 a, Vec2 b) => a.x * b.x + a.y * b.y

struct Complex {
    f64 re
    f64 im
}

Complex complex_add(Complex a, Complex b) => Complex{
    .re = a.re + b.re,
    .im = a.im + b.im,
}

test "vec2 and complex arithmetic" {
    Vec2 a = { .x = 1.0, .y = 2.0 }
    Vec2 b = { .x = 3.0, .y = 4.0 }
    Vec2 c = vec2_add(a, b)
    assert(c.x == 4.0 && c.y == 6.0)
    assert(vec2_dot(a, b) == 11.0)
}
