/* Pure-NeoC thread primitives (include <neo::thread>) */

struct Thread {
    pthread_t handle
    bool active
}

void Thread.join() {
    if (self.active) {
        pthread_join(self.handle, nil)
    }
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

static void thread_test_inc(i32 *val) {
    *val += 7
}

test "thread spawn and join" {
    i32 v = 10
    Thread th = thread_spawn(thread_test_inc, &v) catch return
    th.join()
    assert(v == 17)
}
