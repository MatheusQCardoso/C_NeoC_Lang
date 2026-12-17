/* Minimal zero-copy JSON-RPC helpers and URI codec for neoc lsp */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#include <unistd.h>
#else
#include <direct.h>
#endif

include "../str"

void nc_lsp_json_escape(StrBuf *out, const char *s, usize len) {
    nc_sb_append_c(out, '"')
    for (usize i = 0; i < len; ++i) {
        u8 c = (u8)s[i]
        switch (c) {
            case '"': nc_sb_append(out, "\\\""); break
            case '\\': nc_sb_append(out, "\\\\"); break
            case '\b': nc_sb_append(out, "\\b"); break
            case '\f': nc_sb_append(out, "\\f"); break
            case '\n': nc_sb_append(out, "\\n"); break
            case '\r': nc_sb_append(out, "\\r"); break
            case '\t': nc_sb_append(out, "\\t"); break
            default:
                if (c < 0x20) {
                    nc_sb_printf(out, "\\u%04x", (u32)c)
                } else {
                    nc_sb_append_c(out, (char)c)
                }
                break
        }
    }
    nc_sb_append_c(out, '"')
}

void nc_lsp_json_str(StrBuf *out, const char *s) {
    if (s == nil) {
        nc_sb_append(out, "\"\"")
        return
    }
    nc_lsp_json_escape(out, s, strlen(s))
}

static usize lj_ws(const char *s, usize len, usize pos) {
    while (pos < len) {
        char c = s[pos]
        if (c == ' ' || c == '\t' || c == '\r' || c == '\n') pos += 1
        else break
    }
    return pos
}

static usize lj_skip_str(const char *s, usize len, usize pos) {
    if (pos >= len || s[pos] != '"') return pos
    pos += 1
    while (pos < len) {
        if (s[pos] == '\\' && pos + 1 < len) { pos += 2; continue }
        if (s[pos] == '"') return pos + 1
        pos += 1
    }
    return len
}

usize nc_lsp_json_skip(const char *s, usize len, usize pos) {
    pos = lj_ws(s, len, pos)
    if (pos >= len) return len
    char c = s[pos]
    if (c == '"') return lj_skip_str(s, len, pos)
    if (c == '{' || c == '[') {
        char open = c
        char close = (c == '{') ? '}' : ']'
        i32 depth = 1
        pos += 1
        while (pos < len && depth > 0) {
            if (s[pos] == '"') { pos = lj_skip_str(s, len, pos); continue }
            if (s[pos] == open) depth += 1
            else if (s[pos] == close) depth -= 1
            pos += 1
        }
        return pos
    }
    while (pos < len) {
        char ch = s[pos]
        if (ch == ',' || ch == '}' || ch == ']' || ch == ' ' ||
            ch == '\t' || ch == '\r' || ch == '\n') break
        pos += 1
    }
    return pos
}

bool nc_lsp_json_find_key(const char *s, usize len, usize obj_pos,
                          const char *key, usize *vs, usize *ve) {
    usize pos = lj_ws(s, len, obj_pos)
    if (pos >= len || s[pos] != '{') return false
    pos += 1
    usize klen = strlen(key)
    while (pos < len) {
        pos = lj_ws(s, len, pos)
        if (pos >= len || s[pos] == '}') return false
        if (s[pos] == ',') { pos += 1; continue }
        if (s[pos] != '"') return false
        usize ks = pos + 1
        usize ke = lj_skip_str(s, len, pos)
        if (ke == pos || ke > len) return false
        usize kactual = (ke > ks) ? (ke - ks - 1) : 0
        bool match = (kactual == klen && memcmp(s + ks, key, klen) == 0)
        pos = lj_ws(s, len, ke)
        if (pos >= len || s[pos] != ':') return false
        pos = lj_ws(s, len, pos + 1)
        usize end = nc_lsp_json_skip(s, len, pos)
        if (match) {
            if (vs != nil) *vs = pos
            if (ve != nil) *ve = end
            return true
        }
        pos = end
    }
    return false
}

static i32 lj_hex(char c) {
    if (c >= '0' && c <= '9') return (i32)(c - '0')
    if (c >= 'a' && c <= 'f') return (i32)(c - 'a' + 10)
    if (c >= 'A' && c <= 'F') return (i32)(c - 'A' + 10)
    return -1
}

static void lj_append_utf8(StrBuf *out, u32 cp) {
    if (cp <= 0x7F) {
        nc_sb_append_c(out, (char)cp)
    } else if (cp <= 0x7FF) {
        nc_sb_append_c(out, (char)(0xC0 | (cp >> 6)))
        nc_sb_append_c(out, (char)(0x80 | (cp & 0x3F)))
    } else if (cp <= 0xFFFF) {
        nc_sb_append_c(out, (char)(0xE0 | (cp >> 12)))
        nc_sb_append_c(out, (char)(0x80 | ((cp >> 6) & 0x3F)))
        nc_sb_append_c(out, (char)(0x80 | (cp & 0x3F)))
    } else {
        nc_sb_append_c(out, (char)(0xF0 | (cp >> 18)))
        nc_sb_append_c(out, (char)(0x80 | ((cp >> 12) & 0x3F)))
        nc_sb_append_c(out, (char)(0x80 | ((cp >> 6) & 0x3F)))
        nc_sb_append_c(out, (char)(0x80 | (cp & 0x3F)))
    }
}

bool nc_lsp_json_unquote(const char *s, usize start, usize end, StrBuf *out) {
    nc_sb_clear(out)
    if (start >= end || s[start] != '"') return false
    usize i = start + 1
    usize lim = (end > i && s[end - 1] == '"') ? (end - 1) : end
    while (i < lim) {
        if (s[i] != '\\') {
            nc_sb_append_c(out, s[i])
            i += 1
            continue
        }
        i += 1
        if (i >= lim) break
        char e = s[i]
        i += 1
        switch (e) {
            case '"': nc_sb_append_c(out, '"'); break
            case '\\': nc_sb_append_c(out, '\\'); break
            case '/': nc_sb_append_c(out, '/'); break
            case 'b': nc_sb_append_c(out, '\b'); break
            case 'f': nc_sb_append_c(out, '\f'); break
            case 'n': nc_sb_append_c(out, '\n'); break
            case 'r': nc_sb_append_c(out, '\r'); break
            case 't': nc_sb_append_c(out, '\t'); break
            case 'u':
                if (i + 4 <= lim) {
                    i32 h0 = lj_hex(s[i])
                    i32 h1 = lj_hex(s[i + 1])
                    i32 h2 = lj_hex(s[i + 2])
                    i32 h3 = lj_hex(s[i + 3])
                    if (h0 >= 0 && h1 >= 0 && h2 >= 0 && h3 >= 0) {
                        u32 cp = (u32)((h0 << 12) | (h1 << 8) |
                                       (h2 << 4) | h3)
                        lj_append_utf8(out, cp)
                        i += 4
                        break
                    }
                }
                nc_sb_append_c(out, 'u')
                break
            default:
                nc_sb_append_c(out, e)
                break
        }
    }
    return true
}

bool nc_lsp_json_int(const char *s, usize start, usize end, i64 *out) {
    usize i = start
    if (i >= end) return false
    bool neg = false
    if (s[i] == '-') { neg = true; i += 1 }
    if (i >= end || s[i] < '0' || s[i] > '9') return false
    i64 val = 0
    while (i < end && s[i] >= '0' && s[i] <= '9') {
        val = val * 10 + (i64)(s[i] - '0')
        i += 1
    }
    if (out != nil) *out = neg ? -val : val
    return true
}

bool nc_lsp_json_raw_id(const char *s, usize len, StrBuf *out) {
    nc_sb_clear(out)
    usize vs = 0
    usize ve = 0
    if (!nc_lsp_json_find_key(s, len, 0, "id", &vs, &ve)) return false
    if (ve <= vs) return false
    nc_sb_append_n(out, s + vs, ve - vs)
    return true
}

bool nc_lsp_json_array_first(const char *s, usize start, usize end,
                             usize *es, usize *ee) {
    usize pos = lj_ws(s, end, start)
    if (pos >= end || s[pos] != '[') return false
    pos = lj_ws(s, end, pos + 1)
    if (pos >= end || s[pos] == ']') return false
    usize item_end = nc_lsp_json_skip(s, end, pos)
    if (item_end <= pos) return false
    if (es != nil) *es = pos
    if (ee != nil) *ee = item_end
    return true
}

static bool lj_is_alpha(char c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

void nc_lsp_norm_path(const char *path, StrBuf *out) {
    nc_sb_clear(out)
    const char *segs[64]
    usize slens[64]
    usize sc = 0
    bool is_abs = (path[0] == '/')
    const char *p = path
    while (*p != '\0') {
        while (*p == '/' || *p == '\\') p += 1
        if (*p == '\0') break
        const char *st = p
        while (*p != '\0' && *p != '/' && *p != '\\') p += 1
        usize n = (usize)(p - st)
        if (n == 1 && st[0] == '.') continue
        if (n == 2 && st[0] == '.' && st[1] == '.') {
            if (sc > 0) sc -= 1
            continue
        }
        if (sc < 64) {
            segs[sc] = st
            slens[sc] = n
            sc += 1
        }
    }
    if (is_abs) nc_sb_append_c(out, '/')
    for (usize i = 0; i < sc; ++i) {
        if (i > 0) nc_sb_append_c(out, '/')
        nc_sb_append_n(out, segs[i], slens[i])
    }
    if (out->len == 0) nc_sb_append_c(out, '.')
}

void nc_lsp_uri_to_path(const char *uri, StrBuf *out) {
    nc_sb_clear(out)
    const char *p = uri
    if (strncmp(p, "file://", 7) == 0) {
        p += 7
        if (p[0] == '/' && lj_is_alpha(p[1]) && p[2] == ':') {
            p += 1
        }
    }
    while (*p != '\0') {
        if (p[0] == '%' && p[1] != '\0' && p[2] != '\0') {
            i32 hi = lj_hex(p[1])
            i32 lo = lj_hex(p[2])
            if (hi >= 0 && lo >= 0) {
                nc_sb_append_c(out, (char)((hi << 4) | lo))
                p += 3
                continue
            }
        }
        nc_sb_append_c(out, *p)
        p += 1
    }
}

void nc_lsp_path_to_uri(const char *path, StrBuf *out) {
    StrBuf abs
    StrBuf norm
    nc_sb_init(&abs)
    nc_sb_init(&norm)
    bool is_abs = (path[0] == '/' ||
                   (lj_is_alpha(path[0]) && path[1] == ':'))
    if (is_abs) {
        nc_sb_append(&abs, path)
    } else {
        char cwd[1024]
        char *gw = nil
#ifdef _WIN32
        gw = _getcwd(cwd, 1024)
#else
        gw = getcwd(cwd, 1024)
#endif
        if (gw != nil) {
            nc_sb_printf(&abs, "%s/%s", cwd, path)
        } else {
            nc_sb_append(&abs, path)
        }
    }
    nc_lsp_norm_path(nc_sb_cstr(&abs), &norm)
    const char *np = nc_sb_cstr(&norm)
    nc_sb_clear(out)
    nc_sb_append(out, "file://")
    if (np[0] != '/') nc_sb_append_c(out, '/')
    for (usize i = 0; i < norm.len; ++i) {
        u8 c = (u8)np[i]
        if (c == '\\') {
            nc_sb_append_c(out, '/')
        } else if (c == ' ' || c == '%' || c == '#' || c == '?') {
            nc_sb_printf(out, "%%%02X", (u32)c)
        } else {
            nc_sb_append_c(out, (char)c)
        }
    }
    nc_sb_free(&abs)
    nc_sb_free(&norm)
}
