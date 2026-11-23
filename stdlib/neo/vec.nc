/* Pure-NeoC 2D and 3D vector helpers (include <neo::vec>) */

struct Vec2 {
    f64 x
    f64 y
}

/// Returns the component-wise sum `a + b`.
Vec2 vec2_add(Vec2 a, Vec2 b) => Vec2{ .x = a.x + b.x, .y = a.y + b.y }
/// Returns the component-wise difference `a - b`.
Vec2 vec2_sub(Vec2 a, Vec2 b) => Vec2{ .x = a.x - b.x, .y = a.y - b.y }
/// Returns `a` scaled by scalar `s`.
Vec2 vec2_scale(Vec2 a, f64 s) => Vec2{ .x = a.x * s, .y = a.y * s }
/// Returns the dot product `a.x * b.x + a.y * b.y`.
f64 vec2_dot(Vec2 a, Vec2 b) => a.x * b.x + a.y * b.y

struct Vec3 {
    f64 x
    f64 y
    f64 z
}

/// Returns the component-wise sum `a + b`.
Vec3 vec3_add(Vec3 a, Vec3 b) => Vec3{
    .x = a.x + b.x,
    .y = a.y + b.y,
    .z = a.z + b.z,
}

/// Returns the dot product `a.x * b.x + a.y * b.y + a.z * b.z`.
f64 vec3_dot(Vec3 a, Vec3 b) => a.x * b.x + a.y * b.y + a.z * b.z

test "vec2 and vec3 arithmetic" {
    Vec2 a = { .x = 1.0, .y = 2.0 }
    Vec2 b = { .x = 3.0, .y = 4.0 }
    Vec2 c = vec2_add(a, b)
    Vec2 d = vec2_sub(b, a)
    Vec2 e = vec2_scale(a, 2.0)
    assert(c.x == 4.0 && c.y == 6.0)
    assert(d.x == 2.0 && d.y == 2.0)
    assert(e.x == 2.0 && e.y == 4.0)
    assert(vec2_dot(a, b) == 11.0)
    Vec3 u = { .x = 1.0, .y = 2.0, .z = 3.0 }
    Vec3 v = { .x = 4.0, .y = 5.0, .z = 6.0 }
    Vec3 w = vec3_add(u, v)
    assert(w.x == 5.0 && w.y == 7.0 && w.z == 9.0)
    assert(vec3_dot(u, v) == 32.0)
}
