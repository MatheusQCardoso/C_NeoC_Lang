/* Pure-NeoC Stack, Queue, and Set collections (include <neo::collections>) */

struct Stack<T> {
    T *data
    usize len
    usize cap
}

/// Creates an empty heap-backed LIFO stack; release with `free()`.
Stack<T> stack_new<T>() {
    return Stack<T>{ .data = nil, .len = 0, .cap = 0 }
}

/// Pushes `val` onto the top of the stack, growing capacity as needed.
void! Stack<T>.push(T val) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        T *nd = calloc<T>(ncap)?
        if (self.len > 0 && self.data != nil) {
            memcpy(nd, self.data, self.len * sizeof(T))
        }
        if (self.data != nil) free(self.data)
        self.data = nd
        self.cap = ncap
    }
    self.data[self.len] = val
    self.len += 1
}

/// Pops and returns the top element (caller must ensure non-empty).
T Stack<T>.pop() {
    self.len -= 1
    return self.data[self.len]
}

/// Returns the top element without removing it (must be non-empty).
T Stack<T>.peek() => self.data[self.len - 1]
/// Returns true if the stack contains no elements.
bool Stack<T>.is_empty() => self.len == 0
/// Removes all elements while keeping allocated capacity.
void Stack<T>.clear() { self.len = 0 }

/// Frees the backing array and resets length and capacity to 0.
void Stack<T>.free() {
    if (self.data != nil) free(self.data)
    self.data = nil
    self.len = 0
    self.cap = 0
}

struct Queue<T> {
    T *data
    usize head
    usize len
    usize cap
}

/// Creates an empty circular ring-buffer FIFO queue; release with `free()`.
Queue<T> queue_new<T>() {
    return Queue<T>{ .data = nil, .head = 0, .len = 0, .cap = 0 }
}

/// Enqueues `val` at the back, growing capacity on demand.
void! Queue<T>.push(T val) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        T *nd = calloc<T>(ncap)?
        for (usize i = 0; i < self.len; ++i) {
            nd[i] = self.data[(self.head + i) % self.cap]
        }
        if (self.data != nil) free(self.data)
        self.data = nd
        self.head = 0
        self.cap = ncap
    }
    const usize tail = (self.head + self.len) % self.cap
    self.data[tail] = val
    self.len += 1
}

/// Dequeues and returns the front element (must be non-empty).
T Queue<T>.pop() {
    T val = self.data[self.head]
    self.head = (self.head + 1) % self.cap
    self.len -= 1
    return val
}

/// Returns the front element without removing it (must be non-empty).
T Queue<T>.peek() => self.data[self.head]
/// Returns true if the queue contains no elements.
bool Queue<T>.is_empty() => self.len == 0

/// Removes all elements while keeping allocated capacity.
void Queue<T>.clear() {
    self.head = 0
    self.len = 0
}

/// Frees the ring buffer and resets head, length, and capacity to 0.
void Queue<T>.free() {
    if (self.data != nil) free(self.data)
    self.data = nil
    self.head = 0
    self.len = 0
    self.cap = 0
}

struct Set<T> {
    map<T, u8> inner
}

/// Creates an empty hash set backed by `map<T, u8>`; release with `free()`.
Set<T> set_new<T>() {
    Set<T> s = {0}
    return s
}

/// Inserts `val` into the set (no-op if already present).
void Set<T>.add(T val) {
    self.inner[val] = 1
}

/// Returns true if `val` is present in the set.
bool Set<T>.has(T val) => self.inner.has(val)
/// Removes `val` from the set; returns true if it was present.
bool Set<T>.remove(T val) => self.inner.remove(val)
/// Returns the number of unique elements in the set.
usize Set<T>.len() => self.inner.len
/// Returns true if the set contains no elements.
bool Set<T>.is_empty() => self.inner.len == 0

/// Releases the backing map storage.
void Set<T>.free() {
    self.inner.free()
}

test "collections stack queue and set" {
    Stack<i32> st = stack_new<i32>()
    defer st.free()
    assert(st.is_empty())
    st.push(10) catch return
    st.push(20) catch return
    st.push(30) catch return
    assert(st.peek() == 30 && st.len == 3)
    assert(st.pop() == 30 && st.pop() == 20)
    st.clear()
    assert(st.is_empty())

    Queue<i32> q = queue_new<i32>()
    defer q.free()
    for (i32 i = 0; i < 6; ++i) {
        q.push(i) catch return
    }
    assert(q.pop() == 0 && q.pop() == 1 && q.pop() == 2)
    /* Force circular wrap-around and grow */
    for (i32 i = 6; i < 20; ++i) {
        q.push(i) catch return
    }
    assert(q.peek() == 3 && q.len == 17)
    for (i32 i = 3; i < 20; ++i) assert(q.pop() == i)
    assert(q.is_empty())

    Set<i32> si = set_new<i32>()
    defer si.free()
    si.add(10); si.add(20); si.add(10)
    assert(si.len() == 2 && si.has(10) && !si.has(99))
    assert(si.remove(10) && si.len() == 1 && !si.has(10))

    Set<str> ss = set_new<str>()
    defer ss.free()
    ss.add("alpha"); ss.add("beta"); ss.add("alpha")
    assert(ss.len() == 2 && ss.has("beta"))
    assert(ss.remove("alpha") && !ss.has("alpha"))

    Stack<str> st_s = stack_new<str>()
    defer st_s.free()
    st_s.push("one") catch return
    st_s.push("two") catch return
    assert(st_s.pop() == "two" && st_s.pop() == "one")

    Queue<str> q_s = queue_new<str>()
    defer q_s.free()
    q_s.push("first") catch return
    q_s.push("second") catch return
    assert(q_s.pop() == "first" && q_s.pop() == "second")
}
