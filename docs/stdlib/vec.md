# `neo::vec`

```nc
include <neo::vec>
```

2D (`Vec2`) and 3D (`Vec3`) double-precision vector types and basic arithmetic helpers.

## Types

```nc
struct Vec2 { f64 x; f64 y }
struct Vec3 { f64 x; f64 y; f64 z }
```

## Functions

| Signature | Description |
| --- | --- |
| `Vec2 vec2_add(Vec2 a, Vec2 b)` | Component-wise sum `a + b`. |
| `Vec2 vec2_sub(Vec2 a, Vec2 b)` | Component-wise difference `a - b`. |
| `Vec2 vec2_scale(Vec2 a, f64 s)` | Scales `a` by scalar `s`. |
| `f64 vec2_dot(Vec2 a, Vec2 b)` | Dot product `a.x * b.x + a.y * b.y`. |
| `Vec3 vec3_add(Vec3 a, Vec3 b)` | Component-wise sum `a + b`. |
| `f64 vec3_dot(Vec3 a, Vec3 b)` | Dot product `a.x * b.x + a.y * b.y + a.z * b.z`. |

## Example

```nc
include <neo::vec>

i32 main(void) {
    Vec2 a = { .x = 1.0, .y = 2.0 }
    Vec2 b = { .x = 3.0, .y = 4.0 }
    assert(vec2_dot(a, b) == 11.0)
    return 0
}
```
