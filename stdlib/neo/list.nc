/* Pure-NeoC contiguous generic list (include <neo::list>) */

include <neo::arena>

struct List<T> {
    T *data
    usize len
    usize cap
    Arena *arena
}

List<T> list_new<T>(Arena *arena = nil) {
    return List<T>{ .data = nil, .len = 0, .cap = 0, .arena = arena }
}

void! List<T>.push_back(T value) {
    if (self.len == self.cap) {
        usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        T *nd = nil
        if (self.arena != nil) {
            u8 *raw = self.arena->alloc(ncap * sizeof(T))?
            nd = (T *)raw
        } else {
            nd = malloc<T>(ncap)?
        }
        if (self.len > 0 && self.data != nil) {
            memcpy(nd, self.data, self.len * sizeof(T))
        }
        if (self.arena == nil && self.data != nil) {
            free(self.data)
        }
        self.data = nd
        self.cap = ncap
    }
    self.data[self.len] = value
    self.len += 1
}

void! List<T>.push_front(T value) {
    if (self.len == self.cap) {
        usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        T *nd = nil
        if (self.arena != nil) {
            u8 *raw = self.arena->alloc(ncap * sizeof(T))?
            nd = (T *)raw
        } else {
            nd = malloc<T>(ncap)?
        }
        if (self.len > 0 && self.data != nil) {
            memcpy(nd + 1, self.data, self.len * sizeof(T))
        }
        if (self.arena == nil && self.data != nil) {
            free(self.data)
        }
        self.data = nd
        self.cap = ncap
    } else if (self.len > 0) {
        memmove(self.data + 1, self.data, self.len * sizeof(T))
    }
    self.data[0] = value
    self.len += 1
}

T List<T>.pop_back() {
    self.len -= 1
    return self.data[self.len]
}

T List<T>.pop_front() {
    T out = self.data[0]
    self.len -= 1
    if (self.len > 0) {
        memmove(self.data, self.data + 1, self.len * sizeof(T))
    }
    return out
}

T List<T>.get(usize idx) => self.data[idx]

T[] List<T>.slice() => self.data[0..<self.len]

void List<T>.free() {
    if (self.arena == nil && self.data != nil) {
        free(self.data)
    }
    self.data = nil
    self.len = 0
    self.cap = 0
}

test "list push pop front and back" {
    Arena a = arena_new(4096) catch return
    defer a.deinit()
    List<i32> l = list_new<i32>(&a)
    l.push_back(1) catch return
    l.push_back(2) catch return
    l.push_front(0) catch return
    assert(l.len == 3)
    assert(l.get(0) == 0 && l.get(2) == 2)
    assert(l.pop_front() == 0)
    assert(l.pop_back() == 2)
    assert(l.len == 1)

    /* Default heap-backed list (no arena required) */
    List<i32> h = list_new<i32>()
    defer h.free()
    h.push_back(10) catch return
    h.push_front(5) catch return
    assert(h.len == 2)
    assert(h.get(0) == 5 && h.get(1) == 10)
}
