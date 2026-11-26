# `neo::collections`

```nc
include <neo::collections>
```

Generic heap-backed `Stack<T>` (LIFO), circular ring-buffer `Queue<T>` (FIFO), and `Set<T>` (backed by `map<T, u8>`).

## Types

```nc
struct Stack<T> { T *data; usize len; usize cap }
struct Queue<T> { T *data; usize head; usize len; usize cap }
struct Set<T>   { map<T, u8> inner }
```

## Functions & Methods

### `Stack<T>`

| Signature | Description |
| --- | --- |
| `Stack<T> stack_new<T>()` | Creates an empty LIFO stack. Release with `free()`. |
| `void! Stack<T>.push(T val)` | Pushes `val` onto the top, growing capacity as needed. |
| `T Stack<T>.pop()` | Pops and returns the top element (caller must ensure non-empty). |
| `T Stack<T>.peek()` | Returns the top element without removing it. |
| `bool Stack<T>.is_empty()` | Returns `true` if the stack has no elements. |
| `void Stack<T>.clear()` | Removes all elements while keeping allocated capacity. |
| `void Stack<T>.free()` | Frees the backing array and resets `len`/`cap` to `0`. |

### `Queue<T>`

| Signature | Description |
| --- | --- |
| `Queue<T> queue_new<T>()` | Creates an empty circular ring-buffer queue. Release with `free()`. |
| `void! Queue<T>.push(T val)` | Enqueues `val` at the back, growing capacity on demand. |
| `T Queue<T>.pop()` | Dequeues and returns the front element (must be non-empty). |
| `T Queue<T>.peek()` | Returns the front element without removing it. |
| `bool Queue<T>.is_empty()` | Returns `true` if the queue has no elements. |
| `void Queue<T>.clear()` | Removes all elements while keeping allocated capacity. |
| `void Queue<T>.free()` | Frees the ring buffer and resets `head`/`len`/`cap` to `0`. |

### `Set<T>`

| Signature | Description |
| --- | --- |
| `Set<T> set_new<T>()` | Creates an empty hash set backed by `map<T, u8>`. Release with `free()`. |
| `void Set<T>.add(T val)` | Inserts `val` (no-op if already present). |
| `bool Set<T>.has(T val)` | Returns `true` if `val` is present. |
| `bool Set<T>.remove(T val)` | Removes `val`; returns `true` if it was present. |
| `usize Set<T>.len()` | Returns the number of unique elements. |
| `bool Set<T>.is_empty()` | Returns `true` if empty. |
| `void Set<T>.free()` | Releases the backing map storage. |

## Example

```nc
include <neo::collections>

i32 main(void) {
    Set<str> seen = set_new<str>()
    defer seen.free()
    seen.add("alpha")
    assert(seen.has("alpha") && seen.len() == 1)
    return 0
}
```
