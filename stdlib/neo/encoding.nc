/* Pure-NeoC hex, Base64, Base64URL, URL codecs (include <neo::encoding>) */

enum EncodingError : Error {
    InvalidHex,
    InvalidBase64,
    InvalidUrl,
}

static i32 enc_hex_val(u8 c) {
    if (c >= '0' && c <= '9') return (i32)(c - '0')
    if (c >= 'a' && c <= 'f') return (i32)(c - 'a' + 10)
    if (c >= 'A' && c <= 'F') return (i32)(c - 'A' + 10)
    return -1
}

/// Encodes raw bytes `data` as a lowercase hexadecimal string.
str hex_encode(const str data) {
    const char *hex = "0123456789abcdef"
    str out = ""
    for (usize i = 0; i < data.len; ++i) {
        out.push_char((u8)hex[(data[i] >> 4) & 0x0F])
        out.push_char((u8)hex[data[i] & 0x0F])
    }
    return out
}

/// Decodes an even-length hexadecimal string; fails with `InvalidHex`.
str! hex_decode(const str hex) {
    if (hex.len % 2 != 0) fail EncodingError.InvalidHex
    str out = ""
    for (usize i = 0; i < hex.len; i += 2) {
        const i32 hi = enc_hex_val(hex[i])
        const i32 lo = enc_hex_val(hex[i + 1])
        if (hi < 0 || lo < 0) fail EncodingError.InvalidHex
        out.push_char((u8)((hi << 4) | lo))
    }
    return out
}

static str enc_b64_impl(const str data, const char *alpha, bool pad) {
    str out = ""
    usize i = 0
    while (i < data.len) {
        const u32 a = (u32)data[i]
        const u32 b = (i + 1 < data.len) ? (u32)data[i + 1] : 0u
        const u32 c = (i + 2 < data.len) ? (u32)data[i + 2] : 0u
        const u32 t = (a << 16) | (b << 8) | c
        out.push_char((u8)alpha[(t >> 18) & 0x3F])
        out.push_char((u8)alpha[(t >> 12) & 0x3F])
        if (i + 1 < data.len) out.push_char((u8)alpha[(t >> 6) & 0x3F])
        else if (pad) out.push_char('=')
        if (i + 2 < data.len) out.push_char((u8)alpha[t & 0x3F])
        else if (pad) out.push_char('=')
        i += 3
    }
    return out
}

static i32 enc_b64_val(u8 c, bool url) {
    if (c >= 'A' && c <= 'Z') return (i32)(c - 'A')
    if (c >= 'a' && c <= 'z') return (i32)(c - 'a' + 26)
    if (c >= '0' && c <= '9') return (i32)(c - '0' + 52)
    if (!url && c == '+') return 62
    if (!url && c == '/') return 63
    if (url && c == '-') return 62
    if (url && c == '_') return 63
    return -1
}

static str! enc_b64_dec_impl(const str b64, bool url) {
    str out = ""
    usize n = b64.len
    while (n > 0 && b64[n - 1] == '=') n -= 1
    if (n % 4 == 1) fail EncodingError.InvalidBase64
    usize i = 0
    while (i < n) {
        const i32 v0 = enc_b64_val(b64[i], url)
        const i32 v1 = enc_b64_val(b64[i + 1], url)
        if (v0 < 0 || v1 < 0) fail EncodingError.InvalidBase64
        i32 v2 = 0
        i32 v3 = 0
        const bool has2 = (i + 2 < n)
        const bool has3 = (i + 3 < n)
        if (has2) {
            v2 = enc_b64_val(b64[i + 2], url)
            if (v2 < 0) fail EncodingError.InvalidBase64
        }
        if (has3) {
            v3 = enc_b64_val(b64[i + 3], url)
            if (v3 < 0) fail EncodingError.InvalidBase64
        }
        const u32 t = ((u32)v0 << 18) | ((u32)v1 << 12) |
                      ((u32)v2 << 6) | (u32)v3
        out.push_char((u8)((t >> 16) & 0xFF))
        if (has2) out.push_char((u8)((t >> 8) & 0xFF))
        if (has3) out.push_char((u8)(t & 0xFF))
        i += 4
    }
    return out
}

/// Encodes `data` using standard Base64 (RFC 4648) with `=` padding.
str base64_encode(const str data) {
    return enc_b64_impl(
        data,
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
        true)
}

/// Decodes standard Base64 (RFC 4648); fails with `InvalidBase64`.
str! base64_decode(const str b64) => enc_b64_dec_impl(b64, false)?

/// Encodes `data` using unpadded Base64URL (`-` and `_` alphabet).
str base64url_encode(const str data) {
    return enc_b64_impl(
        data,
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_",
        false)
}

/// Decodes Base64URL input; fails with `InvalidBase64`.
str! base64url_decode(const str b64) => enc_b64_dec_impl(b64, true)?

static bool enc_is_unreserved(u8 c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
           (c >= '0' && c <= '9') || c == '-' || c == '_' ||
           c == '.' || c == '~'
}

/// Percent-encodes bytes outside RFC 3986 unreserved characters.
str url_encode(const str s) {
    const char *hex = "0123456789ABCDEF"
    str out = ""
    for (usize i = 0; i < s.len; ++i) {
        const u8 c = s[i]
        if (enc_is_unreserved(c)) {
            out.push_char(c)
        } else {
            out.push_char('%')
            out.push_char((u8)hex[(c >> 4) & 0x0F])
            out.push_char((u8)hex[c & 0x0F])
        }
    }
    return out
}

/// Decodes percent-encoding and `+` spaces; fails with `InvalidUrl`.
str! url_decode(const str s) {
    str out = ""
    usize i = 0
    while (i < s.len) {
        if (s[i] == '%') {
            if (i + 2 >= s.len) fail EncodingError.InvalidUrl
            const i32 hi = enc_hex_val(s[i + 1])
            const i32 lo = enc_hex_val(s[i + 2])
            if (hi < 0 || lo < 0) fail EncodingError.InvalidUrl
            out.push_char((u8)((hi << 4) | lo))
            i += 3
        } else if (s[i] == '+') {
            out.push_char(' ')
            i += 1
        } else {
            out.push_char(s[i])
            i += 1
        }
    }
    return out
}

test "encoding hex base64 and url roundtrip" {
    str hx = hex_encode("NeoC")
    assert(hx == "4e656f43")
    str hd = hex_decode(hx) catch ""
    assert(hd == "NeoC")

    str b1 = base64_encode("f")
    str b2 = base64_encode("fo")
    str b3 = base64_encode("foo")
    str b6 = base64_encode("foobar")
    assert(b1 == "Zg==" && b2 == "Zm8=")
    assert(b3 == "Zm9v" && b6 == "Zm9vYmFy")
    str bd = base64_decode(b6) catch ""
    assert(bd == "foobar")

    str bu = base64url_encode("a?b/c+d")
    str bud = base64url_decode(bu) catch ""
    assert(bud == "a?b/c+d")

    str ue = url_encode("hi world&x=1")
    assert(ue == "hi%20world%26x%3D1")
    str ud = url_decode(ue) catch ""
    assert(ud == "hi world&x=1")
}
