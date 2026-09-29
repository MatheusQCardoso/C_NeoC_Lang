/* Pure-NeoC typed memory utilities (include <neo::mem>) */

void mem_copy<T>(T *dst, const T *src, usize count) {
    if (count == 0 || dst == src) return
    memcpy(dst, src, count * sizeof(T))
}

void mem_move<T>(T *dst, const T *src, usize count) {
    if (count == 0 || dst == src) return
    memmove(dst, src, count * sizeof(T))
}

void mem_zero<T>(T *dst, usize count) {
    if (count == 0) return
    memset(dst, 0, count * sizeof(T))
}

void mem_fill<T>(T *dst, usize count, T val) {
    for (usize i = 0; i < count; ++i) {
        dst[i] = val
    }
}

bool mem_eq<T>(const T *a, const T *b, usize count) {
    if (count == 0) return true
    return memcmp(a, b, count * sizeof(T)) == 0
}

void mem_swap<T>(T *a, T *b) {
    T tmp = *a
    *a = *b
    *b = tmp
}

test "mem copy move fill eq swap" {
    i32[4] src = { 1, 2, 3, 4 }
    i32[4] dst
    mem_zero<i32>(dst, 4)
    assert(dst[0] == 0 && dst[3] == 0)
    mem_copy<i32>(dst, src, 4)
    assert(mem_eq<i32>(dst, src, 4))
    mem_move<i32>(dst + 1, dst, 3)
    assert(dst[0] == 1 && dst[1] == 1 && dst[2] == 2 && dst[3] == 3)
    mem_fill<i32>(dst, 4, 7)
    assert(dst[0] == 7 && dst[3] == 7)
    i32 x = 10
    i32 y = 20
    mem_swap(&x, &y)
    assert(x == 20 && y == 10)
}
