#ifndef NEOC_STR_H
#define NEOC_STR_H

#include "arena.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct StrView {
    const char *ptr;
    size_t len;
} StrView;

typedef struct InternEntry {
    const char *str;
    size_t len;
    uint64_t hash;
} InternEntry;

typedef struct InternTable {
    Arena *arena;
    InternEntry *entries;
    size_t cap;
    size_t count;
} InternTable;

#define SB_INLINE_CAP 128u

typedef struct StrBuf {
    char *data;          /* NULL => inline sbo[]; non-NULL => heap */
    size_t len;
    size_t cap;          /* 0 => inline; >0 => heap capacity */
    char sbo[SB_INLINE_CAP];
} StrBuf;

StrView sv_from_cstr(const char *s);
bool sv_eq(StrView a, StrView b);
bool sv_eq_cstr(StrView a, const char *s);
uint64_t sv_hash64(StrView v);

void intern_init(InternTable *t, Arena *arena);
void intern_free(InternTable *t);
const char *intern_n(InternTable *t, const char *s, size_t len);
const char *intern_cstr(InternTable *t, const char *s);

void sb_init(StrBuf *b);
void sb_free(StrBuf *b);
void sb_clear(StrBuf *b);
void sb_reserve(StrBuf *b, size_t extra);
void sb_append_n(StrBuf *b, const char *s, size_t len);
void sb_append(StrBuf *b, const char *s);
void sb_append_c(StrBuf *b, char c);
void sb_printf(StrBuf *b, const char *fmt, ...);
const char *sb_cstr(StrBuf *b);
char *sb_detach(StrBuf *b);

#endif
