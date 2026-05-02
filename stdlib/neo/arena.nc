/* Pure-NeoC bump arena allocator (include <neo::arena>) */

struct Arena {
    u8 *base
    usize cap
    usize used
}

Arena! arena_new(usize cap) {
    usize real_cap = (cap > 0) ? cap : 4096
    u8 *mem = calloc<u8>(real_cap)?
    return Arena{ .base = mem, .cap = real_cap, .used = 0 }
}

u8*! Arena.alloc(usize bytes) {
    usize aligned = (bytes + 7) & (~((usize)7))
    if (self.used + aligned > self.cap) {
        fail EmptyError
    }
    u8 *p = self.base + self.used
    self.used += aligned
    return p
}

void Arena.deinit() {
    if (self.base != nil) {
        free(self.base)
        self.base = nil
    }
    self.cap = 0
    self.used = 0
}

test "arena basic alloc and deinit" {
    Arena a = arena_new(256) catch return
    defer a.deinit()
    u8 *p = a.alloc(16) catch return
    assert(p != nil)
    assert(a.used == 16)
}
