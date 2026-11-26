# `neo::arena`

```nc
include <neo::arena>
```

Simple bump-pointer arena allocator returning 8-byte-aligned memory. Free the entire arena in one call with `deinit()`.

## Types

```nc
struct Arena {
    u8 *base
    usize cap
    usize used
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `Arena! arena_new(usize cap)` | Allocates a zeroed bump arena of `cap` bytes (defaults to `4096` if `0`). Fails with `OutOfMemory` on allocation failure. Call `deinit()` when done. |
| `u8*! Arena.alloc(usize bytes)` | Returns an 8-byte-aligned pointer to `bytes` bytes inside the arena, or fails with `EmptyError` if capacity is exceeded. |
| `void Arena.deinit()` | Frees the backing buffer and resets `cap` and `used` to `0`. |

## Example

```nc
include <neo::arena>

i32 main(void) {
    Arena a = arena_new(1024) catch return 1
    defer a.deinit()
    u8 *buf = a.alloc(64) catch return 1
    buf[0] = 42
    return 0
}
```
