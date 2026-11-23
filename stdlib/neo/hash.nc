/* Pure-NeoC non-crypto hashes, CRC32, SHA-256, HMAC (include <neo::hash>) */

/// Computes the non-cryptographic 64-bit FNV-1a hash of `data`.
u64 hash_fnv1a_64(const str data) {
    u64 h = 14695981039346656037ULL
    for (usize i = 0; i < data.len; ++i) {
        h ^= (u64)data[i]
        h *= 1099511628211ULL
    }
    return h
}

/// Computes the non-cryptographic 32-bit FNV-1a hash of `data`.
u32 hash_fnv1a_32(const str data) {
    u32 h = 2166136261u
    for (usize i = 0; i < data.len; ++i) {
        h ^= (u32)data[i]
        h *= 16777619u
    }
    return h
}

/// Computes the non-cryptographic 64-bit DJB2 hash of `data`.
u64 hash_djb2(const str data) {
    u64 h = 5381ULL
    for (usize i = 0; i < data.len; ++i) {
        h = ((h << 5) + h) + (u64)data[i]
    }
    return h
}

/// Computes the IEEE 802.3 CRC-32 checksum of `data`.
u32 hash_crc32(const str data) {
    u32 crc = 0xFFFFFFFFu
    for (usize i = 0; i < data.len; ++i) {
        crc ^= (u32)data[i]
        for (i32 j = 0; j < 8; ++j) {
            const u32 mask = (crc & 1u) != 0 ? 0xEDB88320u : 0u
            crc = (crc >> 1) ^ mask
        }
    }
    return ~crc
}

/// Compares two equal-length strings in constant time over their bytes.
bool hash_ct_eq(const str a, const str b) {
    if (a.len != b.len) return false
    u8 diff = 0
    for (usize i = 0; i < a.len; ++i) {
        diff |= a[i] ^ b[i]
    }
    return diff == 0
}

struct Sha256Digest {
    u8[32] bytes
}

/// Formats the 32-byte digest as a 64-character lowercase hex string.
str Sha256Digest.to_hex() {
    const char *hex = "0123456789abcdef"
    str out = ""
    for (usize i = 0; i < 32; ++i) {
        out.push_char((u8)hex[(self.bytes[i] >> 4) & 0x0F])
        out.push_char((u8)hex[self.bytes[i] & 0x0F])
    }
    return out
}

static u32 sha_rotr(u32 x, i32 n) => (x >> n) | (x << (32 - n))

static u32 sha_load_be32(const u8 *p) {
    return ((u32)p[0] << 24) | ((u32)p[1] << 16) |
           ((u32)p[2] << 8) | (u32)p[3]
}

static void sha_store_be32(u8 *p, u32 v) {
    p[0] = (u8)((v >> 24) & 0xFF)
    p[1] = (u8)((v >> 16) & 0xFF)
    p[2] = (u8)((v >> 8) & 0xFF)
    p[3] = (u8)(v & 0xFF)
}

static void sha_compress(u32 *st, const u8 *blk) {
    static const u32 K[64] = {
        0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u,
        0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
        0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u,
        0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
        0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu,
        0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
        0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u,
        0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
        0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u,
        0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
        0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u,
        0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
        0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u,
        0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
        0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u,
        0x90befffau, 0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u,
    }
    u32 w[64]
    for (usize i = 0; i < 16; ++i) w[i] = sha_load_be32(blk + i * 4)
    for (usize i = 16; i < 64; ++i) {
        const u32 s0 = sha_rotr(w[i - 15], 7) ^ sha_rotr(w[i - 15], 18) ^
                       (w[i - 15] >> 3)
        const u32 s1 = sha_rotr(w[i - 2], 17) ^ sha_rotr(w[i - 2], 19) ^
                       (w[i - 2] >> 10)
        w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    u32 a = st[0]; u32 b = st[1]; u32 c = st[2]; u32 d = st[3]
    u32 e = st[4]; u32 f = st[5]; u32 g = st[6]; u32 h = st[7]
    for (usize i = 0; i < 64; ++i) {
        const u32 S1 = sha_rotr(e, 6) ^ sha_rotr(e, 11) ^ sha_rotr(e, 25)
        const u32 ch = (e & f) ^ ((~e) & g)
        const u32 t1 = h + S1 + ch + K[i] + w[i]
        const u32 S0 = sha_rotr(a, 2) ^ sha_rotr(a, 13) ^ sha_rotr(a, 22)
        const u32 maj = (a & b) ^ (a & c) ^ (b & c)
        const u32 t2 = S0 + maj
        h = g; g = f; f = e; e = d + t1
        d = c; c = b; b = a; a = t1 + t2
    }
    st[0] += a; st[1] += b; st[2] += c; st[3] += d
    st[4] += e; st[5] += f; st[6] += g; st[7] += h
}

struct ShaCtx {
    u32[8] st
    u8[64] buf
    usize blen
    u64 total
}

static void sha_init(ShaCtx *c) {
    c->st[0] = 0x6a09e667u; c->st[1] = 0xbb67ae85u
    c->st[2] = 0x3c6ef372u; c->st[3] = 0xa54ff53au
    c->st[4] = 0x510e527fu; c->st[5] = 0x9b05688cu
    c->st[6] = 0x1f83d9abu; c->st[7] = 0x5be0cd19u
    c->blen = 0
    c->total = 0
}

static void sha_update(ShaCtx *c, const u8 *p, usize n) {
    c->total += (u64)n
    usize off = 0
    while (off < n) {
        const usize take = (n - off < 64 - c->blen) ? n - off : 64 - c->blen
        memcpy(c->buf + c->blen, p + off, take)
        c->blen += take
        off += take
        if (c->blen == 64) {
            sha_compress(c->st, c->buf)
            c->blen = 0
        }
    }
}

static Sha256Digest sha_final(ShaCtx *c) {
    const u64 bits = c->total * 8ULL
    const u8 pad = 0x80
    sha_update(c, &pad, 1)
    const u8 zero = 0
    while (c->blen != 56) sha_update(c, &zero, 1)
    u8 len_b[8]
    for (usize i = 0; i < 8; ++i) {
        len_b[i] = (u8)((bits >> (56 - i * 8)) & 0xFF)
    }
    sha_update(c, len_b, 8)
    Sha256Digest d
    for (usize i = 0; i < 8; ++i) sha_store_be32(d.bytes + i * 4, c->st[i])
    return d
}

/// Computes the raw 32-byte FIPS 180-4 SHA-256 digest of `data`.
Sha256Digest hash_sha256(const str data) {
    ShaCtx c
    sha_init(&c)
    if (data.len > 0) sha_update(&c, data.ptr, data.len)
    return sha_final(&c)
}

/// Computes the SHA-256 digest of `data` as a 64-character hex string.
str hash_sha256_hex(const str data) {
    Sha256Digest d = hash_sha256(data)
    return d.to_hex()
}

/// Computes the raw 32-byte RFC 2104/4231 HMAC-SHA256 tag of `msg` with `key`.
Sha256Digest hash_hmac_sha256(const str key, const str msg) {
    u8 kblk[64]
    memset(kblk, 0, 64)
    if (key.len > 64) {
        Sha256Digest kd = hash_sha256(key)
        memcpy(kblk, kd.bytes, 32)
    } else if (key.len > 0) {
        memcpy(kblk, key.ptr, key.len)
    }
    u8 ipad[64]
    u8 opad[64]
    for (usize i = 0; i < 64; ++i) {
        ipad[i] = kblk[i] ^ 0x36
        opad[i] = kblk[i] ^ 0x5c
    }
    ShaCtx inner
    sha_init(&inner)
    sha_update(&inner, ipad, 64)
    if (msg.len > 0) sha_update(&inner, msg.ptr, msg.len)
    Sha256Digest id = sha_final(&inner)
    ShaCtx outer
    sha_init(&outer)
    sha_update(&outer, opad, 64)
    sha_update(&outer, id.bytes, 32)
    return sha_final(&outer)
}

/// Computes HMAC-SHA256 of `msg` with `key` as a 64-character hex string.
str hash_hmac_sha256_hex(const str key, const str msg) {
    Sha256Digest d = hash_hmac_sha256(key, msg)
    return d.to_hex()
}

test "hash fnv crc32 sha256 hmac vectors" {
    assert(hash_fnv1a_64("neoc") != 0 && hash_fnv1a_32("neoc") != 0)
    assert(hash_djb2("neoc") != 0)
    assert(hash_crc32("123456789") == 0xCBF43926u)
    assert(hash_ct_eq("secret", "secret") && !hash_ct_eq("secret", "secrex"))

    str h0 = hash_sha256_hex("")
    assert(h0 ==
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    str h1 = hash_sha256_hex("abc")
    assert(h1 ==
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

    u8[20] rfc_k
    memset(rfc_k, 0x0b, 20)
    str key = ""
    for (usize i = 0; i < 20; ++i) key.push_char(rfc_k[i])
    str mac = hash_hmac_sha256_hex(key, "Hi There")
    assert(mac ==
        "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7")
}
