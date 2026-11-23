/* Pure-NeoC RFC 8259 JSON parser and serializer (include <neo::json>) */

enum JsonError : Error {
    UnexpectedEof,
    UnexpectedChar,
    InvalidEscape,
    InvalidNumber,
    MaxDepth,
    OutOfMemory,
}

enum JsonKind : u8 {
    Null,
    Bool,
    Number,
    String,
    Array,
    Object,
}

struct JsonValue {
    JsonKind kind
    bool b
    f64 n
    str s
    str *keys
    JsonValue **items
    usize len
    usize cap
}

static str json_clone_str(const str src) {
    str out = ""
    for (usize i = 0; i < src.len; ++i) out.push_char(src[i])
    return out
}

static JsonValue*! json_alloc(JsonKind kind) {
    JsonValue *v = calloc<JsonValue>(1) catch { fail JsonError.OutOfMemory }
    v->kind = kind
    return v
}

/// Allocates a JSON `null` node; release with `json_free()`.
JsonValue*! json_null() {
    JsonValue *v = json_alloc(.Null)?
    return v
}

/// Allocates a JSON boolean node; release with `json_free()`.
JsonValue*! json_bool(bool b) {
    JsonValue *v = json_alloc(.Bool)?
    v->b = b
    return v
}

/// Allocates a JSON number node; release with `json_free()`.
JsonValue*! json_num(f64 n) {
    JsonValue *v = json_alloc(.Number)?
    v->n = n
    return v
}

/// Allocates a JSON string node owning a copy of `s`; call `json_free()`.
JsonValue*! json_str(const str s) {
    JsonValue *v = json_alloc(.String)?
    v->s = json_clone_str(s)
    return v
}

/// Allocates an empty JSON array node; release with `json_free()`.
JsonValue*! json_arr() {
    JsonValue *v = json_alloc(.Array)?
    return v
}
/// Allocates an empty JSON object node; release with `json_free()`.
JsonValue*! json_obj() {
    JsonValue *v = json_alloc(.Object)?
    return v
}

/// Recursively frees child nodes and owned buffers (does not free `self`).
void JsonValue.free() {
    if (self.kind == .String) {
        self.s.free()
    } else if (self.kind == .Array) {
        for (usize i = 0; i < self.len; ++i) {
            if (self.items[i] != nil) {
                self.items[i]->free()
                free(self.items[i])
            }
        }
        if (self.items != nil) free(self.items)
    } else if (self.kind == .Object) {
        for (usize i = 0; i < self.len; ++i) {
            self.keys[i].free()
            if (self.items[i] != nil) {
                self.items[i]->free()
                free(self.items[i])
            }
        }
        if (self.keys != nil) free(self.keys)
        if (self.items != nil) free(self.items)
    }
    self.keys = nil
    self.items = nil
    self.len = 0
    self.cap = 0
}

/// Recursively frees a heap-allocated `JsonValue` tree (safe on `nil`).
void json_free(JsonValue *v) {
    if (v == nil) return
    v->free()
    free(v)
}

/// Appends `item` to an array node, taking ownership of `item`.
void! JsonValue.push(JsonValue *item) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        JsonValue **ni = malloc<JsonValue *>(ncap) catch {
            fail JsonError.OutOfMemory
        }
        if (self.len > 0 && self.items != nil) {
            memcpy(ni, self.items, self.len * sizeof(JsonValue *))
        }
        if (self.items != nil) free(self.items)
        self.items = ni
        self.cap = ncap
    }
    self.items[self.len] = item
    self.len += 1
}

/// Sets `key` to `val` on an object node (clones `key`, frees replaced value).
void! JsonValue.set(const str key, JsonValue *val) {
    for (usize i = 0; i < self.len; ++i) {
        if (self.keys[i] == key) {
            json_free(self.items[i])
            self.items[i] = val
            return
        }
    }
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        str *nk = calloc<str>(ncap) catch { fail JsonError.OutOfMemory }
        JsonValue **ni = malloc<JsonValue *>(ncap) catch {
            free(nk)
            fail JsonError.OutOfMemory
        }
        if (self.len > 0) {
            memcpy(nk, self.keys, self.len * sizeof(str))
            memcpy(ni, self.items, self.len * sizeof(JsonValue *))
        }
        if (self.keys != nil) free(self.keys)
        if (self.items != nil) free(self.items)
        self.keys = nk
        self.items = ni
        self.cap = ncap
    }
    self.keys[self.len] = json_clone_str(key)
    self.items[self.len] = val
    self.len += 1
}

/// Looks up `key` on an object node; returns `nil` if absent or not an object.
JsonValue* JsonValue.get(const str key) {
    if (self.kind != .Object) return nil
    for (usize i = 0; i < self.len; ++i) {
        if (self.keys[i] == key) return self.items[i]
    }
    return nil
}

/// Returns element `idx` of an array node, or `nil` if OOB or not an array.
JsonValue* JsonValue.at(usize idx) {
    if (self.kind != .Array || idx >= self.len) return nil
    return self.items[idx]
}

/// Returns a borrowed view of string value, or `""` if not `.String`.
str JsonValue.as_str() {
    if (self.kind != .String) return ""
    return self.s[0..<self.s.len]
}
/// Returns the numeric value, or `0.0` if not `.Number`.
f64 JsonValue.as_num() => (self.kind == .Number) ? self.n : 0.0
/// Returns the boolean value, or `false` if not `.Bool`.
bool JsonValue.as_bool() => (self.kind == .Bool) ? self.b : false

struct JsonParser {
    str src
    usize pos
    i32 depth
}

static void jp_ws(JsonParser *p) {
    while (p->pos < p->src.len) {
        const u8 c = p->src[p->pos]
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r') p->pos += 1
        else break
    }
}

static i32 jp_hex4(JsonParser *p) {
    if (p->pos + 4 > p->src.len) return -1
    i32 v = 0
    for (usize i = 0; i < 4; ++i) {
        const u8 c = p->src[p->pos + i]
        if (c >= '0' && c <= '9') v = v * 16 + (i32)(c - '0')
        else if (c >= 'a' && c <= 'f') v = v * 16 + (i32)(c - 'a' + 10)
        else if (c >= 'A' && c <= 'F') v = v * 16 + (i32)(c - 'A' + 10)
        else return -1
    }
    p->pos += 4
    return v
}

static void jp_push_utf8(str *out, u32 cp) {
    if (cp < 0x80) {
        out->push_char((u8)cp)
    } else if (cp < 0x800) {
        out->push_char((u8)(0xC0 | (cp >> 6)))
        out->push_char((u8)(0x80 | (cp & 0x3F)))
    } else if (cp < 0x10000) {
        out->push_char((u8)(0xE0 | (cp >> 12)))
        out->push_char((u8)(0x80 | ((cp >> 6) & 0x3F)))
        out->push_char((u8)(0x80 | (cp & 0x3F)))
    } else {
        out->push_char((u8)(0xF0 | (cp >> 18)))
        out->push_char((u8)(0x80 | ((cp >> 12) & 0x3F)))
        out->push_char((u8)(0x80 | ((cp >> 6) & 0x3F)))
        out->push_char((u8)(0x80 | (cp & 0x3F)))
    }
}

static str! jp_parse_raw_str(JsonParser *p) {
    if (p->pos >= p->src.len || p->src[p->pos] != '"') {
        fail JsonError.UnexpectedChar
    }
    p->pos += 1
    str out = ""
    while (p->pos < p->src.len) {
        const u8 c = p->src[p->pos]
        p->pos += 1
        if (c == '"') return out
        if (c < 0x20) {
            fail JsonError.UnexpectedChar
        }
        if (c != '\\') {
            out.push_char(c)
            continue
        }
        if (p->pos >= p->src.len) {
            fail JsonError.UnexpectedEof
        }
        const u8 e = p->src[p->pos]
        p->pos += 1
        if (e == '"') out.push_char('"')
        else if (e == '\\') out.push_char('\\')
        else if (e == '/') out.push_char('/')
        else if (e == 'b') out.push_char(8)
        else if (e == 'f') out.push_char(12)
        else if (e == 'n') out.push_char('\n')
        else if (e == 'r') out.push_char('\r')
        else if (e == 't') out.push_char('\t')
        else if (e == 'u') {
            const i32 hi = jp_hex4(p)
            if (hi < 0) fail JsonError.InvalidEscape
            u32 cp = (u32)hi
            if (cp >= 0xD800 && cp <= 0xDBFF) {
                if (p->pos + 2 > p->src.len || p->src[p->pos] != '\\' ||
                    p->src[p->pos + 1] != 'u') {
                    fail JsonError.InvalidEscape
                }
                p->pos += 2
                const i32 lo = jp_hex4(p)
                if (lo < 0xDC00 || lo > 0xDFFF) {
                    fail JsonError.InvalidEscape
                }
                cp = 0x10000 + (((cp - 0xD800) << 10) | ((u32)lo - 0xDC00))
            } else if (cp >= 0xDC00 && cp <= 0xDFFF) {
                fail JsonError.InvalidEscape
            }
            jp_push_utf8(&out, cp)
        } else {
            fail JsonError.InvalidEscape
        }
    }
    fail JsonError.UnexpectedEof
}

static bool jp_is_digit(u8 c) => c >= '0' && c <= '9'

static JsonValue*! jp_parse_num(JsonParser *p) {
    const usize start = p->pos
    if (p->pos < p->src.len && p->src[p->pos] == '-') p->pos += 1
    if (p->pos >= p->src.len || !jp_is_digit(p->src[p->pos])) {
        fail JsonError.InvalidNumber
    }
    if (p->src[p->pos] == '0') {
        p->pos += 1
    } else {
        while (p->pos < p->src.len && jp_is_digit(p->src[p->pos])) p->pos += 1
    }
    if (p->pos < p->src.len && p->src[p->pos] == '.') {
        p->pos += 1
        if (p->pos >= p->src.len || !jp_is_digit(p->src[p->pos])) {
            fail JsonError.InvalidNumber
        }
        while (p->pos < p->src.len && jp_is_digit(p->src[p->pos])) p->pos += 1
    }
    if (p->pos < p->src.len &&
        (p->src[p->pos] == 'e' || p->src[p->pos] == 'E')) {
        p->pos += 1
        if (p->pos < p->src.len &&
            (p->src[p->pos] == '+' || p->src[p->pos] == '-')) {
            p->pos += 1
        }
        if (p->pos >= p->src.len || !jp_is_digit(p->src[p->pos])) {
            fail JsonError.InvalidNumber
        }
        while (p->pos < p->src.len && jp_is_digit(p->src[p->pos])) p->pos += 1
    }
    char[64] buf = {0}
    const usize len = p->pos - start
    if (len >= 63) fail JsonError.InvalidNumber
    memcpy(buf, p->src.ptr + start, len)
    char *endp = nil
    const f64 val = strtod(buf, &endp)
    JsonValue *out = json_num(val)?
    return out
}

static bool jp_match_lit(JsonParser *p, const str lit) {
    if (p->pos + lit.len > p->src.len) return false
    if (memcmp(p->src.ptr + p->pos, lit.ptr, lit.len) != 0) return false
    p->pos += lit.len
    return true
}

static JsonValue*! jp_parse_value(JsonParser *p) {
    jp_ws(p)
    if (p->pos >= p->src.len) fail JsonError.UnexpectedEof
    const u8 c = p->src[p->pos]
    if (c == 'n') {
        if (!jp_match_lit(p, "null")) fail JsonError.UnexpectedChar
        JsonValue *v = json_null()?
        return v
    }
    if (c == 't') {
        if (!jp_match_lit(p, "true")) fail JsonError.UnexpectedChar
        JsonValue *v = json_bool(true)?
        return v
    }
    if (c == 'f') {
        if (!jp_match_lit(p, "false")) fail JsonError.UnexpectedChar
        JsonValue *v = json_bool(false)?
        return v
    }
    if (c == '"') {
        str raw = jp_parse_raw_str(p)?
        JsonValue *v = json_str(raw)?
        return v
    }
    if (c == '[') {
        if (p->depth >= 256) fail JsonError.MaxDepth
        p->depth += 1
        p->pos += 1
        JsonValue *arr = json_arr()?
        jp_ws(p)
        if (p->pos < p->src.len && p->src[p->pos] == ']') {
            p->pos += 1
            p->depth -= 1
            return arr
        }
        while (true) {
            JsonValue *elem = jp_parse_value(p) catch {
                json_free(arr)
                fail JsonError.UnexpectedChar
            }
            arr->push(elem) catch {
                json_free(elem)
                json_free(arr)
                fail JsonError.OutOfMemory
            }
            jp_ws(p)
            if (p->pos >= p->src.len) {
                json_free(arr)
                fail JsonError.UnexpectedEof
            }
            if (p->src[p->pos] == ',') {
                p->pos += 1
            } else if (p->src[p->pos] == ']') {
                p->pos += 1
                p->depth -= 1
                return arr
            } else {
                json_free(arr)
                fail JsonError.UnexpectedChar
            }
        }
    }
    if (c == '{') {
        if (p->depth >= 256) fail JsonError.MaxDepth
        p->depth += 1
        p->pos += 1
        JsonValue *obj = json_obj()?
        jp_ws(p)
        if (p->pos < p->src.len && p->src[p->pos] == '}') {
            p->pos += 1
            p->depth -= 1
            return obj
        }
        while (true) {
            jp_ws(p)
            str key = jp_parse_raw_str(p) catch {
                json_free(obj)
                fail JsonError.UnexpectedChar
            }
            jp_ws(p)
            if (p->pos >= p->src.len || p->src[p->pos] != ':') {
                json_free(obj)
                fail JsonError.UnexpectedChar
            }
            p->pos += 1
            JsonValue *val = jp_parse_value(p) catch {
                json_free(obj)
                fail JsonError.UnexpectedChar
            }
            obj->set(key, val) catch {
                json_free(val)
                json_free(obj)
                fail JsonError.OutOfMemory
            }
            jp_ws(p)
            if (p->pos >= p->src.len) {
                json_free(obj)
                fail JsonError.UnexpectedEof
            }
            if (p->src[p->pos] == ',') {
                p->pos += 1
            } else if (p->src[p->pos] == '}') {
                p->pos += 1
                p->depth -= 1
                return obj
            } else {
                json_free(obj)
                fail JsonError.UnexpectedChar
            }
        }
    }
    if (c == '-' || jp_is_digit(c)) {
        JsonValue *v = jp_parse_num(p)?
        return v
    }
    fail JsonError.UnexpectedChar
}

/// Parses RFC 8259 JSON (escapes + `\uXXXX` surrogates); call `json_free()`.
JsonValue*! json_parse(const str input) {
    JsonParser p = JsonParser{ .src = input, .pos = 0, .depth = 0 }
    JsonValue *root = jp_parse_value(&p)?
    jp_ws(&p)
    if (p.pos != p.src.len) {
        json_free(root)
        fail JsonError.UnexpectedChar
    }
    return root
}

static void json_write_escaped(str *out, const str s) {
    const str hex = "0123456789abcdef"
    out->push_char('"')
    for (usize i = 0; i < s.len; ++i) {
        const u8 c = s[i]
        if (c == '"') out->push_str("\\\"")
        else if (c == '\\') out->push_str("\\\\")
        else if (c == 8) out->push_str("\\b")
        else if (c == 12) out->push_str("\\f")
        else if (c == '\n') out->push_str("\\n")
        else if (c == '\r') out->push_str("\\r")
        else if (c == '\t') out->push_str("\\t")
        else if (c < 0x20) {
            out->push_str("\\u00")
            out->push_char(hex[(c >> 4) & 0xF])
            out->push_char(hex[c & 0xF])
        } else {
            out->push_char(c)
        }
    }
    out->push_char('"')
}

static void json_write_val(str *out, const JsonValue *v) {
    if (v == nil || v->kind == .Null) {
        out->push_str("null")
    } else if (v->kind == .Bool) {
        out->push_str(v->b ? "true" : "false")
    } else if (v->kind == .Number) {
        char[64] buf = {0}
        if (floor(v->n) == v->n && fabs(v->n) < 9007199254740992.0) {
            snprintf(buf, 64, "%lld", (long long)v->n)
        } else {
            snprintf(buf, 64, "%.17g", v->n)
        }
        const usize n = strlen(buf)
        for (usize i = 0; i < n; ++i) out->push_char((u8)buf[i])
    } else if (v->kind == .String) {
        json_write_escaped(out, v->s)
    } else if (v->kind == .Array) {
        out->push_char('[')
        for (usize i = 0; i < v->len; ++i) {
            if (i > 0) out->push_char(',')
            json_write_val(out, v->items[i])
        }
        out->push_char(']')
    } else if (v->kind == .Object) {
        out->push_char('{')
        for (usize i = 0; i < v->len; ++i) {
            if (i > 0) out->push_char(',')
            json_write_escaped(out, v->keys[i])
            out->push_char(':')
            json_write_val(out, v->items[i])
        }
        out->push_char('}')
    }
}

/// Serializes this value tree to compact RFC 8259 JSON text.
str JsonValue.stringify() {
    str out = ""
    json_write_val(&out, self)
    return out
}

test "json parse stringify escapes and nested access" {
    const str sample = (
        "{\"name\":\"NeoC\",\"ver\":1,\"ok\":true,"
        "\"nil\":null,\"arr\":[1,2,\"a\\nb\\u0041\"],"
        "\"sym\":\"\\uD83D\\uDE00\"}"
    )
    JsonValue *root = json_parse(sample) catch { assert(false) }
    defer json_free(root)

    assert(root->get("name")->as_str() == "NeoC")
    assert(root->get("ver")->as_num() == 1.0)
    assert(root->get("ok")->as_bool() == true)
    assert(root->get("nil")->kind == .Null)
    assert(root->get("arr")->at(2)->as_str() == "a\nbA")
    assert(root->get("sym")->as_str().len == 4)

    str dumped = root->stringify()
    JsonValue *roundtrip = json_parse(dumped) catch { assert(false) }
    defer json_free(roundtrip)
    assert(roundtrip->get("name")->as_str() == "NeoC")
    assert(roundtrip->get("arr")->at(0)->as_num() == 1.0)

    bool err = false
    JsonValue *bad = json_parse("[1,2,]") catch {
        err = true
        nil
    }
    json_free(bad)
    assert(err)
}
