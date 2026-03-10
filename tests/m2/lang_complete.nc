#define LC_FLAG 1
#if defined(LC_FLAG)
const bool LC_HAS_FLAG = true
#else
const bool LC_HAS_FLAG = false
#endif

const bool LC_IS_64 = sizeof(usize) == 8
const str LC_LABEL = LC_IS_64 ? "64-bit" : "32-bit"
const str LC_MULTI = """
    line1
    line2
    """
const str LC_ESC = "\x1b[31m"
const i32[2][3] LC_MAT = {
    { 1, 2, 3 },
    { 4, 5, 6 },
}

thread_local u32 tls_counter

alignas(16) struct Aligned16 {
    u8[16] bytes
}

struct Box<T> {
    T val
}

T Box<T>.get() => self.val
void Box<T>.set(T v) {
    self.val = v
}

static i32! ok_val(i32 n) {
    return n * 2
}

i32 main(void) {
    assert(LC_HAS_FLAG)
    assert(LC_LABEL == "64-bit" || LC_LABEL == "32-bit")
    assert(LC_MULTI.len == 11)
    assert(LC_ESC.len == 5)
    assert(LC_MAT[1][2] == 6)

    tls_counter += 1
    assert(tls_counter == 1)

    Aligned16 al = Aligned16{}
    assert(_Alignof(Aligned16) >= 16)
    (void)al

    const i32 a = 5
    assert(a in 0...10)
    assert(a in 0..<6)
    assert(!(a in 6...10))

    const i32 sw = switch (a) {
        ..<0 => -1,
        i32 x if x < 3 => 10,
        i32 x if x < 10 => 20 + x,
        default => 99,
    }
    assert(sw == 25)

    assert(ok_val(21) == 42)

    u8[32] cbuf
    const char *cs = to_cstr(cbuf, "neo") catch return 1
    assert(strcmp(cs, "neo") == 0)

    i32[5] sorted = { 1, 3, 5, 7, 9 }
    const i32 *hit = sorted.binary_search(7)
    const i32 *miss = sorted.binary_search(4)
    assert(hit != nil && *hit == 7 && miss == nil)

    Box<i32> bx = { .val = 10 }
    assert(bx.get() == 10)
    bx.set(42)
    assert(bx.get() == 42)

    println("lang_complete: OK")
    return 0
}
