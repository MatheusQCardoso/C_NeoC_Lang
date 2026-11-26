# `neo::hash`

```nc
include <neo::hash>
```

Non-cryptographic hashes (`FNV-1a`, `DJB2`), IEEE `CRC-32`, FIPS 180-4 `SHA-256`, RFC 2104/4231 `HMAC-SHA256`, and constant-time equality comparison. (For encryption ciphers or TLS, link a vetted C library such as OpenSSL or libsodium.)

## Types

```nc
struct Sha256Digest {
    u8[32] bytes
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `u64 hash_fnv1a_64(const str data)` | Computes 64-bit non-cryptographic FNV-1a hash. |
| `u32 hash_fnv1a_32(const str data)` | Computes 32-bit non-cryptographic FNV-1a hash. |
| `u64 hash_djb2(const str data)` | Computes 64-bit non-cryptographic DJB2 hash. |
| `u32 hash_crc32(const str data)` | Computes IEEE 802.3 CRC-32 checksum. |
| `bool hash_ct_eq(const str a, const str b)` | Compares equal-length byte strings in constant time. |
| `str Sha256Digest.to_hex()` | Formats the 32-byte digest as a 64-character lowercase hex string. |
| `Sha256Digest hash_sha256(const str data)` | Computes the raw 32-byte SHA-256 digest. |
| `str hash_sha256_hex(const str data)` | Computes SHA-256 as a 64-character hex string. |
| `Sha256Digest hash_hmac_sha256(const str key, const str msg)` | Computes the raw 32-byte HMAC-SHA256 tag. |
| `str hash_hmac_sha256_hex(const str key, const str msg)` | Computes HMAC-SHA256 as a 64-character hex string. |

## Example

```nc
include <neo::hash>

i32 main(void) {
    str digest = hash_sha256_hex("abc")
    println("${digest}")
    return 0
}
```
