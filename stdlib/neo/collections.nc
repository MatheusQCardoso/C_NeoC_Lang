/* Pure-NeoC Stack, Queue, and Set collections (include <neo::collections>) */

struct Stack<T> {
    T *data
    usize len
    usize cap
}

Stack<T> stack_new<T>() {
    return Stack<T>{ .data = nil, .len = 0, .cap = 0 }
}

void! Stack<T>.push(T val) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        T *nd = malloc<T>(ncap)?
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

T Stack<T>.pop() {
    self.len -= 1
    return self.data[self.len]
}

T Stack<T>.peek() => self.data[self.len - 1]
bool Stack<T>.is_empty() => self.len == 0
void Stack<T>.clear() { self.len = 0 }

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

Queue<T> queue_new<T>() {
    return Queue<T>{ .data = nil, .head = 0, .len = 0, .cap = 0 }
}

void! Queue<T>.push(T val) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        T *nd = malloc<T>(ncap)?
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

T Queue<T>.pop() {
    T val = self.data[self.head]
    self.head = (self.head + 1) % self.cap
    self.len -= 1
    return val
}

T Queue<T>.peek() => self.data[self.head]
bool Queue<T>.is_empty() => self.len == 0

void Queue<T>.clear() {
    self.head = 0
    self.len = 0
}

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

Set<T> set_new<T>() {
    Set<T> s = {0}
    return s
}

void Set<T>.add(T val) {
    self.inner[val] = 1
}

bool Set<T>.has(T val) => self.inner.has(val)
bool Set<T>.remove(T val) => self.inner.remove(val)
usize Set<T>.len() => self.inner.len
bool Set<T>.is_empty() => self.inner.len == 0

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
}
