#include "ext_c_lib.h"

int ext_vec_dot(ExtVec a, ExtVec b)
{
    return a.x * b.x + a.y * b.y;
}
