# `neo::sync`

```nc
include <neo::sync>
```

Mutual exclusion primitives built on `pthread_mutex_t` with guard-based access to the protected value.

## Types

```nc
struct Mutex<T>      { pthread_mutex_t mu; T value }
struct MutexGuard<T> { pthread_mutex_t *mu; T *value }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `Mutex<T> mutex_new<T>(T val)` | Initializes a `Mutex<T>` protecting `val`. |
| `MutexGuard<T> Mutex<T>.lock()` | Acquires the lock and returns a guard pointing to `value`. Pair with `defer g.unlock()`. |
| `void MutexGuard<T>.unlock()` | Releases the held mutex lock (idempotent if already unlocked). |

## Example

```nc
include <neo::sync>

i32 main(void) {
    Mutex<i32> counter = mutex_new<i32>(0)
    MutexGuard<i32> g = counter.lock()
    defer g.unlock()
    *g.value += 1
    assert(*g.value == 1)
    return 0
}
```
