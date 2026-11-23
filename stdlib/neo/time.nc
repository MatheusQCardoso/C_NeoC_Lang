/* Pure-NeoC value-returning time utilities (include <neo::time>) */

/// Returns current Unix epoch time in seconds.
i64 time_now_unix() => (i64)time(nil)

/// Returns process CPU clock time in seconds (`clock() / 1e6`).
f64 time_mono_sec() => (f64)clock() / 1000000.0

/// Returns process CPU clock time in milliseconds (`clock() / 1e3`).
f64 time_mono_ms() => (f64)clock() / 1000.0

/// Returns process CPU clock time in microseconds (`clock()`).
i64 time_mono_us() => (i64)clock()

/// Returns elapsed seconds since `start` (from `time_mono_sec()`).
f64 time_since_sec(f64 start) => time_mono_sec() - start

/// Returns elapsed milliseconds since `start` (from `time_mono_ms()`).
f64 time_since_ms(f64 start) => time_mono_ms() - start

test "time monotonic and unix values" {
    const f64 t0 = time_mono_sec()
    const f64 m0 = time_mono_ms()
    assert(time_now_unix() > 0)
    assert(t0 >= 0.0)
    assert(m0 >= 0.0)
    assert(time_mono_us() >= 0)
    assert(time_since_sec(t0) >= 0.0)
    assert(time_since_ms(m0) >= 0.0)
}
