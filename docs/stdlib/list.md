# `neo::list`

```nc
include <neo::list>
```

Contiguous generic dynamic list (`List<T>`) supporting optional `Arena` backing (defaults to heap `malloc`/`free`) plus `map`, `filter`, `reduce`, `any`, `all`, and `for_each`. Automatically includes `neo::arena`.

## Types

```nc
struct List<T> {
    T *data
    usize len
    usize cap
    Arena *arena
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `List<T> list_new<T>(Arena *arena = nil)` | Creates an empty list (heap-backed when `arena == nil`). Call `free()` for heap lists. |
| `void! List<T>.push_back(T value)` | Appends `value` to the end, growing capacity as needed. |
| `void! List<T>.push_front(T value)` | Inserts `value` at index `0`, shifting existing elements right. |
| `T List<T>.pop_back()` | Removes and returns the last element (must be non-empty). |
| `T List<T>.pop_front()` | Removes and returns the first element, shifting elements left. |
| `T List<T>.get(usize idx)` | Returns the element at `idx` (unchecked). |
| `T[] List<T>.slice()` | Returns a borrowed slice view over active elements. |
| `void List<T>.free()` | Frees the buffer if heap-allocated (no-op for arena-backed lists). |
| `List<T>! List<T>.map(fn<T>T f)` | Returns a new list with each element mapped by `f` (preserves `arena`). |
| `List<T>! List<T>.filter(fn<T>bool pred)` | Returns a new list of elements satisfying `pred` (preserves `arena`). |
| `T List<T>.reduce(T init, fn<T, T>T f)` | Folds elements left-to-right from `init`. |
| `bool List<T>.any(fn<T>bool pred)` | Returns `true` if `pred` holds for at least one element. |
| `bool List<T>.all(fn<T>bool pred)` | Returns `true` if `pred` holds for every element. |
| `void List<T>.for_each(fn<T> f)` | Calls `f(elem)` on each element in order. |

## Example

```nc
include <neo::list>

i32 dbl(i32 x) => x * 2

i32 main(void) {
    List<i32> xs = list_new<i32>()
    defer xs.free()
    xs.push_back(3) catch return 1
    List<i32> ys = xs.map(dbl) catch return 1
    defer ys.free()
    assert(ys.get(0) == 6)
    return 0
}
```
