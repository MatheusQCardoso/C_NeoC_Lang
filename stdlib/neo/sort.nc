/* Pure-NeoC generic slice sort & search algorithms (include <neo::sort>) */

/// Ascending comparator for `i32` (`a < b`).
bool cmp_i32_asc(i32 a, i32 b) => a < b
/// Descending comparator for `i32` (`a > b`).
bool cmp_i32_desc(i32 a, i32 b) => a > b
/// Ascending comparator for `i64` (`a < b`).
bool cmp_i64_asc(i64 a, i64 b) => a < b
/// Descending comparator for `i64` (`a > b`).
bool cmp_i64_desc(i64 a, i64 b) => a > b
/// Ascending comparator for `f64` (`a < b`).
bool cmp_f64_asc(f64 a, f64 b) => a < b
/// Descending comparator for `f64` (`a > b`).
bool cmp_f64_desc(f64 a, f64 b) => a > b

/// Lexicographical ascending comparator for `str`.
bool cmp_str_asc(str a, str b) {
    const usize m = (a.len < b.len) ? a.len : b.len
    if (m > 0) {
        const i32 c = memcmp(a.ptr, b.ptr, m)
        if (c != 0) return c < 0
    }
    return a.len < b.len
}

/// Lexicographical descending comparator for `str`.
bool cmp_str_desc(str a, str b) => cmp_str_asc(b, a)

/// Returns true if slice `a` is sorted according to strict weak order `less`.
bool sort_is_sorted<T>(T[] a, fn<T, T>bool less) {
    for (usize i = 1; i < a.len; ++i) {
        if (less(a[i], a[i - 1])) return false
    }
    return true
}

/// Reverses the elements of slice `a` in place.
void sort_reverse<T>(T[] a) {
    if (a.len <= 1) return
    usize lo = 0
    usize hi = a.len - 1
    while (lo < hi) {
        T tmp = a[lo]
        a[lo] = a[hi]
        a[hi] = tmp
        lo += 1
        hi -= 1
    }
}

/// Sorts slice `a` in place with stable O(n^2) insertion sort.
void sort_insertion<T>(T[] a, fn<T, T>bool less) {
    for (usize i = 1; i < a.len; ++i) {
        T key = a[i]
        usize j = i
        while (j > 0 && less(key, a[j - 1])) {
            a[j] = a[j - 1]
            j -= 1
        }
        a[j] = key
    }
}

static void sort_qsort_range<T>(T *p, usize lo, usize hi, fn<T, T>bool less) {
    while (hi - lo > 16) {
        const usize mid = lo + (hi - lo) / 2
        if (less(p[mid], p[lo])) {
            T t = p[lo]; p[lo] = p[mid]; p[mid] = t
        }
        if (less(p[hi - 1], p[lo])) {
            T t = p[lo]; p[lo] = p[hi - 1]; p[hi - 1] = t
        }
        if (less(p[mid], p[hi - 1])) {
            T t = p[mid]; p[mid] = p[hi - 1]; p[hi - 1] = t
        }
        T pivot = p[hi - 1]
        usize i = lo
        for (usize j = lo; j < hi - 1; ++j) {
            if (less(p[j], pivot)) {
                T t = p[i]; p[i] = p[j]; p[j] = t
                i += 1
            }
        }
        T t = p[i]; p[i] = p[hi - 1]; p[hi - 1] = t
        if (i - lo < hi - (i + 1)) {
            sort_qsort_range(p, lo, i, less)
            lo = i + 1
        } else {
            sort_qsort_range(p, i + 1, hi, less)
            hi = i
        }
    }
    if (hi > lo) {
        sort_insertion(p[lo..<hi], less)
    }
}

/// Sorts slice `a` in place using median-of-three quicksort (unstable).
void sort_quick<T>(T[] a, fn<T, T>bool less) {
    if (a.len <= 1) return
    sort_qsort_range(a.ptr, 0, a.len, less)
}

/// Sorts slice `a` using stable bottom-up O(n log n) merge sort.
/// Allocates one temporary buffer of `a.len` elements (freed before return).
void! sort_merge<T>(T[] a, fn<T, T>bool less) {
    if (a.len <= 1) return
    T *buf = calloc<T>(a.len)?
    defer free(buf)
    T *src = a.ptr
    T *dst = buf
    usize width = 1
    while (width < a.len) {
        usize i = 0
        while (i < a.len) {
            const usize left = i
            usize mid = i + width
            if (mid > a.len) mid = a.len
            usize right = i + width * 2
            if (right > a.len) right = a.len
            usize l = left
            usize r = mid
            usize k = left
            while (l < mid && r < right) {
                if (less(src[r], src[l])) {
                    dst[k] = src[r]; r += 1
                } else {
                    dst[k] = src[l]; l += 1
                }
                k += 1
            }
            while (l < mid) { dst[k] = src[l]; l += 1; k += 1 }
            while (r < right) { dst[k] = src[r]; r += 1; k += 1 }
            i += width * 2
        }
        T *tmp = src; src = dst; dst = tmp
        width *= 2
    }
    if (src != a.ptr) {
        memcpy(a.ptr, src, a.len * sizeof(T))
    }
}

static void sort_sift_down<T>(T *p, usize root, usize n, fn<T, T>bool less) {
    for (;;) {
        const usize left = root * 2 + 1
        if (left >= n) return
        usize best = root
        if (less(p[best], p[left])) best = left
        const usize right = left + 1
        if (right < n && less(p[best], p[right])) best = right
        if (best == root) return
        T tmp = p[root]; p[root] = p[best]; p[best] = tmp
        root = best
    }
}

/// Sorts slice `a` in place using O(n log n) heapsort (O(1) extra space).
void sort_heap<T>(T[] a, fn<T, T>bool less) {
    if (a.len <= 1) return
    usize i = a.len / 2
    while (i > 0) {
        i -= 1
        sort_sift_down(a.ptr, i, a.len, less)
    }
    usize end = a.len
    while (end > 1) {
        end -= 1
        T tmp = a[0]; a[0] = a[end]; a[end] = tmp
        sort_sift_down(a.ptr, 0, end, less)
    }
}

/// Returns the first index in sorted slice `a` where `a[i] >= target`.
usize sort_lower_bound<T>(T[] a, T target, fn<T, T>bool less) {
    usize lo = 0
    usize hi = a.len
    while (lo < hi) {
        const usize mid = lo + (hi - lo) / 2
        if (less(a[mid], target)) lo = mid + 1
        else hi = mid
    }
    return lo
}

/// Returns the first index in sorted slice `a` where `target < a[i]`.
usize sort_upper_bound<T>(T[] a, T target, fn<T, T>bool less) {
    usize lo = 0
    usize hi = a.len
    while (lo < hi) {
        const usize mid = lo + (hi - lo) / 2
        if (less(target, a[mid])) hi = mid
        else lo = mid + 1
    }
    return lo
}

/// Deduplicates consecutive equal elements in place; returns new length.
usize sort_unique<T>(T[] a, fn<T, T>bool eq) {
    if (a.len <= 1) return a.len
    usize w = 1
    for (usize r = 1; r < a.len; ++r) {
        if (!eq(a[r], a[w - 1])) {
            a[w] = a[r]
            w += 1
        }
    }
    return w
}

static bool i32_eq(i32 a, i32 b) => a == b

struct SortPair {
    i32 key
    i32 tag
}

static bool sort_pair_less(SortPair a, SortPair b) => a.key < b.key

test "sort insertion quick merge heap bounds unique" {
    i32[8] b1 = { 5, 1, 4, 2, 8, 5, 3, 0 }
    i32[] a1 = b1
    sort_insertion<i32>(a1, cmp_i32_asc)
    assert(sort_is_sorted<i32>(a1, cmp_i32_asc))
    assert(a1[0] == 0 && a1[7] == 8)

    i32[20] b2 = { 19, 3, 17, 1, 15, 5, 13, 7, 11, 9,
                   2, 18, 4, 16, 6, 14, 8, 12, 10, 0 }
    i32[] a2 = b2
    sort_quick<i32>(a2, cmp_i32_asc)
    assert(sort_is_sorted<i32>(a2, cmp_i32_asc))
    assert(a2[0] == 0 && a2[19] == 19)

    i32[8] b3 = { 5, 1, 4, 2, 8, 5, 3, 0 }
    i32[] a3 = b3
    sort_merge<i32>(a3, cmp_i32_asc) catch { assert(false); return }
    assert(sort_is_sorted<i32>(a3, cmp_i32_asc))
    assert(sort_lower_bound<i32>(a3, 5, cmp_i32_asc) == 5)
    assert(sort_upper_bound<i32>(a3, 5, cmp_i32_asc) == 7)
    const usize ulen = sort_unique<i32>(a3, i32_eq)
    assert(ulen == 7)

    i32[8] b4 = { 5, 1, 4, 2, 8, 5, 3, 0 }
    i32[] a4 = b4
    sort_heap<i32>(a4, cmp_i32_desc)
    assert(sort_is_sorted<i32>(a4, cmp_i32_desc))
    sort_reverse<i32>(a4)
    assert(sort_is_sorted<i32>(a4, cmp_i32_asc))

    str[3] wb = { "pear", "apple", "orange" }
    str[] words = wb
    sort_quick<str>(words, cmp_str_asc)
    assert(words[0] == "apple" && words[1] == "orange" && words[2] == "pear")

    str[3] wm = { "zebra", "mango", "banana" }
    str[] wms = wm
    sort_merge<str>(wms, cmp_str_asc) catch { assert(false); return }
    assert(wms[0] == "banana" && wms[1] == "mango" && wms[2] == "zebra")

    SortPair[4] pb = {
        SortPair{ 2, 1 }, SortPair{ 1, 1 },
        SortPair{ 2, 2 }, SortPair{ 1, 2 },
    }
    SortPair[] ps = pb
    sort_merge<SortPair>(ps, sort_pair_less) catch { assert(false); return }
    assert(ps[0].tag == 1 && ps[1].tag == 2)
    assert(ps[2].tag == 1 && ps[3].tag == 2)
}
