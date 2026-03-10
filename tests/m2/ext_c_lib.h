#ifndef EXT_C_LIB_H
#define EXT_C_LIB_H

typedef struct {
    int x;
    int y;
} ExtVec;

int ext_vec_dot(ExtVec a, ExtVec b);

#endif
