/* Pure-NeoC UUID v4/v7 generation, parse, format (include <neo::uuid>) */

include <neo::random>

enum UuidError : Error {
    InvalidFormat,
}

struct Uuid {
    u8[16] bytes
}

/// Returns the all-zero nil UUID (`00000000-0000-0000-0000-000000000000`).
Uuid uuid_nil() {
    Uuid u = {0}
    return u
}

/// Generates a random RFC 9562 / RFC 4122 UUID v4 using `rng`.
Uuid uuid_v4(Rng *rng) {
    Uuid u
    rng->fill_bytes(u.bytes[0..<16])
    u.bytes[6] = (u.bytes[6] & 0x0F) | 0x40
    u.bytes[8] = (u.bytes[8] & 0x3F) | 0x80
    return u
}

/// Generates a time-ordered RFC 9562 UUID v7 from `unix_ms` and `rng`.
Uuid uuid_v7(Rng *rng, i64 unix_ms) {
    Uuid u
    rng->fill_bytes(u.bytes[0..<16])
    const u64 ms = (u64)unix_ms
    u.bytes[0] = (u8)((ms >> 40) & 0xFF)
    u.bytes[1] = (u8)((ms >> 32) & 0xFF)
    u.bytes[2] = (u8)((ms >> 24) & 0xFF)
    u.bytes[3] = (u8)((ms >> 16) & 0xFF)
    u.bytes[4] = (u8)((ms >> 8) & 0xFF)
    u.bytes[5] = (u8)(ms & 0xFF)
    u.bytes[6] = (u.bytes[6] & 0x0F) | 0x70
    u.bytes[8] = (u.bytes[8] & 0x3F) | 0x80
    return u
}

/// Returns true if all 16 bytes of the UUID are zero.
bool Uuid.is_nil() {
    for (usize i = 0; i < 16; ++i) {
        if (self.bytes[i] != 0) return false
    }
    return true
}

/// Returns true if two UUIDs contain identical 16-byte values.
bool Uuid.eq(Uuid other) {
    return memcmp(self.bytes, other.bytes, 16) == 0
}

/// Returns the 4-bit version nibble (e.g., `4` for v4, `7` for v7).
u8 Uuid.version() => (self.bytes[6] >> 4) & 0x0F

/// Formats the UUID as a canonical 36-char lowercase hyphenated string.
str Uuid.to_str() {
    const char *hex = "0123456789abcdef"
    str out = ""
    for (usize i = 0; i < 16; ++i) {
        if (i == 4 || i == 6 || i == 8 || i == 10) out.push_char('-')
        out.push_char((u8)hex[(self.bytes[i] >> 4) & 0x0F])
        out.push_char((u8)hex[self.bytes[i] & 0x0F])
    }
    return out
}

static i32 uuid_hex_val(u8 c) {
    if (c >= '0' && c <= '9') return (i32)(c - '0')
    if (c >= 'a' && c <= 'f') return (i32)(c - 'a' + 10)
    if (c >= 'A' && c <= 'F') return (i32)(c - 'A' + 10)
    return -1
}

/// Parses a canonical 36-char hyphenated UUID; fails with `InvalidFormat`.
Uuid! uuid_parse(const str s) {
    if (s.len != 36) fail UuidError.InvalidFormat
    if (s[8] != '-' || s[13] != '-' || s[18] != '-' || s[23] != '-') {
        fail UuidError.InvalidFormat
    }
    Uuid u
    usize pos = 0
    for (usize i = 0; i < 16; ++i) {
        if (i == 4 || i == 6 || i == 8 || i == 10) pos += 1
        const i32 hi = uuid_hex_val(s[pos])
        const i32 lo = uuid_hex_val(s[pos + 1])
        if (hi < 0 || lo < 0) fail UuidError.InvalidFormat
        u.bytes[i] = (u8)((hi << 4) | lo)
        pos += 2
    }
    return u
}

test "uuid v4 v7 parse and format" {
    Uuid z = uuid_nil()
    assert(z.is_nil())
    str zs = z.to_str()
    assert(zs == "00000000-0000-0000-0000-000000000000")

    Rng rng = rng_from_seed(12345)
    Uuid u4 = uuid_v4(&rng)
    assert(!u4.is_nil() && u4.version() == 4)
    str s4 = u4.to_str()
    assert(s4.len == 36)
    Uuid p4 = uuid_parse(s4) catch { assert(false); return }
    assert(u4.eq(p4))

    Uuid u7a = uuid_v7(&rng, 1700000000000)
    Uuid u7b = uuid_v7(&rng, 1700000000001)
    assert(u7a.version() == 7 && u7b.version() == 7)
    str s7a = u7a.to_str()
    str s7b = u7b.to_str()
    assert(memcmp(s7a.ptr, s7b.ptr, 36) < 0)
}
