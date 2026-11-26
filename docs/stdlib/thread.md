# `neo::thread`

```nc
include <neo::thread>
```

OS thread creation and joining built on POSIX `pthread_t`.

## Types

```nc
struct Thread {
    pthread_t handle
    bool active
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `Thread! thread_spawn<T>(fn<T *> entry, T *arg)` | Spawns a thread running `entry(arg)`. Fails with `EmptyError` if `pthread_create` fails. Call `join()`. |
| `void Thread.join()` | Blocks until the thread finishes execution (if active). |

## Example

```nc
include <neo::thread>

void bump(i32 *p) { *p += 7 }

i32 main(void) {
    i32 val = 10
    Thread th = thread_spawn(bump, &val) catch return 1
    th.join()
    assert(val == 17)
    return 0
}
```
