# `neo::random`

```nc
include <neo::random>
```

Fast non-cryptographic `xoshiro256**` PRNG seeded via `splitmix64` (OS entropy from `/dev/urandom` on POSIX, time/PID/clock fallback).

## Types

```nc
struct Rng {
    u64[4] s
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `Rng rng_from_seed(u64 seed)` | Creates a deterministic PRNG initialized from `seed`. |
| `Rng rng_new()` | Creates a PRNG seeded from OS entropy (with time/PID/clock fallback). |
| `u64 Rng.next_u64()` | Advances state and returns the next 64-bit random integer. |
| `u32 Rng.next_u32()` | Returns a 32-bit random integer from the high bits of `next_u64()`. |
| `bool Rng.next_bool()` | Returns a uniformly random boolean. |
| `f64 Rng.next_f64()` | Returns a uniform `f64` in `[0.0, 1.0)` with 53-bit precision. |
| `i64 Rng.range_i64(i64 lo, i64 hi)` | Returns a bias-free integer in inclusive `[lo, hi]`. |
| `void Rng.fill_bytes(u8[] buf)` | Fills `buf` with pseudo-random bytes. |
| `void rng_shuffle<T>(Rng *rng, T[] slice)` | Shuffles `slice` in place (Fisher-Yates). |

## Example

```nc
include <neo::random>

i32 main(void) {
    Rng rng = rng_new()
    println("roll=${rng.range_i64(1, 6)}")
    return 0
}
```
