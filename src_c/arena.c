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

static void *arena_alloc_align(Arena *a, size_t size, size_t align)
{
    size_t need = size ? size : 1u;
    ArenaChunk *c = a->head;
    size_t start = c ? align_up(c->used, align) : 0u;

    if (!c || start > c->cap || c->cap - start < need) {
        size_t cap = a->default_cap ? a->default_cap : NEOC_ARENA_DEFAULT_CAP;
        if (need > cap) {
            cap = need;
        }
        c = new_chunk(cap);
        c->next = a->head;
        a->head = c;
        start = 0u;
    }

    void *ptr = c->data + start;
    c->used = start + need;
    return ptr;
}

void *arena_alloc(Arena *a, size_t size)
{
    return arena_alloc_align(a, size, _Alignof(max_align_t));
}

void *arena_alloc_zero(Arena *a, size_t size)
{
    void *ptr = arena_alloc(a, size);
    memset(ptr, 0, size ? size : 1u);
    return ptr;
}

char *arena_strdup(Arena *a, const char *s, size_t len)
{
    char *copy = (char *)arena_alloc_align(a, len + 1u, 1u);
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
