/* NeoC self-hosted string view, intern table, and StrBuf */

include "arena"

struct StrView {
    const char *ptr
    usize len
}

struct InternEntry {
    const char *s
    usize len
    u64 hash
}

struct InternTable {
    Arena *arena
    InternEntry *entries
    usize cap
    usize count
}

struct StrBuf {
    char *data
    usize len
    usize cap
}

static u64 nc_hash_bytes(const char *s, usize len) {
    u64 h = 14695981039346656037ULL
    for (usize i = 0; i < len; ++i) {
        h ^= (u8)s[i]
        h *= 1099511628211ULL
    }
    return h
}

StrView nc_sv_from_cstr(const char *s) {
    if (s == nil) return StrView{ .ptr = "", .len = 0 }
    return StrView{ .ptr = s, .len = strlen(s) }
}

bool nc_sv_eq(StrView a, StrView b) {
    if (a.len != b.len) return false
    return a.len == 0 || memcmp(a.ptr, b.ptr, a.len) == 0
}

static void nc_intern_grow(InternTable *t) {
    usize new_cap = t->cap ? t->cap * 2 : 128
    InternEntry *ne = (InternEntry *)calloc(new_cap, sizeof(InternEntry))
    if (ne == nil) {
        fprintf(stderr, "neoc: fatal: out of memory in intern table\n")
        exit(1)
    }
    usize mask = new_cap - 1
    for (usize i = 0; i < t->cap; ++i) {
        if (t->entries[i].s == nil) continue
        usize idx = (usize)t->entries[i].hash & mask
        while (ne[idx].s != nil) {
            idx = (idx + 1) & mask
        }
        ne[idx] = t->entries[i]
    }
    free(t->entries)
    t->entries = ne
    t->cap = new_cap
}

void nc_intern_init(InternTable *t, Arena *a) {
    t->arena = a
    t->entries = nil
    t->cap = 0
    t->count = 0
}

void nc_intern_free(InternTable *t) {
    free(t->entries)
    t->entries = nil
    t->cap = 0
    t->count = 0
}

const char *nc_intern_n(InternTable *t, const char *s, usize len) {
    if (t->count * 10 >= t->cap * 7) {
        nc_intern_grow(t)
    }
    u64 h = nc_hash_bytes(s, len)
    usize mask = t->cap - 1
    usize idx = (usize)h & mask
    while (t->entries[idx].s != nil) {
        InternEntry *e = &t->entries[idx]
        if (e->hash == h && e->len == len &&
            (len == 0 || memcmp(e->s, s, len) == 0)) {
            return e->s
        }
        idx = (idx + 1) & mask
    }
    char *copy = nc_arena_strdup(t->arena, s, len)
    t->entries[idx].s = copy
    t->entries[idx].len = len
    t->entries[idx].hash = h
    t->count += 1
    return copy
}

const char *nc_intern_cstr(InternTable *t, const char *s) {
    return nc_intern_n(t, s, strlen(s))
}

void nc_sb_init(StrBuf *b) {
    b->data = nil
    b->len = 0
    b->cap = 0
}

void nc_sb_free(StrBuf *b) {
    free(b->data)
    b->data = nil
    b->len = 0
    b->cap = 0
}

void nc_sb_clear(StrBuf *b) {
    b->len = 0
    if (b->data != nil) {
        b->data[0] = '\0'
    }
}

void nc_sb_reserve(StrBuf *b, usize extra) {
    usize need = b->len + extra + 1
    if (need <= b->cap) return
    usize new_cap = b->cap ? b->cap * 2 : 128
    while (new_cap < need) {
        new_cap *= 2
    }
    char *nd = (char *)realloc(b->data, new_cap)
    if (nd == nil) {
        fprintf(stderr, "neoc: fatal: out of memory in StrBuf\n")
        exit(1)
    }
    b->data = nd
    b->cap = new_cap
}

void nc_sb_append_n(StrBuf *b, const char *s, usize len) {
    if (len == 0) return
    nc_sb_reserve(b, len)
    memcpy(b->data + b->len, s, len)
    b->len += len
    b->data[b->len] = '\0'
}

void nc_sb_append(StrBuf *b, const char *s) {
    if (s != nil) {
        nc_sb_append_n(b, s, strlen(s))
    }
}

void nc_sb_append_c(StrBuf *b, char c) {
    nc_sb_reserve(b, 1)
    b->data[b->len] = c
    b->len += 1
    b->data[b->len] = '\0'
}

void nc_sb_printf(StrBuf *b, const char *fmt, ...) {
    va_list ap
    va_list ap2
    va_start(ap, fmt)
    va_copy(ap2, ap)

    if (b->data != nil && b->cap - b->len >= 64) {
        usize avail = b->cap - b->len
        i32 need = vsnprintf(b->data + b->len, avail, fmt, ap)
        va_end(ap)
        if (need >= 0 && (usize)need < avail) {
            b->len += (usize)need
            va_end(ap2)
            return
        }
        if (need > 0) {
            nc_sb_reserve(b, (usize)need)
            vsnprintf(b->data + b->len, (usize)need + 1, fmt, ap2)
            b->len += (usize)need
        }
        va_end(ap2)
        return
    }

    char tmp[256]
    i32 need = vsnprintf(tmp, 256, fmt, ap)
    va_end(ap)
    if (need > 0) {
        if ((usize)need < 256) {
            nc_sb_append_n(b, tmp, (usize)need)
        } else {
            nc_sb_reserve(b, (usize)need)
            vsnprintf(b->data + b->len, (usize)need + 1, fmt, ap2)
            b->len += (usize)need
        }
    }
    va_end(ap2)
}

const char *nc_sb_cstr(StrBuf *b) {
    if (b->data == nil) return ""
    return b->data
}

test "nc str intern and buf" {
    Arena a
    InternTable it
    StrBuf sb
    nc_arena_init(&a, 0)
    nc_intern_init(&it, &a)
    nc_sb_init(&sb)
    defer {
        nc_sb_free(&sb)
        nc_intern_free(&it)
        nc_arena_free(&a)
    }
    const char *p1 = nc_intern_cstr(&it, "hello")
    const char *p2 = nc_intern_cstr(&it, "hello")
    assert(p1 == p2)
    nc_sb_printf(&sb, "%s=%d", p1, 42)
    assert(strcmp(nc_sb_cstr(&sb), "hello=42") == 0)
    nc_sb_clear(&sb)
    nc_sb_printf(&sb, "%0300d", 7)
    assert(sb.len == 300 && sb.data[299] == '7')
}
