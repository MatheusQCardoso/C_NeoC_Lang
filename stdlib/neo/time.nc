/* Pure-NeoC value-returning time utilities (include <neo::time>) */

i64 time_now_unix() => (i64)time(nil)

f64 time_mono_sec() => (f64)clock() / 1000000.0

f64 time_mono_ms() => (f64)clock() / 1000.0

i64 time_mono_us() => (i64)clock()

f64 time_since_sec(f64 start) => time_mono_sec() - start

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
