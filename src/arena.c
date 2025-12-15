#include "arena.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static size_t align_up(size_t n, size_t align)
{
    return (n + align - 1u) & ~(align - 1u);
}

static ArenaChunk *new_chunk(size_t cap)
{
    ArenaChunk *c = (ArenaChunk *)malloc(sizeof(ArenaChunk) + cap);
    if (!c) {
        fprintf(stderr, "neoc: fatal: out of memory in arena\n");
        exit(EXIT_FAILURE);
    }
    c->next = NULL;
    c->cap = cap;
    c->used = 0;
    return c;
}

void arena_init(Arena *a, size_t chunk_size)
{
    a->head = NULL;
    a->default_cap = chunk_size ? chunk_size : NEOC_ARENA_DEFAULT_CAP;
}

void *arena_alloc(Arena *a, size_t size)
{
    const size_t align = _Alignof(max_align_t);
    size_t need = align_up(size ? size : 1u, align);
    ArenaChunk *c = a->head;

    if (!c || c->cap - c->used < need) {
        size_t cap = a->default_cap ? a->default_cap : NEOC_ARENA_DEFAULT_CAP;
        if (need > cap) {
            cap = need;
        }
        c = new_chunk(cap);
        c->next = a->head;
        a->head = c;
    }

    void *ptr = c->data + c->used;
    c->used += need;
    return ptr;
}

void *arena_alloc_zero(Arena *a, size_t size)
{
    void *ptr = arena_alloc(a, size);
    memset(ptr, 0, size ? size : 1u);
    return ptr;
}

char *arena_strdup(Arena *a, const char *s, size_t len)
{
    char *copy = (char *)arena_alloc(a, len + 1u);
    if (len > 0) {
        memcpy(copy, s, len);
    }
    copy[len] = '\0';
    return copy;
}

void arena_free(Arena *a)
{
    ArenaChunk *c = a->head;
    while (c) {
        ArenaChunk *next = c->next;
        free(c);
        c = next;
    }
    a->head = NULL;
}
