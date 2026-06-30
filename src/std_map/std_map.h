#ifndef NEOC_STD_MAP_H
#define NEOC_STD_MAP_H

#include "arena.h"
#include "ast/ast.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum {
    STD_STDIO     = 1u << 0,
    STD_STDLIB    = 1u << 1,
    STD_STDINT    = 1u << 2,
    STD_STDBOOL   = 1u << 3,
    STD_STDDEF    = 1u << 4,
    STD_STRING    = 1u << 5,
    STD_MATH      = 1u << 6,
    STD_WCHAR     = 1u << 7,
    STD_WCTYPE    = 1u << 8,
    STD_ERRNO     = 1u << 9,
    STD_TIME      = 1u << 10,
    STD_ASSERT    = 1u << 11,
    STD_LIMITS    = 1u << 12,
    STD_STDATOMIC = 1u << 13,
    STD_SIGNAL    = 1u << 14,
    STD_SETJMP    = 1u << 15,
    STD_COMPLEX   = 1u << 16,
    STD_PTHREAD   = 1u << 17,
    STD_CTYPE     = 1u << 18,
    STD_STDARG    = 1u << 19
};

typedef struct ExtInclude {
    const char *path;
    bool is_angle;
} ExtInclude;

typedef struct SliceReq {
    const char *key;
    const char *c_name;
    const AstType *elem;
} SliceReq;

typedef struct ResultReq {
    const char *key;
    const char *c_name;
    const AstType *val_ty;
} ResultReq;

typedef struct ErrSymReq {
    const char *c_name;
    const char *display_name;
} ErrSymReq;

typedef struct MapReq {
    const char *key;
    const char *c_name;
    const AstType *k_ty;
    const AstType *v_ty;
} MapReq;

typedef struct StdUsage {
    uint32_t headers;
    bool needs_libm;
    bool rt_trap;
    bool rt_bounds;
    bool rt_str;
    bool rt_str_eq;
    bool rt_str_own;
    bool rt_str_fmt;
    bool rt_str_cat;
    bool rt_wstr;
    bool rt_wstr_eq;
    bool rt_wstr_sw;
    bool rt_utf8;
    bool rt_fmt;
    bool rt_wfmt;
    bool rt_sort;
    bool rt_error;
    uint32_t rt_sat_mask;
    bool rt_packed;
    bool rt_empty_err;
    bool rt_oom_err;
    bool rt_typeinfo;
    bool rt_to_cstr;
    bool rt_bsearch;
    bool has_str_args_main;
    ExtInclude *ext_includes;
    size_t ext_count;
    size_t ext_cap;
    SliceReq *slices;
    size_t slice_count;
    size_t slice_cap;
    ResultReq *results;
    size_t res_count;
    size_t res_cap;
    ErrSymReq *errors;
    size_t err_count;
    size_t err_cap;
    MapReq *maps;
    size_t map_count;
    size_t map_cap;
} StdUsage;

void std_usage_init(StdUsage *u);
bool std_mark_symbol(StdUsage *u, const char *name);
void std_mark_type(StdUsage *u, const AstType *ty);
void std_add_ext_include(StdUsage *u, Arena *a, const char *path,
                         bool is_angle);
const char *std_type_key(Arena *a, const AstType *ty);
const char *std_req_slice(StdUsage *u, Arena *a, const AstType *elem);
const char *std_req_slice_cname(StdUsage *u, Arena *a, const AstType *elem);
const char *std_req_result(StdUsage *u, Arena *a, const AstType *val_ty);
const char *std_req_result_cname(StdUsage *u, Arena *a, const AstType *val_ty);
const char *std_req_error(StdUsage *u, Arena *a, const char *c_name,
                          const char *display_name);
const char *std_req_map(StdUsage *u, Arena *a, const AstType *k_ty,
                        const AstType *v_ty);
const char *std_req_map_cname(StdUsage *u, Arena *a, const AstType *k_ty,
                              const AstType *v_ty);
const char *std_header_name(uint32_t bit);

#endif
