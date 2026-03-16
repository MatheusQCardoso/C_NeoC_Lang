/* Pure-NeoC sync primitives (include <neo::sync>) */

struct Thread {
    pthread_t handle
    bool active
}

void Thread.join() {
    if (self.active) {
        pthread_join(self.handle, nil)
        self.active = false
    }
}

struct Mutex<T> {
    pthread_mutex_t mu
    T value
}

struct MutexGuard<T> {
    pthread_mutex_t *mu
    T *value
}

void MutexGuard<T>.unlock() {
    if (self.mu != nil) {
        pthread_mutex_unlock(self.mu)
        self.mu = nil
    }
}

Mutex<T> mutex_new<T>(T val) {
    Mutex<T> m = { .value = val }
    pthread_mutex_init(&m.mu, nil)
    return m
}

MutexGuard<T> Mutex<T>.lock() {
    pthread_mutex_lock(&self.mu)
    return MutexGuard<T>{ .mu = &self.mu, .value = &self.value }
}

typedef fn<void *>void * nc_thread_fn

Thread! thread_spawn<T>(fn<T *> entry, T *arg) {
    Thread t = { .active = false }
    const i32 rc = pthread_create(&t.handle, nil, (nc_thread_fn)entry, arg)
    if (rc != 0) {
        fail EmptyError
    }
    t.active = true
    return t
}

static void sync_test_inc(Mutex<i32> *m) {
    MutexGuard<i32> g = m->lock()
    defer g.unlock()
    *g.value += 7
}

test "mutex and thread spawn" {
    Mutex<i32> m = mutex_new<i32>(10)
    Thread th = thread_spawn(sync_test_inc, &m) catch return
    th.join()
    MutexGuard<i32> g = m.lock()
    defer g.unlock()
    assert(*g.value == 17)
}
