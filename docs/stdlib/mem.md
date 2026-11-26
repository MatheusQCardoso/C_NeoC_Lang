# `neo::mem`

```nc
include <neo::mem>
```

Type-safe generic wrappers over element-counted memory operations (`memcpy`, `memmove`, `memset`, `memcmp`, fill, and swap).

## Functions

| Signature | Description |
| --- | --- |
| `void mem_copy<T>(T *dst, const T *src, usize count)` | Copies `count` non-overlapping elements of type `T` from `src` to `dst`. |
| `void mem_move<T>(T *dst, const T *src, usize count)` | Copies `count` possibly overlapping elements of type `T` from `src` to `dst`. |
| `void mem_zero<T>(T *dst, usize count)` | Zero-initializes `count` elements at `dst`. |
| `void mem_fill<T>(T *dst, usize count, T val)` | Sets all `count` elements at `dst` to `val`. |
| `bool mem_eq<T>(const T *a, const T *b, usize count)` | Returns `true` if the first `count` elements are byte-equal. |
| `void mem_swap<T>(T *a, T *b)` | Swaps the values pointed to by `a` and `b`. |

## Example

```nc
include <neo::mem>

i32 main(void) {
    i32[4] buf
    mem_fill<i32>(buf, 4, 7)
    assert(buf[0] == 7 && buf[3] == 7)
    return 0
}
```
