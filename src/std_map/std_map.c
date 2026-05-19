#include "std_map/std_map.h"
#include "str.h"

#include <string.h>

typedef struct StdSym {
    const char *name;
    uint32_t hdr;
    bool libm;
} StdSym;

static const StdSym STD_SYMS[] = {
    { "printf", STD_STDIO, false }, { "fprintf", STD_STDIO, false },
    { "snprintf", STD_STDIO, false }, { "sprintf", STD_STDIO, false },
    { "vsnprintf", STD_STDIO, false }, { "vfprintf", STD_STDIO, false },
    { "fputc", STD_STDIO, false }, { "fgetc", STD_STDIO, false },
    { "ferror", STD_STDIO, false }, { "remove", STD_STDIO, false },
    { "popen", STD_STDIO, false }, { "pclose", STD_STDIO, false },
    { "_popen", STD_STDIO, false }, { "_pclose", STD_STDIO, false },
    { "puts", STD_STDIO, false }, { "fputs", STD_STDIO, false },
    { "putchar", STD_STDIO, false }, { "fopen", STD_STDIO, false },
    { "fclose", STD_STDIO, false }, { "fread", STD_STDIO, false },
    { "fwrite", STD_STDIO, false }, { "fflush", STD_STDIO, false },
    { "FILE", STD_STDIO, false }, { "stderr", STD_STDIO, false },
    { "stdout", STD_STDIO, false }, { "stdin", STD_STDIO, false },

    { "malloc", STD_STDLIB, false }, { "calloc", STD_STDLIB, false },
    { "realloc", STD_STDLIB, false }, { "free", STD_STDLIB, false },
    { "exit", STD_STDLIB, false }, { "abort", STD_STDLIB, false },
    { "EXIT_SUCCESS", STD_STDLIB, false },
    { "EXIT_FAILURE", STD_STDLIB, false },
    { "qsort", STD_STDLIB, false }, { "bsearch", STD_STDLIB, false },
    { "strtol", STD_STDLIB, false }, { "strtoul", STD_STDLIB, false },
    { "strtod", STD_STDLIB, false }, { "atoi", STD_STDLIB, false },
    { "abs", STD_STDLIB, false },

    { "NULL", STD_STDDEF, false }, { "size_t", STD_STDDEF, false },
    { "ptrdiff_t", STD_STDDEF, false }, { "max_align_t", STD_STDDEF, false },
    { "offsetof", STD_STDDEF, false },

    { "true", STD_STDBOOL, false }, { "false", STD_STDBOOL, false },

    { "int8_t", STD_STDINT, false }, { "int16_t", STD_STDINT, false },
    { "int32_t", STD_STDINT, false }, { "int64_t", STD_STDINT, false },
    { "uint8_t", STD_STDINT, false }, { "uint16_t", STD_STDINT, false },
    { "uint32_t", STD_STDINT, false }, { "uint64_t", STD_STDINT, false },
    { "intptr_t", STD_STDINT, false }, { "uintptr_t", STD_STDINT, false },

    { "memcpy", STD_STRING, false }, { "memmove", STD_STRING, false },
    { "memset", STD_STRING, false }, { "memcmp", STD_STRING, false },
    { "strlen", STD_STRING, false }, { "strcmp", STD_STRING, false },
    { "strncmp", STD_STRING, false }, { "strcat", STD_STRING, false },
    { "strncat", STD_STRING, false }, { "strcpy", STD_STRING, false },
    { "strncpy", STD_STRING, false }, { "strstr", STD_STRING, false },
    { "strchr", STD_STRING, false }, { "strrchr", STD_STRING, false },
    { "memchr", STD_STRING, false },

    { "sqrt", STD_MATH, true }, { "sin", STD_MATH, true },
    { "cos", STD_MATH, true }, { "tan", STD_MATH, true },
    { "pow", STD_MATH, true }, { "floor", STD_MATH, true },
    { "ceil", STD_MATH, true }, { "fabs", STD_MATH, true },
    { "log", STD_MATH, true }, { "exp", STD_MATH, true },

    { "wchar_t", STD_WCHAR, false }, { "wcslen", STD_WCHAR, false },
    { "wcscmp", STD_WCHAR, false }, { "wprintf", STD_WCHAR, false },
    { "swprintf", STD_WCHAR, false },

    { "iswalpha", STD_WCTYPE, false }, { "iswdigit", STD_WCTYPE, false },
    { "towupper", STD_WCTYPE, false }, { "towlower", STD_WCTYPE, false },

    { "errno", STD_ERRNO, false }, { "ERANGE", STD_ERRNO, false },
    { "EINVAL", STD_ERRNO, false },

    { "time", STD_TIME, false }, { "time_t", STD_TIME, false },
    { "clock", STD_TIME, false }, { "clock_t", STD_TIME, false },

    { "assert", STD_ASSERT, false },

    { "CHAR_BIT", STD_LIMITS, false }, { "INT_MAX", STD_LIMITS, false },
    { "INT_MIN", STD_LIMITS, false },

    { "atomic_fetch_add", STD_STDATOMIC, false },
    { "atomic_load", STD_STDATOMIC, false },
    { "atomic_store", STD_STDATOMIC, false },

    { "sig_atomic_t", STD_SIGNAL, false }, { "signal", STD_SIGNAL, false },
    { "raise", STD_SIGNAL, false },

    { "jmp_buf", STD_SETJMP, false }, { "setjmp", STD_SETJMP, false },
    { "longjmp", STD_SETJMP, false },

    { "I", STD_COMPLEX, false }, { "creal", STD_COMPLEX, false },
    { "cimag", STD_COMPLEX, false },

    { "pthread_t", STD_PTHREAD, false },
    { "pthread_mutex_t", STD_PTHREAD, false },
    { "pthread_cond_t", STD_PTHREAD, false },
    { "pthread_attr_t", STD_PTHREAD, false },
    { "pthread_create", STD_PTHREAD, false },
    { "pthread_join", STD_PTHREAD, false },
    { "pthread_mutex_init", STD_PTHREAD, false },
    { "pthread_mutex_lock", STD_PTHREAD, false },
    { "pthread_mutex_unlock", STD_PTHREAD, false },

    { "isalnum", STD_CTYPE, false }, { "isalpha", STD_CTYPE, false },
    { "isdigit", STD_CTYPE, false }, { "isxdigit", STD_CTYPE, false },
    { "isspace", STD_CTYPE, false }, { "isprint", STD_CTYPE, false },
    { "tolower", STD_CTYPE, false }, { "toupper", STD_CTYPE, false },

    { "va_list", STD_STDARG, false }, { "va_start", STD_STDARG, false },
    { "va_end", STD_STDARG, false }, { "va_copy", STD_STDARG, false }
};

void std_usage_init(StdUsage *u)
{
    memset(u, 0, sizeof(*u));
}

bool std_mark_symbol(StdUsage *u, const char *name)
{
    if (!name) return false;
    size_t n = sizeof(STD_SYMS) / sizeof(STD_SYMS[0]);
    for (size_t i = 0; i < n; ++i) {
        if (strcmp(STD_SYMS[i].name, name) == 0) {
            u->headers |= STD_SYMS[i].hdr;
            if (STD_SYMS[i].libm) {
                u->needs_libm = true;
            }
            return true;
        }
    }
    return false;
}

void std_mark_type(StdUsage *u, const AstType *ty)
{
    if (!ty) return;
    if (ty->is_atomic) u->headers |= STD_STDATOMIC;
    if (ty->is_complex) u->headers |= STD_COMPLEX;
    switch (ty->kind) {
        case TY_BOOL:
            u->headers |= STD_STDBOOL;
            break;
        case TY_I8: case TY_I16: case TY_I32: case TY_I64:
        case TY_U8: case TY_U16: case TY_U32: case TY_U64:
            u->headers |= STD_STDINT;
            break;
        case TY_ISIZE: case TY_USIZE:
            u->headers |= STD_STDDEF;
            break;
        case TY_WCHAR:
            u->headers |= STD_WCHAR;
            break;
        case TY_STR:
            u->headers |= STD_STDINT | STD_STDDEF;
            u->rt_str = true;
            break;
        case TY_STRING:
            u->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                          STD_STRING | STD_STDBOOL;
            u->rt_str = true;
            u->rt_string = true;
            u->rt_trap = true;
            break;
        case TY_WSTR:
            u->headers |= STD_WCHAR | STD_STDDEF;
            u->rt_wstr = true;
            break;
        case TY_ERROR:
            u->headers |= STD_STDDEF;
            u->rt_error = true;
            break;
        case TY_NAMED:
            std_mark_symbol(u, ty->name);
            break;
        case TY_PTR:
        case TY_ARRAY:
            std_mark_type(u, ty->base);
            break;
        case TY_SLICE:
            u->headers |= STD_STDDEF;
            std_mark_type(u, ty->base);
            break;
        case TY_RESULT:
            u->headers |= STD_STDDEF;
            u->rt_error = true;
            std_mark_type(u, ty->base);
            break;
        case TY_MAP:
            u->headers |= STD_STDLIB | STD_STDINT | STD_STDDEF |
                          STD_STRING | STD_STDBOOL;
            u->rt_trap = true;
            std_mark_type(u, ty->base);
            std_mark_type(u, ty->val_ty);
            break;
        case TY_FN:
            std_mark_type(u, ty->base);
            for (size_t i = 0; i < ty->param_count; ++i) {
                std_mark_type(u, ty->params[i]);
            }
            break;
        default:
            break;
    }
}

void std_add_ext_include(StdUsage *u, Arena *a, const char *path,
                         bool is_angle)
{
    for (size_t i = 0; i < u->ext_count; ++i) {
        if (u->ext_includes[i].is_angle == is_angle &&
            strcmp(u->ext_includes[i].path, path) == 0) {
            return;
        }
    }
    if (u->ext_count == u->ext_cap) {
        size_t nc = u->ext_cap ? u->ext_cap * 2u : 8u;
        ExtInclude *ne = (ExtInclude *)arena_alloc(
            a, nc * sizeof(ExtInclude));
        if (u->ext_count > 0u) {
            memcpy(ne, u->ext_includes, u->ext_count * sizeof(ExtInclude));
        }
        u->ext_includes = ne;
        u->ext_cap = nc;
    }
    u->ext_includes[u->ext_count].path = arena_strdup(a, path, strlen(path));
    u->ext_includes[u->ext_count].is_angle = is_angle;
    u->ext_count++;
}

static void write_type_key(StrBuf *sb, const AstType *ty)
{
    if (!ty) { sb_append(sb, "void"); return; }
    if (ty->is_const) sb_append(sb, "c_");
    switch (ty->kind) {
        case TY_VOID: sb_append(sb, "void"); break;
        case TY_BOOL: sb_append(sb, "bool"); break;
        case TY_CHAR: sb_append(sb, "char"); break;
        case TY_SCHAR: sb_append(sb, "schar"); break;
        case TY_UCHAR: sb_append(sb, "uchar"); break;
        case TY_SHORT: sb_append(sb, "short"); break;
        case TY_USHORT: sb_append(sb, "ushort"); break;
        case TY_INT: sb_append(sb, "int"); break;
        case TY_UINT: sb_append(sb, "uint"); break;
        case TY_LONG: sb_append(sb, "long"); break;
        case TY_ULONG: sb_append(sb, "ulong"); break;
        case TY_LLONG: sb_append(sb, "llong"); break;
        case TY_ULLONG: sb_append(sb, "ullong"); break;
        case TY_I8: sb_append(sb, "i8"); break;
        case TY_I16: sb_append(sb, "i16"); break;
        case TY_I32: sb_append(sb, "i32"); break;
        case TY_I64: sb_append(sb, "i64"); break;
        case TY_U8: sb_append(sb, "u8"); break;
        case TY_U16: sb_append(sb, "u16"); break;
        case TY_U32: sb_append(sb, "u32"); break;
        case TY_U64: sb_append(sb, "u64"); break;
        case TY_ISIZE: sb_append(sb, "isize"); break;
        case TY_USIZE: sb_append(sb, "usize"); break;
        case TY_F32: sb_append(sb, "f32"); break;
        case TY_F64: sb_append(sb, "f64"); break;
        case TY_LDOUBLE: sb_append(sb, "ldbl"); break;
        case TY_WCHAR: sb_append(sb, "wchar"); break;
        case TY_STR: sb_append(sb, "str"); break;
        case TY_STRING: sb_append(sb, "string"); break;
        case TY_WSTR: sb_append(sb, "wstr"); break;
        case TY_ERROR: sb_append(sb, "err"); break;
        case TY_NAMED: sb_append(sb, ty->name ? ty->name : "named"); break;
        case TY_PTR:
            sb_append(sb, "ptr_");
            write_type_key(sb, ty->base);
            break;
        case TY_SLICE:
            sb_append(sb, "sl_");
            write_type_key(sb, ty->base);
            break;
        case TY_MAP:
            sb_append(sb, "map_");
            write_type_key(sb, ty->base);
            sb_append_c(sb, '_');
            write_type_key(sb, ty->val_ty);
            break;
        default:
            sb_append(sb, "t");
            break;
    }
}

const char *std_type_key(Arena *a, const AstType *ty)
{
    StrBuf sb;
    sb_init(&sb);
    write_type_key(&sb, ty);
    char *copy = arena_strdup(a, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    return copy;
}

const char *std_req_slice(StdUsage *u, Arena *a, const AstType *elem)
{
    u->headers |= STD_STDDEF;
    std_mark_type(u, elem);
    const char *key = std_type_key(a, elem);
    for (size_t i = 0; i < u->slice_count; ++i) {
        if (strcmp(u->slices[i].key, key) == 0) {
            return u->slices[i].key;
        }
    }
    if (u->slice_count == u->slice_cap) {
        size_t nc = u->slice_cap ? u->slice_cap * 2u : 8u;
        SliceReq *ns = (SliceReq *)arena_alloc(a, nc * sizeof(SliceReq));
        if (u->slice_count > 0u) {
            memcpy(ns, u->slices, u->slice_count * sizeof(SliceReq));
        }
        u->slices = ns;
        u->slice_cap = nc;
    }
    u->slices[u->slice_count].key = key;
    u->slices[u->slice_count].elem = elem;
    u->slice_count++;
    return key;
}

const char *std_req_result(StdUsage *u, Arena *a, const AstType *val_ty)
{
    u->headers |= STD_STDDEF;
    u->rt_error = true;
    std_mark_type(u, val_ty);
    const char *key = std_type_key(a, val_ty);
    for (size_t i = 0; i < u->res_count; ++i) {
        if (strcmp(u->results[i].key, key) == 0) {
            return u->results[i].key;
        }
    }
    if (u->res_count == u->res_cap) {
        size_t nc = u->res_cap ? u->res_cap * 2u : 8u;
        ResultReq *nr = (ResultReq *)arena_alloc(a, nc * sizeof(ResultReq));
        if (u->res_count > 0u) {
            memcpy(nr, u->results, u->res_count * sizeof(ResultReq));
        }
        u->results = nr;
        u->res_cap = nc;
    }
    u->results[u->res_count].key = key;
    u->results[u->res_count].val_ty = val_ty;
    u->res_count++;
    return key;
}

const char *std_req_error(StdUsage *u, Arena *a, const char *c_name,
                          const char *display_name)
{
    u->rt_error = true;
    for (size_t i = 0; i < u->err_count; ++i) {
        if (strcmp(u->errors[i].c_name, c_name) == 0) {
            return u->errors[i].c_name;
        }
    }
    if (u->err_count == u->err_cap) {
        size_t nc = u->err_cap ? u->err_cap * 2u : 8u;
        ErrSymReq *ne = (ErrSymReq *)arena_alloc(a, nc * sizeof(ErrSymReq));
        if (u->err_count > 0u) {
            memcpy(ne, u->errors, u->err_count * sizeof(ErrSymReq));
        }
        u->errors = ne;
        u->err_cap = nc;
    }
    u->errors[u->err_count].c_name = arena_strdup(a, c_name, strlen(c_name));
    u->errors[u->err_count].display_name =
        arena_strdup(a, display_name, strlen(display_name));
    u->err_count++;
    return u->errors[u->err_count - 1u].c_name;
}

const char *std_req_map(StdUsage *u, Arena *a, const AstType *k_ty,
                        const AstType *v_ty)
{
    u->headers |= STD_STDLIB | STD_STDINT | STD_STDDEF |
                  STD_STRING | STD_STDBOOL;
    u->rt_trap = true;
    std_mark_type(u, k_ty);
    std_mark_type(u, v_ty);
    StrBuf sb;
    sb_init(&sb);
    sb_printf(&sb, "%s_%s", std_type_key(a, k_ty), std_type_key(a, v_ty));
    const char *key = arena_strdup(a, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    for (size_t i = 0; i < u->map_count; ++i) {
        if (strcmp(u->maps[i].key, key) == 0) {
            return u->maps[i].key;
        }
    }
    if (u->map_count == u->map_cap) {
        size_t nc = u->map_cap ? u->map_cap * 2u : 4u;
        MapReq *nm = (MapReq *)arena_alloc(a, nc * sizeof(MapReq));
        if (u->map_count > 0u) {
            memcpy(nm, u->maps, u->map_count * sizeof(MapReq));
        }
        u->maps = nm;
        u->map_cap = nc;
    }
    u->maps[u->map_count].key = key;
    u->maps[u->map_count].k_ty = k_ty;
    u->maps[u->map_count].v_ty = v_ty;
    u->map_count++;
    return key;
}

const char *std_header_name(uint32_t bit)
{
    switch (bit) {
        case STD_STDIO:     return "stdio.h";
        case STD_STDLIB:    return "stdlib.h";
        case STD_STDINT:    return "stdint.h";
        case STD_STDBOOL:   return "stdbool.h";
        case STD_STDDEF:    return "stddef.h";
        case STD_STRING:    return "string.h";
        case STD_MATH:      return "math.h";
        case STD_WCHAR:     return "wchar.h";
        case STD_WCTYPE:    return "wctype.h";
        case STD_ERRNO:     return "errno.h";
        case STD_TIME:      return "time.h";
        case STD_ASSERT:    return "assert.h";
        case STD_LIMITS:    return "limits.h";
        case STD_STDATOMIC: return "stdatomic.h";
        case STD_SIGNAL:    return "signal.h";
        case STD_SETJMP:    return "setjmp.h";
        case STD_COMPLEX:   return "complex.h";
        case STD_PTHREAD:   return "pthread.h";
        case STD_CTYPE:     return "ctype.h";
        case STD_STDARG:    return "stdarg.h";
        default:            return NULL;
    }
}
