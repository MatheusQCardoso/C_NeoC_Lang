#ifndef NEOC_ARENA_H
#define NEOC_ARENA_H

#include <stddef.h>

#define NEOC_ARENA_DEFAULT_CAP (64u * 1024u)

typedef struct ArenaChunk {
    struct ArenaChunk *next;
    size_t cap;
    size_t used;
    _Alignas(max_align_t) unsigned char data[];
} ArenaChunk;

typedef struct Arena {
    ArenaChunk *head;
    size_t default_cap;
} Arena;

void arena_init(Arena *a, size_t chunk_size);
void *arena_alloc(Arena *a, size_t size);
void *arena_alloc_zero(Arena *a, size_t size);
char *arena_strdup(Arena *a, const char *s, size_t len);
void arena_free(Arena *a);

#endif
