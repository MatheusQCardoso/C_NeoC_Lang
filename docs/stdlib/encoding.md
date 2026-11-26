# `neo::encoding`

```nc
include <neo::encoding>
```

Hexadecimal, standard Base64 (RFC 4648), unpadded Base64URL, and URL percent-encoding codecs.

## Errors

```nc
enum EncodingError : Error {
    InvalidHex,
    InvalidBase64,
    InvalidUrl,
}
```

## Functions

| Signature | Description |
| --- | --- |
| `str hex_encode(const str data)` | Encodes raw bytes as lowercase hexadecimal. |
| `str! hex_decode(const str hex)` | Decodes an even-length hex string; fails with `InvalidHex`. |
| `str base64_encode(const str data)` | Encodes `data` as standard padded Base64. |
| `str! base64_decode(const str b64)` | Decodes standard Base64; fails with `InvalidBase64`. |
| `str base64url_encode(const str data)` | Encodes `data` as unpadded Base64URL (`-`/`_`). |
| `str! base64url_decode(const str b64)` | Decodes Base64URL; fails with `InvalidBase64`. |
| `str url_encode(const str s)` | Percent-encodes bytes outside RFC 3986 unreserved characters. |
| `str! url_decode(const str s)` | Decodes `%XX` escapes and `+` as spaces; fails with `InvalidUrl`. |

## Example

```nc
include <neo::encoding>

i32 main(void) {
    str b64 = base64_encode("NeoC")
    str orig = base64_decode(b64) catch return 1
    assert(orig == "NeoC")
    return 0
}
```
