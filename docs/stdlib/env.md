# `neo::env`

```nc
include <neo::env>
```

Cross-platform POSIX/Win32 environment variable reading, checking, setting, and unsetting.

## Errors

```nc
enum EnvError : Error {
    NotFound,
    InvalidArg,
    Failed,
}
```

## Functions

| Signature | Description |
| --- | --- |
| `str! env_get(const str key)` | Reads environment variable `key`. Fails with `InvalidArg` (empty/overlong key) or `NotFound`. |
| `str env_get_or(const str key, const str fallback)` | Returns `key`'s value, or a copy of `fallback` if unset. |
| `bool env_has(const str key)` | Returns `true` if `key` is currently set. |
| `void! env_set(const str key, const str val)` | Sets `key` to `val` (overwriting if present). Fails with `InvalidArg` or `Failed`. |
| `void! env_unset(const str key)` | Removes `key` from the process environment. Fails with `InvalidArg` or `Failed`. |

## Example

```nc
include <neo::env>

i32 main(void) {
    str home = env_get_or("HOME", ".")
    println("HOME=${home}")
    return 0
}
```
