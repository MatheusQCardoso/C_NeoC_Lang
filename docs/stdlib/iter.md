# `neo::iter`

```nc
include <neo::iter>
```

Generic `map`, `filter`, `reduce`, predicate, and search utilities for arrays (`T[N]`), slices (`T[]`, `const T[]`), and `map<K, V>`. Automatically includes `neo::list`. Uses explicit `fn<...>` function pointers (no closures).

## Functions

### Arrays & Slices

| Signature | Description |
| --- | --- |
| `List<U>! iter_map<T, U>(const T[] xs, fn<T>U f, Arena *arena = nil)` | Maps `xs` through `f` into a new `List<U>` (heap or `arena`). Call `free()`. |
| `void iter_map_into<T, U>(const T[] src, U[] dst, fn<T>U f)` | Maps `src` through `f` into caller-owned `dst` (zero heap allocation). |
| `List<T>! iter_filter<T>(const T[] xs, fn<T>bool pred, Arena *arena = nil)` | Collects elements matching `pred` into a new `List<T>`. Call `free()`. |
| `usize iter_filter_into<T>(const T[] src, T[] dst, fn<T>bool pred)` | Writes matching elements into `dst` and returns the count written (zero allocation). |
| `U iter_reduce<T, U>(const T[] xs, U init, fn<U, T>U f)` | Folds `xs` left-to-right starting from `init`. |
| `bool iter_any<T>(const T[] xs, fn<T>bool pred)` | Returns `true` if `pred` holds for at least one element. |
| `bool iter_all<T>(const T[] xs, fn<T>bool pred)` | Returns `true` if `pred` holds for every element. |
| `usize iter_count<T>(const T[] xs, fn<T>bool pred)` | Counts elements satisfying `pred`. |
| `const T* iter_find<T>(const T[] xs, fn<T>bool pred)` | Returns a pointer to the first matching element, or `nil`. |
| `void iter_for_each<T>(const T[] xs, fn<T> f)` | Invokes `f(elem)` on each element in order. |

### Maps (`map<K, V> *`)

Map helpers take `map<K, V> *m` to avoid implicit deep clones on pass:

| Signature | Description |
| --- | --- |
| `map<K, V2> map_values<K, V, V2>(map<K, V> *m, fn<V>V2 f)` | Returns a new map with each value transformed by `f`. |
| `map<K, V> map_filter<K, V>(map<K, V> *m, fn<K, V>bool pred)` | Returns a new map with only entries satisfying `pred(key, val)`. |
| `U map_reduce<K, V, U>(map<K, V> *m, U init, fn<U, K, V>U f)` | Folds entries from `init` using `f(acc, key, val)`. |
| `List<K>! map_keys<K, V>(map<K, V> *m, Arena *arena = nil)` | Collects all keys into a new `List<K>`. Call `free()`. |
| `List<V>! map_vals<K, V>(map<K, V> *m, Arena *arena = nil)` | Collects all values into a new `List<V>`. Call `free()`. |

## Example

```nc
include <neo::iter>

i64 sq(i32 x) => (i64)x * (i64)x
bool is_even(i32 x) => (x % 2) == 0

i32 main(void) {
    const i32[5] nums = { 1, 2, 3, 4, 5 }
    List<i64> squares = iter_map(nums, sq) catch return 1
    defer squares.free()
    assert(iter_count(nums, is_even) == 2 && squares.get(4) == 25)
    return 0
}
```
