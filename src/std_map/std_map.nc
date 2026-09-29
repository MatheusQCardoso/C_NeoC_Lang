/* NeoC self-hosted on-demand C STD header registry */

include "../ast/ast"

const u32 NC_STD_STDIO     = 1u << 0
const u32 NC_STD_STDLIB    = 1u << 1
const u32 NC_STD_STDINT    = 1u << 2
const u32 NC_STD_STDBOOL   = 1u << 3
const u32 NC_STD_STDDEF    = 1u << 4
const u32 NC_STD_STRING    = 1u << 5
const u32 NC_STD_MATH      = 1u << 6
const u32 NC_STD_WCHAR     = 1u << 7
const u32 NC_STD_WCTYPE    = 1u << 8
const u32 NC_STD_ERRNO     = 1u << 9
const u32 NC_STD_TIME      = 1u << 10
const u32 NC_STD_ASSERT    = 1u << 11
const u32 NC_STD_LIMITS    = 1u << 12
const u32 NC_STD_STDATOMIC = 1u << 13
const u32 NC_STD_SIGNAL    = 1u << 14
const u32 NC_STD_SETJMP    = 1u << 15
const u32 NC_STD_COMPLEX   = 1u << 16
const u32 NC_STD_PTHREAD   = 1u << 17
const u32 NC_STD_CTYPE     = 1u << 18
const u32 NC_STD_STDARG    = 1u << 19

struct ExtInclude {
    const char *path
    bool is_angle
}

struct SliceReq {
    const char *key
    const char *c_name
    const AstType *elem
}

struct ResultReq {
    const char *key
    const char *c_name
    const AstType *val_ty
}

struct ErrSymReq {
    const char *c_name
    const char *display_name
}

struct MapReq {
    const char *key
    const char *c_name
    const AstType *k_ty
    const AstType *v_ty
}

struct StdUsage {
    u32 headers
    u32 rt_sat_mask
    bool needs_libm
    bool rt_trap
    bool rt_bounds
    bool rt_str
    bool rt_str_own
    bool rt_str_cat
    bool rt_str_fmt
    bool rt_str_eq
    bool rt_wstr
    bool rt_wstr_eq
    bool rt_wstr_sw
    bool rt_utf8
    bool rt_fmt
    bool rt_wfmt
    bool rt_sort
    bool rt_error
    bool rt_packed
    bool rt_empty_err
    bool rt_oom_err
    bool rt_typeinfo
    bool rt_to_cstr
    bool rt_bsearch
    bool has_str_args_main
    ExtInclude *ext_includes
    usize ext_count
    usize ext_cap
    SliceReq *slices
    usize slice_count
    usize slice_cap
    ResultReq *results
    usize res_count
    usize res_cap
    ErrSymReq *errors
    usize err_count
    usize err_cap
    MapReq *maps
    usize map_count
    usize map_cap
}

struct StdSymEntry {
    const char *name
    u32 hdr
    bool libm
}

void nc_std_usage_init(StdUsage *u) {
    memset(u, 0, sizeof(StdUsage))
}

bool nc_std_mark_symbol(StdUsage *u, const char *name) {
    if (name == nil) return false
    static const StdSymEntry syms[141] = {
        { "CHAR_BIT", 1u << 12, false }, { "EINVAL", 1u << 9, false },
        { "ERANGE", 1u << 9, false }, { "EXIT_FAILURE", 1u << 1, false },
        { "EXIT_SUCCESS", 1u << 1, false }, { "FILE", 1u << 0, false },
        { "I", 1u << 16, false }, { "INT_MAX", 1u << 12, false },
        { "INT_MIN", 1u << 12, false }, { "NULL", 1u << 4, false },
        { "_pclose", 1u << 0, false }, { "_popen", 1u << 0, false },
        { "abort", 1u << 1, false }, { "abs", 1u << 1, false },
        { "assert", 1u << 11, false }, { "atoi", 1u << 1, false },
        { "atomic_fetch_add", 1u << 13, false },
        { "atomic_load", 1u << 13, false }, { "atomic_store", 1u << 13, false },
        { "bsearch", 1u << 1, false }, { "calloc", 1u << 1, false },
        { "ceil", 1u << 6, true }, { "cimag", 1u << 16, false },
        { "clock", 1u << 10, false }, { "clock_t", 1u << 10, false },
        { "cos", 1u << 6, true }, { "creal", 1u << 16, false },
        { "errno", 1u << 9, false }, { "exit", 1u << 1, false },
        { "exp", 1u << 6, true }, { "fabs", 1u << 6, true },
        { "false", 1u << 3, false }, { "fclose", 1u << 0, false },
        { "ferror", 1u << 0, false }, { "fflush", 1u << 0, false },
        { "fgetc", 1u << 0, false }, { "floor", 1u << 6, true },
        { "fopen", 1u << 0, false }, { "fprintf", 1u << 0, false },
        { "fputc", 1u << 0, false }, { "fputs", 1u << 0, false },
        { "fread", 1u << 0, false }, { "free", 1u << 1, false },
        { "fwrite", 1u << 0, false }, { "getenv", 1u << 1, false },
        { "gmtime", 1u << 10, false }, { "int16_t", 1u << 2, false },
        { "int32_t", 1u << 2, false }, { "int64_t", 1u << 2, false },
        { "int8_t", 1u << 2, false }, { "intptr_t", 1u << 2, false },
        { "isalnum", 1u << 18, false }, { "isalpha", 1u << 18, false },
        { "isdigit", 1u << 18, false }, { "isprint", 1u << 18, false },
        { "isspace", 1u << 18, false }, { "iswalpha", 1u << 8, false },
        { "iswdigit", 1u << 8, false }, { "isxdigit", 1u << 18, false },
        { "jmp_buf", 1u << 15, false }, { "localtime", 1u << 10, false },
        { "log", 1u << 6, true },
        { "longjmp", 1u << 15, false }, { "malloc", 1u << 1, false },
        { "max_align_t", 1u << 4, false }, { "memchr", 1u << 5, false },
        { "memcmp", 1u << 5, false }, { "memcpy", 1u << 5, false },
        { "memmove", 1u << 5, false }, { "memset", 1u << 5, false },
        { "offsetof", 1u << 4, false }, { "pclose", 1u << 0, false },
        { "popen", 1u << 0, false }, { "pow", 1u << 6, true },
        { "printf", 1u << 0, false }, { "pthread_attr_t", 1u << 17, false },
        { "pthread_cond_t", 1u << 17, false },
        { "pthread_create", 1u << 17, false },
        { "pthread_join", 1u << 17, false },
        { "pthread_mutex_init", 1u << 17, false },
        { "pthread_mutex_lock", 1u << 17, false },
        { "pthread_mutex_t", 1u << 17, false },
        { "pthread_mutex_unlock", 1u << 17, false },
        { "pthread_t", 1u << 17, false }, { "ptrdiff_t", 1u << 4, false },
        { "putchar", 1u << 0, false }, { "puts", 1u << 0, false },
        { "qsort", 1u << 1, false }, { "raise", 1u << 14, false },
        { "realloc", 1u << 1, false }, { "remove", 1u << 0, false },
        { "rename", 1u << 0, false },
        { "setjmp", 1u << 15, false }, { "sig_atomic_t", 1u << 14, false },
        { "signal", 1u << 14, false }, { "sin", 1u << 6, true },
        { "size_t", 1u << 4, false }, { "snprintf", 1u << 0, false },
        { "sprintf", 1u << 0, false }, { "sqrt", 1u << 6, true },
        { "stderr", 1u << 0, false }, { "stdin", 1u << 0, false },
        { "stdout", 1u << 0, false }, { "strcat", 1u << 5, false },
        { "strchr", 1u << 5, false }, { "strcmp", 1u << 5, false },
        { "strcpy", 1u << 5, false }, { "strlen", 1u << 5, false },
        { "strncat", 1u << 5, false }, { "strncmp", 1u << 5, false },
        { "strncpy", 1u << 5, false }, { "strrchr", 1u << 5, false },
        { "strstr", 1u << 5, false }, { "strtod", 1u << 1, false },
        { "strtol", 1u << 1, false }, { "strtoul", 1u << 1, false },
        { "swprintf", 1u << 7, false }, { "system", 1u << 1, false },
        { "tan", 1u << 6, true },
        { "time", 1u << 10, false }, { "time_t", 1u << 10, false },
        { "tolower", 1u << 18, false }, { "toupper", 1u << 18, false },
        { "towlower", 1u << 8, false }, { "towupper", 1u << 8, false },
        { "true", 1u << 3, false }, { "uint16_t", 1u << 2, false },
        { "uint32_t", 1u << 2, false }, { "uint64_t", 1u << 2, false },
        { "uint8_t", 1u << 2, false }, { "uintptr_t", 1u << 2, false },
        { "va_copy", 1u << 19, false }, { "va_end", 1u << 19, false },
        { "va_list", 1u << 19, false }, { "va_start", 1u << 19, false },
        { "vfprintf", 1u << 0, false }, { "vsnprintf", 1u << 0, false },
        { "wchar_t", 1u << 7, false }, { "wcscmp", 1u << 7, false },
        { "wcslen", 1u << 7, false }, { "wprintf", 1u << 7, false },
    }
    usize lo = 0
    usize hi = 141
    while (lo < hi) {
        usize mid = lo + (hi - lo) / 2
        i32 cmp = strcmp(syms[mid].name, name)
        if (cmp == 0) {
            u->headers |= syms[mid].hdr
            if (syms[mid].libm) u->needs_libm = true
            return true
        }
        if (cmp < 0) lo = mid + 1
        else hi = mid
    }
    return false
}

void nc_std_mark_type(StdUsage *u, const AstType *ty) {
    if (ty == nil) return
    if (ty->is_atomic) u->headers |= NC_STD_STDATOMIC
    if (ty->is_complex) u->headers |= NC_STD_COMPLEX
    switch (ty->kind) {
        case .TY_BOOL:
            u->headers |= NC_STD_STDBOOL
            break
        case .TY_I8: case .TY_I16: case .TY_I32: case .TY_I64:
        case .TY_U8: case .TY_U16: case .TY_U32: case .TY_U64:
            u->headers |= NC_STD_STDINT
            break
        case .TY_ISIZE: case .TY_USIZE:
            u->headers |= NC_STD_STDDEF
            break
        case .TY_WCHAR:
            u->headers |= NC_STD_WCHAR
            break
        case .TY_STR:
            u->headers |= NC_STD_STDINT | NC_STD_STDDEF
            u->rt_str = true
            break
        case .TY_WSTR:
            u->headers |= NC_STD_WCHAR | NC_STD_STDDEF
            u->rt_wstr = true
            break
        case .TY_ERROR:
            u->headers |= NC_STD_STDDEF
            u->rt_error = true
            break
        case .TY_NAMED:
            nc_std_mark_symbol(u, ty->name)
            break
        case .TY_PTR:
        case .TY_ARRAY:
            nc_std_mark_type(u, ty->base)
            break
        case .TY_SLICE:
            u->headers |= NC_STD_STDDEF
            nc_std_mark_type(u, ty->base)
            break
        case .TY_RESULT:
            u->headers |= NC_STD_STDDEF
            u->rt_error = true
            nc_std_mark_type(u, ty->base)
            break
        case .TY_MAP:
            u->headers |= NC_STD_STDLIB | NC_STD_STDINT | NC_STD_STDDEF |
                          NC_STD_STRING | NC_STD_STDBOOL
            u->rt_trap = true
            nc_std_mark_type(u, ty->base)
            nc_std_mark_type(u, ty->val_ty)
            break
        case .TY_FN:
            nc_std_mark_type(u, ty->base)
            for (usize i = 0; i < ty->param_count; ++i) {
                nc_std_mark_type(u, ty->params[i])
            }
            break
        default:
            break
    }
}

void nc_std_add_ext_include(StdUsage *u, Arena *a, const char *path,
                            bool is_angle) {
    for (usize i = 0; i < u->ext_count; ++i) {
        if (u->ext_includes[i].is_angle == is_angle &&
            strcmp(u->ext_includes[i].path, path) == 0) {
            return
        }
    }
    if (u->ext_count == u->ext_cap) {
        usize nc = u->ext_cap ? u->ext_cap * 2 : 8
        ExtInclude *ne = (ExtInclude *)nc_arena_alloc(
            a, nc * sizeof(ExtInclude))
        if (u->ext_count > 0) {
            memcpy(ne, u->ext_includes, u->ext_count * sizeof(ExtInclude))
        }
        u->ext_includes = ne
        u->ext_cap = nc
    }
    u->ext_includes[u->ext_count].path =
        nc_arena_strdup(a, path, strlen(path))
    u->ext_includes[u->ext_count].is_angle = is_angle
    u->ext_count += 1
}

static void nc_write_type_key(StrBuf *sb, const AstType *ty) {
    if (ty == nil) { nc_sb_append(sb, "void"); return }
    if (ty->is_const) nc_sb_append(sb, "c_")
    switch (ty->kind) {
        case .TY_VOID: nc_sb_append(sb, "void"); break
        case .TY_BOOL: nc_sb_append(sb, "bool"); break
        case .TY_CHAR: nc_sb_append(sb, "char"); break
        case .TY_SCHAR: nc_sb_append(sb, "schar"); break
        case .TY_UCHAR: nc_sb_append(sb, "uchar"); break
        case .TY_SHORT: nc_sb_append(sb, "short"); break
        case .TY_USHORT: nc_sb_append(sb, "ushort"); break
        case .TY_INT: nc_sb_append(sb, "int"); break
        case .TY_UINT: nc_sb_append(sb, "uint"); break
        case .TY_LONG: nc_sb_append(sb, "long"); break
        case .TY_ULONG: nc_sb_append(sb, "ulong"); break
        case .TY_LLONG: nc_sb_append(sb, "llong"); break
        case .TY_ULLONG: nc_sb_append(sb, "ullong"); break
        case .TY_I8: nc_sb_append(sb, "i8"); break
        case .TY_I16: nc_sb_append(sb, "i16"); break
        case .TY_I32: nc_sb_append(sb, "i32"); break
        case .TY_I64: nc_sb_append(sb, "i64"); break
        case .TY_U8: nc_sb_append(sb, "u8"); break
        case .TY_U16: nc_sb_append(sb, "u16"); break
        case .TY_U32: nc_sb_append(sb, "u32"); break
        case .TY_U64: nc_sb_append(sb, "u64"); break
        case .TY_ISIZE: nc_sb_append(sb, "isize"); break
        case .TY_USIZE: nc_sb_append(sb, "usize"); break
        case .TY_F32: nc_sb_append(sb, "f32"); break
        case .TY_F64: nc_sb_append(sb, "f64"); break
        case .TY_LDOUBLE: nc_sb_append(sb, "ldbl"); break
        case .TY_WCHAR: nc_sb_append(sb, "wchar"); break
        case .TY_STR: nc_sb_append(sb, "str"); break
        case .TY_WSTR: nc_sb_append(sb, "wstr"); break
        case .TY_ERROR: nc_sb_append(sb, "err"); break
        case .TY_NAMED:
            nc_sb_append(sb, ty->name != nil ? ty->name : "named")
            break
        case .TY_PTR:
            nc_sb_append(sb, "ptr_"); nc_write_type_key(sb, ty->base)
            break
        case .TY_SLICE:
            nc_sb_append(sb, "sl_"); nc_write_type_key(sb, ty->base)
            break
        case .TY_MAP:
            nc_sb_append(sb, "map_"); nc_write_type_key(sb, ty->base)
            nc_sb_append_c(sb, '_'); nc_write_type_key(sb, ty->val_ty)
            break
        default:
            nc_sb_append(sb, "t"); break
    }
}

const char *nc_std_type_key(Arena *a, const AstType *ty) {
    StrBuf sb
    nc_sb_init(&sb)
    nc_write_type_key(&sb, ty)
    char *copy = nc_arena_strdup(a, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
    return copy
}

static SliceReq *nc_req_slice_entry(StdUsage *u, Arena *a,
                                     const AstType *elem) {
    u->headers |= NC_STD_STDDEF
    nc_std_mark_type(u, elem)
    StrBuf kb
    nc_sb_init(&kb)
    defer nc_sb_free(&kb)
    nc_write_type_key(&kb, elem)
    const char *ks = nc_sb_cstr(&kb)
    for (usize i = 0; i < u->slice_count; ++i) {
        if (strcmp(u->slices[i].key, ks) == 0) return &u->slices[i]
    }
    const char *key = nc_arena_strdup(a, ks, kb.len)
    StrBuf cb
    nc_sb_init(&cb)
    nc_sb_append(&cb, "nc_slice_")
    nc_sb_append_n(&cb, ks, kb.len)
    const char *cn = nc_arena_strdup(a, nc_sb_cstr(&cb), cb.len)
    nc_sb_free(&cb)
    if (u->slice_count == u->slice_cap) {
        usize nc = u->slice_cap ? u->slice_cap * 2 : 8
        SliceReq *ns = (SliceReq *)nc_arena_alloc(a, nc * sizeof(SliceReq))
        if (u->slice_count > 0) {
            memcpy(ns, u->slices, u->slice_count * sizeof(SliceReq))
        }
        u->slices = ns
        u->slice_cap = nc
    }
    SliceReq *r = &u->slices[u->slice_count]
    u->slice_count += 1
    r->key = key; r->c_name = cn; r->elem = elem
    return r
}

const char *nc_std_req_slice(StdUsage *u, Arena *a, const AstType *elem) {
    return nc_req_slice_entry(u, a, elem)->key
}

const char *nc_std_req_slice_cname(StdUsage *u, Arena *a,
                                   const AstType *elem) {
    return nc_req_slice_entry(u, a, elem)->c_name
}

static ResultReq *nc_req_res_entry(StdUsage *u, Arena *a,
                                   const AstType *val_ty) {
    u->headers |= NC_STD_STDDEF
    u->rt_error = true
    nc_std_mark_type(u, val_ty)
    StrBuf kb
    nc_sb_init(&kb)
    defer nc_sb_free(&kb)
    nc_write_type_key(&kb, val_ty)
    const char *ks = nc_sb_cstr(&kb)
    for (usize i = 0; i < u->res_count; ++i) {
        if (strcmp(u->results[i].key, ks) == 0) return &u->results[i]
    }
    const char *key = nc_arena_strdup(a, ks, kb.len)
    StrBuf cb
    nc_sb_init(&cb)
    nc_sb_append(&cb, "nc_res_")
    nc_sb_append_n(&cb, ks, kb.len)
    const char *cn = nc_arena_strdup(a, nc_sb_cstr(&cb), cb.len)
    nc_sb_free(&cb)
    if (u->res_count == u->res_cap) {
        usize nc = u->res_cap ? u->res_cap * 2 : 8
        ResultReq *nr = (ResultReq *)nc_arena_alloc(a, nc * sizeof(ResultReq))
        if (u->res_count > 0) {
            memcpy(nr, u->results, u->res_count * sizeof(ResultReq))
        }
        u->results = nr
        u->res_cap = nc
    }
    ResultReq *r = &u->results[u->res_count]
    u->res_count += 1
    r->key = key; r->c_name = cn; r->val_ty = val_ty
    return r
}

const char *nc_std_req_result(StdUsage *u, Arena *a, const AstType *val_ty) {
    return nc_req_res_entry(u, a, val_ty)->key
}

const char *nc_std_req_result_cname(StdUsage *u, Arena *a,
                                    const AstType *val_ty) {
    return nc_req_res_entry(u, a, val_ty)->c_name
}

const char *nc_std_req_error(StdUsage *u, Arena *a, const char *c_name,
                             const char *display_name) {
    u->rt_error = true
    for (usize i = 0; i < u->err_count; ++i) {
        if (strcmp(u->errors[i].c_name, c_name) == 0) {
            return u->errors[i].c_name
        }
    }
    if (u->err_count == u->err_cap) {
        usize nc = u->err_cap ? u->err_cap * 2 : 8
        ErrSymReq *ne = (ErrSymReq *)nc_arena_alloc(a, nc * sizeof(ErrSymReq))
        if (u->err_count > 0) {
            memcpy(ne, u->errors, u->err_count * sizeof(ErrSymReq))
        }
        u->errors = ne
        u->err_cap = nc
    }
    u->errors[u->err_count].c_name =
        nc_arena_strdup(a, c_name, strlen(c_name))
    u->errors[u->err_count].display_name =
        nc_arena_strdup(a, display_name, strlen(display_name))
    u->err_count += 1
    return u->errors[u->err_count - 1].c_name
}

static MapReq *nc_req_map_entry(StdUsage *u, Arena *a, const AstType *k_ty,
                                const AstType *v_ty) {
    u->headers |= NC_STD_STDLIB | NC_STD_STDINT | NC_STD_STDDEF |
                  NC_STD_STRING | NC_STD_STDBOOL
    u->rt_trap = true
    nc_std_mark_type(u, k_ty)
    nc_std_mark_type(u, v_ty)
    StrBuf kb
    nc_sb_init(&kb)
    defer nc_sb_free(&kb)
    nc_write_type_key(&kb, k_ty)
    nc_sb_append_c(&kb, '_')
    nc_write_type_key(&kb, v_ty)
    const char *ks = nc_sb_cstr(&kb)
    for (usize i = 0; i < u->map_count; ++i) {
        if (strcmp(u->maps[i].key, ks) == 0) return &u->maps[i]
    }
    const char *key = nc_arena_strdup(a, ks, kb.len)
    StrBuf cb
    nc_sb_init(&cb)
    nc_sb_append(&cb, "nc_map_")
    nc_sb_append_n(&cb, ks, kb.len)
    const char *cn = nc_arena_strdup(a, nc_sb_cstr(&cb), cb.len)
    nc_sb_free(&cb)
    if (u->map_count == u->map_cap) {
        usize nc = u->map_cap ? u->map_cap * 2 : 4
        MapReq *nm = (MapReq *)nc_arena_alloc(a, nc * sizeof(MapReq))
        if (u->map_count > 0) {
            memcpy(nm, u->maps, u->map_count * sizeof(MapReq))
        }
        u->maps = nm
        u->map_cap = nc
    }
    MapReq *r = &u->maps[u->map_count]
    u->map_count += 1
    r->key = key; r->c_name = cn; r->k_ty = k_ty; r->v_ty = v_ty
    return r
}

const char *nc_std_req_map(StdUsage *u, Arena *a, const AstType *k_ty,
                           const AstType *v_ty) {
    return nc_req_map_entry(u, a, k_ty, v_ty)->key
}

const char *nc_std_req_map_cname(StdUsage *u, Arena *a, const AstType *k_ty,
                                 const AstType *v_ty) {
    return nc_req_map_entry(u, a, k_ty, v_ty)->c_name
}

const char *nc_std_header_name(u32 bit) {
    if (bit == NC_STD_STDIO) return "stdio.h"
    if (bit == NC_STD_STDLIB) return "stdlib.h"
    if (bit == NC_STD_STDINT) return "stdint.h"
    if (bit == NC_STD_STDBOOL) return "stdbool.h"
    if (bit == NC_STD_STDDEF) return "stddef.h"
    if (bit == NC_STD_STRING) return "string.h"
    if (bit == NC_STD_MATH) return "math.h"
    if (bit == NC_STD_WCHAR) return "wchar.h"
    if (bit == NC_STD_WCTYPE) return "wctype.h"
    if (bit == NC_STD_ERRNO) return "errno.h"
    if (bit == NC_STD_TIME) return "time.h"
    if (bit == NC_STD_ASSERT) return "assert.h"
    if (bit == NC_STD_LIMITS) return "limits.h"
    if (bit == NC_STD_STDATOMIC) return "stdatomic.h"
    if (bit == NC_STD_SIGNAL) return "signal.h"
    if (bit == NC_STD_SETJMP) return "setjmp.h"
    if (bit == NC_STD_COMPLEX) return "complex.h"
    if (bit == NC_STD_PTHREAD) return "pthread.h"
    if (bit == NC_STD_CTYPE) return "ctype.h"
    if (bit == NC_STD_STDARG) return "stdarg.h"
    return nil
}
