/* Pure-NeoC functional map/filter/reduce helpers (include <neo::iter>) */

include <neo::list>

/// Maps `xs` through `f` into a new `List<U>` (heap or `arena`); call `free()`.
List<U>! iter_map<T, U>(const T[] xs, fn<T>U f, Arena *arena = nil) {
    List<U> out = list_new<U>(arena)
    for (usize i = 0; i < xs.len; ++i) {
        out.push_back(f(xs[i])) catch {
            out.free()
            fail EmptyError
        }
    }
    return out
}

/// Maps `src` through `f` into caller-owned `dst` (zero heap allocation).
void iter_map_into<T, U>(const T[] src, U[] dst, fn<T>U f) {
    const usize n = (src.len < dst.len) ? src.len : dst.len
    for (usize i = 0; i < n; ++i) {
        dst[i] = f(src[i])
    }
}

/// Collects elements matching `pred` into a new `List<T>`; call `free()`.
List<T>! iter_filter<T>(const T[] xs, fn<T>bool pred, Arena *arena = nil) {
    List<T> out = list_new<T>(arena)
    for (usize i = 0; i < xs.len; ++i) {
        if (pred(xs[i])) {
            out.push_back(xs[i]) catch {
                out.free()
                fail EmptyError
            }
        }
    }
    return out
}

/// Writes elements matching `pred` into `dst` and returns count written.
usize iter_filter_into<T>(const T[] src, T[] dst, fn<T>bool pred) {
    usize n = 0
    for (usize i = 0; i < src.len && n < dst.len; ++i) {
        if (pred(src[i])) {
            dst[n] = src[i]
            n += 1
        }
    }
    return n
}

/// Folds `xs` left-to-right starting from `init` using `f(acc, elem)`.
U iter_reduce<T, U>(const T[] xs, U init, fn<U, T>U f) {
    U acc = init
    for (usize i = 0; i < xs.len; ++i) {
        acc = f(acc, xs[i])
    }
    return acc
}

/// Returns true if `pred` holds for at least one element of `xs`.
bool iter_any<T>(const T[] xs, fn<T>bool pred) {
    for (usize i = 0; i < xs.len; ++i) {
        if (pred(xs[i])) return true
    }
    return false
}

/// Returns true if `pred` holds for every element of `xs`.
bool iter_all<T>(const T[] xs, fn<T>bool pred) {
    for (usize i = 0; i < xs.len; ++i) {
        if (!pred(xs[i])) return false
    }
    return true
}

/// Counts how many elements of `xs` satisfy `pred`.
usize iter_count<T>(const T[] xs, fn<T>bool pred) {
    usize n = 0
    for (usize i = 0; i < xs.len; ++i) {
        if (pred(xs[i])) n += 1
    }
    return n
}

/// Returns a pointer to the first element matching `pred`, or `nil`.
const T* iter_find<T>(const T[] xs, fn<T>bool pred) {
    for (usize i = 0; i < xs.len; ++i) {
        if (pred(xs[i])) return &xs.ptr[i]
    }
    return nil
}

/// Calls `f(elem)` on each element of `xs` in order.
void iter_for_each<T>(const T[] xs, fn<T> f) {
    for (usize i = 0; i < xs.len; ++i) {
        f(xs[i])
    }
}

/// Returns a new map with each value transformed by `f` (pointer avoids clone).
map<K, V2> map_values<K, V, V2>(map<K, V> *m, fn<V>V2 f) {
    map<K, V2> out = {0}
    for (K k, V v in *m) {
        out[k] = f(v)
    }
    return out
}

/// Returns a new map containing only entries where `pred(key, val)` is true.
map<K, V> map_filter<K, V>(map<K, V> *m, fn<K, V>bool pred) {
    map<K, V> out = {0}
    for (K k, V v in *m) {
        if (pred(k, v)) out[k] = v
    }
    return out
}

/// Folds entries of `*m` from `init` using `f(acc, key, val)`.
U map_reduce<K, V, U>(map<K, V> *m, U init, fn<U, K, V>U f) {
    U acc = init
    for (K k, V v in *m) {
        acc = f(acc, k, v)
    }
    return acc
}

/// Collects all keys of `*m` into a new `List<K>`; call `free()`.
List<K>! map_keys<K, V>(map<K, V> *m, Arena *arena = nil) {
    List<K> out = list_new<K>(arena)
    for (K k, V _ in *m) {
        out.push_back(k) catch {
            out.free()
            fail EmptyError
        }
    }
    return out
}

/// Collects all values of `*m` into a new `List<V>`; call `free()`.
List<V>! map_vals<K, V>(map<K, V> *m, Arena *arena = nil) {
    List<V> out = list_new<V>(arena)
    for (K _, V v in *m) {
        out.push_back(v) catch {
            out.free()
            fail EmptyError
        }
    }
    return out
}

static i64 it_to_i64_sq(i32 x) => (i64)x * (i64)x
static bool it_is_even(i32 x) => (x % 2) == 0
static bool it_is_gt3(i32 x) => x > 3
static bool it_is_pos(i32 x) => x > 0
static i64 it_sum(i64 acc, i32 x) => acc + (i64)x
static i32 it_acc_side = 0
static void it_visit(i32 x) { it_acc_side += x }
static i64 it_val_double(i32 v) => (i64)v * 2
static bool it_entry_ge2(str _, i32 v) => v >= 2
static i64 it_entry_sum(i64 acc, str _, i32 v) => acc + (i64)v

test "iter map filter reduce on arrays slices lists and maps" {
    const i32[5] arr = { 1, 2, 3, 4, 5 }
    List<i64> sq = iter_map(arr, it_to_i64_sq) catch { assert(false) }
    defer sq.free()
    assert(sq.len == 5 && sq.get(0) == 1 && sq.get(4) == 25)

    i64[5] dst_sq = {0}
    iter_map_into(arr, dst_sq, it_to_i64_sq)
    assert(dst_sq[2] == 9 && dst_sq[4] == 25)

    List<i32> ev = iter_filter(arr, it_is_even) catch { assert(false) }
    defer ev.free()
    assert(ev.len == 2 && ev.get(0) == 2 && ev.get(1) == 4)

    i32[5] dst_ev = {0}
    const usize ne = iter_filter_into(arr, dst_ev, it_is_even)
    assert(ne == 2 && dst_ev[0] == 2 && dst_ev[1] == 4)

    assert(iter_reduce(arr, (i64)0, it_sum) == 15)
    assert(iter_any(arr, it_is_gt3))
    assert(iter_all(arr, it_is_pos))
    assert(iter_count(arr, it_is_even) == 2)
    const i32 *found = iter_find(arr, it_is_gt3)
    assert(found != nil && *found == 4)

    it_acc_side = 0
    iter_for_each(ev.slice(), it_visit)
    assert(it_acc_side == 6)

    map<str, i32> m = {0}
    defer m.free()
    m["a"] = 1
    m["b"] = 2
    m["c"] = 3
    map<str, i64> dbl = map_values(&m, it_val_double)
    defer dbl.free()
    assert(dbl.len == 3 && dbl["b"] == 4 && dbl["c"] == 6)

    map<str, i32> flt = map_filter(&m, it_entry_ge2)
    defer flt.free()
    assert(flt.len == 2 && flt.has("b") && flt.has("c") && !flt.has("a"))

    assert(map_reduce(&m, (i64)0, it_entry_sum) == 6)
    List<str> ks = map_keys(&m) catch { assert(false) }
    defer ks.free()
    List<i32> vs = map_vals(&m) catch { assert(false) }
    defer vs.free()
    assert(ks.len == 3 && vs.len == 3)
}
