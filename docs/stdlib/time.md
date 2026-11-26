# `neo::time`

```nc
include <neo::time>
```

Plain value-returning Unix epoch and process CPU clock helpers (no wrapper struct).

## Functions

| Signature | Description |
| --- | --- |
| `i64 time_now_unix()` | Returns current Unix epoch time in seconds. |
| `f64 time_mono_sec()` | Returns process CPU clock time in seconds (`clock() / 1e6`). |
| `f64 time_mono_ms()` | Returns process CPU clock time in milliseconds (`clock() / 1e3`). |
| `i64 time_mono_us()` | Returns process CPU clock time in microseconds (`clock()`). |
| `f64 time_since_sec(f64 start)` | Returns elapsed seconds since `start`. |
| `f64 time_since_ms(f64 start)` | Returns elapsed milliseconds since `start`. |

## Example

```nc
include <neo::time>

i32 main(void) {
    const f64 t0 = time_mono_ms()
    println("unix=${time_now_unix()} elapsed_ms=${time_since_ms(t0)}")
    return 0
}
```
