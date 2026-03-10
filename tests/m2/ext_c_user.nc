include "ext_c_lib.h"

i32 main(void) {
    ExtVec a = { .x = 3, .y = 4 }
    ExtVec b = { .x = 5, .y = 6 }
    assert(ext_vec_dot(a, b) == 39)
    println("ext_c_user: OK")
    return 0
}
