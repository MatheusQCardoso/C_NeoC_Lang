/* Pure-NeoC monotonic instant timer (include <neo::time>) */

struct Instant {
    clock_t ticks
}

Instant instant_now() {
    return Instant{ .ticks = clock() }
}

f64 Instant.elapsed_sec() {
    clock_t now = clock()
    return (f64)(now - self.ticks) / 1000000.0
}

test "instant monotonic non-negative" {
    Instant t = instant_now()
    assert(t.elapsed_sec() >= 0.0)
}
