/* NeoC self-hosted arena allocator */

const usize NC_ARENA_DEFAULT_CAP = 65536

struct ArenaChunk {
    ArenaChunk *next
    usize cap
    usize used
    alignas(max_align_t) u8 data[]
}

struct Arena {
    ArenaChunk *head
    usize default_cap
}

static usize nc_align_up(usize n, usize align) {
    return (n + align - 1) & ~(align - 1)
}

static ArenaChunk *nc_new_chunk(usize cap) {
    ArenaChunk *c = (ArenaChunk *)malloc(sizeof(ArenaChunk) + cap)
    if (c == nil) {
        fprintf(stderr, "neoc: fatal: out of memory in arena\n")
        exit(1)
    }
    c->next = nil
    c->cap = cap
    c->used = 0
    return c
}

void nc_arena_init(Arena *a, usize chunk_size) {
    a->head = nil
    a->default_cap = chunk_size ? chunk_size : NC_ARENA_DEFAULT_CAP
}

void *nc_arena_alloc_align(Arena *a, usize size, usize align) {
    usize al = align ? align : 1
    usize sz = size ? size : 1
    ArenaChunk *c = a->head
    usize off = (c != nil) ? nc_align_up(c->used, al) : 0

    if (c == nil || c->cap < off || c->cap - off < sz) {
        usize cap = a->default_cap ? a->default_cap : NC_ARENA_DEFAULT_CAP
        if (sz > cap) {
            cap = sz
        }
        c = nc_new_chunk(cap)
        c->next = a->head
        a->head = c
        off = 0
    }

    void *ptr = c->data + off
    c->used = off + sz
    return ptr
}

void *nc_arena_alloc(Arena *a, usize size) {
    return nc_arena_alloc_align(a, size, alignof(max_align_t))
}

void *nc_arena_alloc_zero(Arena *a, usize size) {
    void *ptr = nc_arena_alloc(a, size)
    memset(ptr, 0, size ? size : 1)
    return ptr
}

char *nc_arena_strdup(Arena *a, const char *s, usize len) {
    char *copy = (char *)nc_arena_alloc_align(a, len + 1, 1)
    if (len > 0) {
        memcpy(copy, s, len)
    }
    copy[len] = '\0'
    return copy
}

void nc_arena_free(Arena *a) {
    ArenaChunk *c = a->head
    while (c != nil) {
        ArenaChunk *next = c->next
        free(c)
        c = next
    }
    a->head = nil
}

test "nc arena basic" {
    Arena a
    nc_arena_init(&a, 128)
    defer nc_arena_free(&a)
    u8 *p1 = (u8 *)nc_arena_alloc_zero(&a, 13)
    assert(p1 != nil && p1[0] == 0 && p1[12] == 0)
    char *s = nc_arena_strdup(&a, "neoc", 4)
    assert(strcmp(s, "neoc") == 0)
    char *s1 = nc_arena_strdup(&a, "ab", 2)
    char *s2 = nc_arena_strdup(&a, "cd", 2)
    assert((usize)(s2 - s1) == 3)
}
