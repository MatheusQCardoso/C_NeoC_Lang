/* Pure-NeoC synchronization primitives (include <neo::sync>) */

struct Mutex<T> {
    pthread_mutex_t mu
    T value
}

struct MutexGuard<T> {
    pthread_mutex_t *mu
    T *value
}

/// Releases the held mutex lock (idempotent if already unlocked).
void MutexGuard<T>.unlock() {
    if (self.mu != nil) {
        pthread_mutex_unlock(self.mu)
        self.mu = nil
    }
}

/// Initializes a `Mutex<T>` protecting `val` via `pthread_mutex_init`.
Mutex<T> mutex_new<T>(T val) {
    Mutex<T> m = { .value = val }
    pthread_mutex_init(&m.mu, nil)
    return m
}

/// Locks the mutex and returns a guard pointing to the protected value.
/// Pair with `defer guard.unlock()`.
MutexGuard<T> Mutex<T>.lock() {
    pthread_mutex_lock(&self.mu)
    return MutexGuard<T>{ .mu = &self.mu, .value = &self.value }
}

test "mutex lock and unlock" {
    Mutex<i32> m = mutex_new<i32>(10)
    MutexGuard<i32> g = m.lock()
    defer g.unlock()
    *g.value += 7
    assert(*g.value == 17)
}
