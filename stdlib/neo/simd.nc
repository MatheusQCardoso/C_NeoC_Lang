/* Pure-NeoC portable SIMD helpers (include <neo::simd>) */

struct f32x4 {
    f32 x
    f32 y
    f32 z
    f32 w
}

f32x4 f32x4_new(f32 x, f32 y, f32 z, f32 w) => f32x4{
    .x = x, .y = y, .z = z, .w = w,
}

f32x4 f32x4_add(f32x4 a, f32x4 b) => f32x4{
    .x = a.x + b.x,
    .y = a.y + b.y,
    .z = a.z + b.z,
    .w = a.w + b.w,
}

f32x4 f32x4_mul(f32x4 a, f32x4 b) => f32x4{
    .x = a.x * b.x,
    .y = a.y * b.y,
    .z = a.z * b.z,
    .w = a.w * b.w,
}

f32 f32x4_hsum(f32x4 v) => v.x + v.y + v.z + v.w

test "f32x4 basic ops" {
    f32x4 a = f32x4_new(1.0, 2.0, 3.0, 4.0)
    f32x4 b = f32x4_new(2.0, 2.0, 2.0, 2.0)
    f32x4 c = f32x4_mul(a, b)
    assert(f32x4_hsum(c) == 20.0)
}
