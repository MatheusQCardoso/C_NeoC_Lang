#include "str.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint64_t hash_bytes(const char *s, size_t len)
{
    uint64_t h = 14695981039346656037ull;
    for (size_t i = 0; i < len; ++i) {
        h ^= (unsigned char)s[i];
        h *= 1099511628211ull;
    }
    return h;
}

StrView sv_from_cstr(const char *s)
{
    StrView v;
    v.ptr = s ? s : "";
    v.len = s ? strlen(s) : 0u;
    return v;
}

bool sv_eq(StrView a, StrView b)
{
    if (a.len != b.len) {
        return false;
    }
    return a.len == 0u || memcmp(a.ptr, b.ptr, a.len) == 0;
}

bool sv_eq_cstr(StrView a, const char *s)
{
    return sv_eq(a, sv_from_cstr(s));
}

uint64_t sv_hash64(StrView v)
{
    return hash_bytes(v.ptr, v.len);
}

static void intern_grow(InternTable *t)
{
    size_t new_cap = t->cap ? t->cap * 2u : 128u;
    InternEntry *ne = (InternEntry *)calloc(new_cap, sizeof(InternEntry));
    if (!ne) {
        fprintf(stderr, "neoc: fatal: out of memory in intern table\n");
        exit(EXIT_FAILURE);
    }

    size_t mask = new_cap - 1u;
    for (size_t i = 0; i < t->cap; ++i) {
        if (!t->entries[i].str) {
            continue;
        }
        size_t idx = (size_t)t->entries[i].hash & mask;
        while (ne[idx].str) {
            idx = (idx + 1u) & mask;
        }
        ne[idx] = t->entries[i];
    }

    free(t->entries);
    t->entries = ne;
    t->cap = new_cap;
}

void intern_init(InternTable *t, Arena *arena)
{
    t->arena = arena;
    t->entries = NULL;
    t->cap = 0;
    t->count = 0;
}

void intern_free(InternTable *t)
{
    free(t->entries);
    t->entries = NULL;
    t->cap = 0;
    t->count = 0;
}

const char *intern_n(InternTable *t, const char *s, size_t len)
{
    if (t->count * 10u >= t->cap * 7u) {
        intern_grow(t);
    }

    uint64_t h = hash_bytes(s, len);
    size_t mask = t->cap - 1u;
    size_t idx = (size_t)h & mask;

    while (t->entries[idx].str) {
        InternEntry *e = &t->entries[idx];
        if (e->hash == h && e->len == len &&
            (len == 0u || memcmp(e->str, s, len) == 0)) {
            return e->str;
        }
        idx = (idx + 1u) & mask;
    }

    char *copy = arena_strdup(t->arena, s, len);
    t->entries[idx].str = copy;
    t->entries[idx].len = len;
    t->entries[idx].hash = h;
    t->count++;
    return copy;
}

const char *intern_cstr(InternTable *t, const char *s)
{
    return intern_n(t, s, strlen(s));
}

static inline char *sb_buf(StrBuf *b)
{
    return b->data ? b->data : b->sbo;
}

static inline size_t sb_cap(const StrBuf *b)
{
    return b->data ? b->cap : SB_INLINE_CAP;
}

void sb_init(StrBuf *b)
{
    b->data = NULL;
    b->len = 0;
    b->cap = 0;
    b->sbo[0] = '\0';
}

void sb_free(StrBuf *b)
{
    free(b->data);
    b->data = NULL;
    b->len = 0;
    b->cap = 0;
    b->sbo[0] = '\0';
}

void sb_clear(StrBuf *b)
{
    b->len = 0;
    sb_buf(b)[0] = '\0';
}

void sb_reserve(StrBuf *b, size_t extra)
{
    size_t need = b->len + extra + 1u;
    size_t cur = sb_cap(b);
    if (need <= cur) {
        return;
    }
    size_t new_cap = cur * 2u;
    while (new_cap < need) {
        new_cap *= 2u;
    }
    char *nd = NULL;
    if (!b->data) {
        nd = (char *)malloc(new_cap);
        if (nd && b->len > 0u) {
            memcpy(nd, b->sbo, b->len);
        }
        if (nd) {
            nd[b->len] = '\0';
        }
    } else {
        nd = (char *)realloc(b->data, new_cap);
    }
    if (!nd) {
        fprintf(stderr, "neoc: fatal: out of memory in StrBuf\n");
        exit(EXIT_FAILURE);
    }
    b->data = nd;
    b->cap = new_cap;
}

void sb_append_n(StrBuf *b, const char *s, size_t len)
{
    if (len == 0u) {
        return;
    }
    sb_reserve(b, len);
    char *dst = sb_buf(b);
    memcpy(dst + b->len, s, len);
    b->len += len;
    dst[b->len] = '\0';
}

void sb_append(StrBuf *b, const char *s)
{
    if (s) {
        sb_append_n(b, s, strlen(s));
    }
}

void sb_append_c(StrBuf *b, char c)
{
    sb_reserve(b, 1u);
    char *dst = sb_buf(b);
    dst[b->len++] = c;
    dst[b->len] = '\0';
}

void sb_printf(StrBuf *b, const char *fmt, ...)
{
    va_list ap;
    va_list ap2;
    va_start(ap, fmt);
    va_copy(ap2, ap);

    size_t avail = sb_cap(b) - b->len;
    if (avail >= 64u) {
        char *dst = sb_buf(b);
        int need = vsnprintf(dst + b->len, avail, fmt, ap);
        va_end(ap);
        if (need >= 0 && (size_t)need < avail) {
            b->len += (size_t)need;
            va_end(ap2);
            return;
        }
        if (need > 0) {
            sb_reserve(b, (size_t)need);
            vsnprintf(sb_buf(b) + b->len, (size_t)need + 1u, fmt, ap2);
            b->len += (size_t)need;
        }
        va_end(ap2);
        return;
    }

    char tmp[256];
    int need = vsnprintf(tmp, sizeof(tmp), fmt, ap);
    va_end(ap);

    if (need > 0) {
        if ((size_t)need < sizeof(tmp)) {
            sb_append_n(b, tmp, (size_t)need);
        } else {
            sb_reserve(b, (size_t)need);
            vsnprintf(sb_buf(b) + b->len, (size_t)need + 1u, fmt, ap2);
            b->len += (size_t)need;
        }
    }
    va_end(ap2);
}

const char *sb_cstr(StrBuf *b)
{
    return b->data ? b->data : b->sbo;
}

char *sb_detach(StrBuf *b)
{
    if (b->data) {
        char *p = b->data;
        sb_init(b);
        return p;
    }
    char *p = (char *)malloc(b->len + 1u);
    if (!p) {
        fprintf(stderr, "neoc: fatal: out of memory in StrBuf\n");
        exit(EXIT_FAILURE);
    }
    memcpy(p, b->sbo, b->len + 1u);
    sb_init(b);
    return p;
}
