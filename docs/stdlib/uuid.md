# `neo::uuid`

```nc
include <neo::uuid>
```

UUID v4 (random) and RFC 9562 time-ordered UUID v7 generation, canonical string formatting, parsing, and comparison. Automatically includes `neo::random`.

## Types & Errors

```nc
enum UuidError : Error {
    InvalidFormat,
}

struct Uuid {
    u8[16] bytes
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `Uuid uuid_nil()` | Returns the all-zero nil UUID. |
| `Uuid uuid_v4(Rng *rng)` | Generates a random UUID v4 using `rng`. |
| `Uuid uuid_v7(Rng *rng, i64 unix_ms)` | Generates a time-ordered RFC 9562 UUID v7 from `unix_ms` and `rng`. |
| `bool Uuid.is_nil()` | Returns `true` if all 16 bytes are zero. |
| `bool Uuid.eq(Uuid other)` | Returns `true` if two UUIDs have identical bytes. |
| `u8 Uuid.version()` | Returns the 4-bit version nibble (`4` for v4, `7` for v7). |
| `str Uuid.to_str()` | Formats as a 36-char lowercase hyphenated UUID string. |
| `Uuid! uuid_parse(const str s)` | Parses a 36-char hyphenated UUID string; fails with `InvalidFormat`. |

## Example

```nc
include <neo::uuid>

i32 main(void) {
    Rng rng = rng_new()
    Uuid id = uuid_v4(&rng)
    println("${id.to_str()}")
    return 0
}
```
