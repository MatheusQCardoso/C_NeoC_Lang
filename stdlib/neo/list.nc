/* Pure-NeoC contiguous generic list (include <neo::list>) */

include <neo::arena>

struct List<T> {
    T *data
    usize len
    usize cap
    Arena *arena
}

/// Creates an empty `List<T>` (heap-backed when `arena == nil`); call `free()`.
List<T> list_new<T>(Arena *arena = nil) {
    return List<T>{ .data = nil, .len = 0, .cap = 0, .arena = arena }
}

/// Appends `value` to the end of the list, growing capacity as needed.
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

/// Inserts `value` at index 0, shifting existing elements right.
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

/// Removes and returns the last element (list must be non-empty).
T List<T>.pop_back() {
    self.len -= 1
    return self.data[self.len]
}

/// Removes and returns the first element, shifting remaining elements left.
T List<T>.pop_front() {
    T out = self.data[0]
    self.len -= 1
    if (self.len > 0) {
        memmove(self.data, self.data + 1, self.len * sizeof(T))
    }
    return out
}

/// Returns the element at index `idx` (unchecked).
T List<T>.get(usize idx) => self.data[idx]

/// Returns a borrowed slice view of the list's active elements.
T[] List<T>.slice() => self.data[0..<self.len]

/// Frees the backing buffer if heap-allocated (no-op for arena-backed lists).
void List<T>.free() {
    if (self.arena == nil && self.data != nil) {
        free(self.data)
    }
    self.data = nil
    self.len = 0
    self.cap = 0
}

/// Returns a new list with each element mapped by `f` (preserves `arena`).
List<T>! List<T>.map(fn<T>T f) {
    List<T> out = List<T>{
        .data = nil, .len = 0, .cap = 0, .arena = self.arena
    }
    for (usize i = 0; i < self.len; ++i) {
        out.push_back(f(self.data[i])) catch {
            out.free()
            fail EmptyError
        }
    }
    return out
}

/// Returns a new list of elements matching `pred` (preserves `arena`).
List<T>! List<T>.filter(fn<T>bool pred) {
    List<T> out = List<T>{
        .data = nil, .len = 0, .cap = 0, .arena = self.arena
    }
    for (usize i = 0; i < self.len; ++i) {
        if (pred(self.data[i])) {
            out.push_back(self.data[i]) catch {
                out.free()
                fail EmptyError
            }
        }
    }
    return out
}

/// Folds elements left-to-right from `init` using `f(acc, elem)`.
T List<T>.reduce(T init, fn<T, T>T f) {
    T acc = init
    for (usize i = 0; i < self.len; ++i) {
        acc = f(acc, self.data[i])
    }
    return acc
}

/// Returns true if `pred` holds for at least one element.
bool List<T>.any(fn<T>bool pred) {
    for (usize i = 0; i < self.len; ++i) {
        if (pred(self.data[i])) return true
    }
    return false
}

/// Returns true if `pred` holds for every element.
bool List<T>.all(fn<T>bool pred) {
    for (usize i = 0; i < self.len; ++i) {
        if (!pred(self.data[i])) return false
    }
    return true
}

/// Calls `f(elem)` on each element in order.
void List<T>.for_each(fn<T> f) {
    for (usize i = 0; i < self.len; ++i) {
        f(self.data[i])
    }
}

static i32 list_test_double(i32 x) => x * 2
static bool list_test_even(i32 x) => (x % 2) == 0
static bool list_test_pos(i32 x) => x > 0
static i32 list_test_add(i32 acc, i32 x) => acc + x
static i32 list_test_seen = 0
static void list_test_visit(i32 x) { list_test_seen += x }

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

    List<i32> doubled = h.map(list_test_double) catch return
    defer doubled.free()
    assert(doubled.len == 2)
    assert(doubled.get(0) == 10 && doubled.get(1) == 20)

    List<i32> evens = h.filter(list_test_even) catch return
    defer evens.free()
    assert(evens.len == 1 && evens.get(0) == 10)
    assert(h.reduce(0, list_test_add) == 15)
    assert(h.any(list_test_even))
    assert(h.all(list_test_pos))
    list_test_seen = 0
    h.for_each(list_test_visit)
    assert(list_test_seen == 15)
}
