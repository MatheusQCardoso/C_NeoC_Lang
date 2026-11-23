/* Pure-NeoC PRNG (xoshiro256**) utilities (include <neo::random>) */

#ifdef _WIN32
#include <process.h>
#else
#include <unistd.h>
#endif

struct Rng {
    u64[4] s
}

static u64 rng_rotl(u64 x, i32 k) {
    return (x << k) | (x >> (64 - k))
}

static u64 rng_splitmix64(u64 *state) {
    u64 z = (*state += 0x9e3779b97f4a7c15ULL)
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL
    return z ^ (z >> 31)
}

/// Creates a deterministic `xoshiro256**` PRNG initialized via `splitmix64`.
Rng rng_from_seed(u64 seed) {
    u64 sm = seed
    Rng r
    r.s[0] = rng_splitmix64(&sm)
    r.s[1] = rng_splitmix64(&sm)
    r.s[2] = rng_splitmix64(&sm)
    r.s[3] = rng_splitmix64(&sm)
    return r
}

/// Creates a PRNG seeded from `/dev/urandom` (falls back to time/pid/clock).
Rng rng_new() {
    u64 seed = 0
#ifndef _WIN32
    FILE *fp = fopen("/dev/urandom", "rb")
    if (fp != nil) {
        usize got = fread(&seed, 1, 8, fp)
        fclose(fp)
        if (got == 8 && seed != 0) return rng_from_seed(seed)
    }
    seed = ((u64)time(nil) * 6364136223846793005ULL) ^
           ((u64)getpid() << 16) ^ (u64)clock()
#else
    seed = ((u64)time(nil) * 6364136223846793005ULL) ^
           ((u64)_getpid() << 16) ^ (u64)clock()
#endif
    return rng_from_seed(seed)
}

/// Advances the generator and returns the next 64-bit random integer.
u64 Rng.next_u64() {
    const u64 res = rng_rotl(self.s[1] * 5ULL, 7) * 9ULL
    const u64 t = self.s[1] << 17
    self.s[2] ^= self.s[0]
    self.s[3] ^= self.s[1]
    self.s[1] ^= self.s[2]
    self.s[0] ^= self.s[3]
    self.s[2] ^= t
    self.s[3] = rng_rotl(self.s[3], 45)
    return res
}

/// Returns a 32-bit random integer from the high bits of `next_u64()`.
u32 Rng.next_u32() => (u32)(self->next_u64() >> 32)

/// Returns a uniformly random boolean.
bool Rng.next_bool() => (self->next_u64() >> 63) != 0

/// Returns a uniform `f64` in `[0.0, 1.0)` with 53 bits of precision.
f64 Rng.next_f64() {
    return (f64)(self->next_u64() >> 11) * (1.0 / 9007199254740992.0)
}

/// Returns a bias-free random integer in the inclusive range `[lo, hi]`.
i64 Rng.range_i64(i64 lo, i64 hi) {
    if (hi <= lo) return lo
    const u64 span = (u64)(hi - lo) + 1ULL
    if (span == 0) return (i64)self->next_u64()
    const u64 limit = (0ULL - span) % span
    for (;;) {
        const u64 x = self->next_u64()
        if (x >= limit) return lo + (i64)(x % span)
    }
}

/// Fills `buf` with pseudo-random bytes.
void Rng.fill_bytes(u8[] buf) {
    usize i = 0
    while (i + 8 <= buf.len) {
        const u64 v = self->next_u64()
        memcpy(buf.ptr + i, &v, 8)
        i += 8
    }
    if (i < buf.len) {
        const u64 v = self->next_u64()
        memcpy(buf.ptr + i, &v, buf.len - i)
    }
}

/// Randomly shuffles `slice` in place using the Fisher-Yates algorithm.
void rng_shuffle<T>(Rng *rng, T[] slice) {
    if (slice.len <= 1) return
    usize i = slice.len - 1
    while (i > 0) {
        const usize j = (usize)rng->range_i64(0, (i64)i)
        if (j != i) {
            T tmp = slice[i]
            slice[i] = slice[j]
            slice[j] = tmp
        }
        i -= 1
    }
}

test "random deterministic range and shuffle" {
    Rng r1 = rng_from_seed(42)
    Rng r2 = rng_from_seed(42)
    assert(r1.next_u64() == r2.next_u64())
    assert(r1.next_u32() == r2.next_u32())

    for (i32 i = 0; i < 64; ++i) {
        const f64 f = r1.next_f64()
        assert(f >= 0.0 && f < 1.0)
        const i64 n = r1.range_i64(-5, 5)
        assert(n >= -5 && n <= 5)
    }

    u8[19] bs
    r1.fill_bytes(bs[0..<19])

    i32[6] arr = { 1, 2, 3, 4, 5, 6 }
    i32[] sl = arr
    rng_shuffle<i32>(&r1, sl)
    i32 sum = 0
    for (usize i = 0; i < 6; ++i) sum += sl[i]
    assert(sum == 21)

    Rng live = rng_new()
    const u64 a = live.next_u64()
    const u64 b = live.next_u64()
    assert(a != b)
}
