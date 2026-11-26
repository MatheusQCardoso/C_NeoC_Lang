# `neo::simd`

```nc
include <neo::simd>
```

Portable 4-lane single-precision float vector type and arithmetic helpers.

## Types

```nc
struct f32x4 {
    f32 x
    f32 y
    f32 z
    f32 w
}
```

## Functions

| Signature | Description |
| --- | --- |
| `f32x4 f32x4_new(f32 x, f32 y, f32 z, f32 w)` | Constructs `(x, y, z, w)`. |
| `f32x4 f32x4_add(f32x4 a, f32x4 b)` | Lane-wise sum `a + b`. |
| `f32x4 f32x4_mul(f32x4 a, f32x4 b)` | Lane-wise product `a * b`. |
| `f32 f32x4_hsum(f32x4 v)` | Horizontal sum `v.x + v.y + v.z + v.w`. |

## Example

```nc
include <neo::simd>

i32 main(void) {
    f32x4 a = f32x4_new(1.0, 2.0, 3.0, 4.0)
    f32x4 b = f32x4_new(2.0, 2.0, 2.0, 2.0)
    assert(f32x4_hsum(f32x4_mul(a, b)) == 20.0)
    return 0
}
```
