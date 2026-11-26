# `neo::sort`

```nc
include <neo::sort>
```

Generic slice sorting, binary-search bound, deduplication, and reversal algorithms, plus ready-made primitive comparators.

## Functions

### Comparators

| Signature | Description |
| --- | --- |
| `bool cmp_i32_asc(i32 a, i32 b)` / `cmp_i32_desc` | Ascending / descending `i32` comparator. |
| `bool cmp_i64_asc(i64 a, i64 b)` / `cmp_i64_desc` | Ascending / descending `i64` comparator. |
| `bool cmp_f64_asc(f64 a, f64 b)` / `cmp_f64_desc` | Ascending / descending `f64` comparator. |
| `bool cmp_str_asc(str a, str b)` / `cmp_str_desc` | Lexicographical ascending / descending `str` comparator. |

### Algorithms

| Signature | Description |
| --- | --- |
| `bool sort_is_sorted<T>(T[] a, fn<T, T>bool less)` | Returns `true` if `a` is sorted under strict weak order `less`. |
| `void sort_reverse<T>(T[] a)` | Reverses `a` in place. |
| `void sort_insertion<T>(T[] a, fn<T, T>bool less)` | Stable in-place `O(n^2)` insertion sort. |
| `void sort_quick<T>(T[] a, fn<T, T>bool less)` | Unstable in-place median-of-three quicksort. |
| `void! sort_merge<T>(T[] a, fn<T, T>bool less)` | Stable bottom-up `O(n log n)` merge sort (one temp buffer, freed before return). |
| `void sort_heap<T>(T[] a, fn<T, T>bool less)` | In-place `O(n log n)` heapsort (`O(1)` extra space). |
| `usize sort_lower_bound<T>(T[] a, T target, fn<T, T>bool less)` | First index in sorted `a` where `a[i] >= target`. |
| `usize sort_upper_bound<T>(T[] a, T target, fn<T, T>bool less)` | First index in sorted `a` where `target < a[i]`. |
| `usize sort_unique<T>(T[] a, fn<T, T>bool eq)` | Deduplicates consecutive equal elements in place; returns new length. |

## Example

```nc
include <neo::sort>

i32 main(void) {
    i32[4] nums = { 4, 1, 3, 2 }
    i32[] sl = nums
    sort_quick<i32>(sl, cmp_i32_asc)
    assert(sort_is_sorted<i32>(sl, cmp_i32_asc))
    return 0
}
```
