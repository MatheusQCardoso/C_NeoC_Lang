#include "std_map/std_map.h"
#include "str.h"

#include <string.h>

typedef struct StdSym {
    const char *name;
    uint32_t hdr;
    bool libm;
} StdSym;

/* Sorted in strict strcmp ASCII order (uppercase < '_' < lowercase). */
static const StdSym STD_SYMS[] = {
    { "CHAR_BIT", STD_LIMITS, false }, { "EINVAL", STD_ERRNO, false },
    { "ERANGE", STD_ERRNO, false }, { "EXIT_FAILURE", STD_STDLIB, false },
    { "EXIT_SUCCESS", STD_STDLIB, false }, { "FILE", STD_STDIO, false },
    { "I", STD_COMPLEX, false }, { "INT_MAX", STD_LIMITS, false },
    { "INT_MIN", STD_LIMITS, false }, { "NULL", STD_STDDEF, false },
    { "_pclose", STD_STDIO, false }, { "_popen", STD_STDIO, false },
    { "abort", STD_STDLIB, false }, { "abs", STD_STDLIB, false },
    { "assert", STD_ASSERT, false }, { "atoi", STD_STDLIB, false },
    { "atomic_fetch_add", STD_STDATOMIC, false },
    { "atomic_load", STD_STDATOMIC, false },
    { "atomic_store", STD_STDATOMIC, false }, { "bsearch", STD_STDLIB, false },
    { "calloc", STD_STDLIB, false }, { "ceil", STD_MATH, true },
    { "cimag", STD_COMPLEX, false }, { "clock", STD_TIME, false },
    { "clock_t", STD_TIME, false }, { "cos", STD_MATH, true },
    { "creal", STD_COMPLEX, false }, { "errno", STD_ERRNO, false },
    { "exit", STD_STDLIB, false }, { "exp", STD_MATH, true },
    { "fabs", STD_MATH, true }, { "false", STD_STDBOOL, false },
    { "fclose", STD_STDIO, false }, { "ferror", STD_STDIO, false },
    { "fflush", STD_STDIO, false }, { "fgetc", STD_STDIO, false },
    { "floor", STD_MATH, true }, { "fopen", STD_STDIO, false },
    { "fprintf", STD_STDIO, false }, { "fputc", STD_STDIO, false },
    { "fputs", STD_STDIO, false }, { "fread", STD_STDIO, false },
    { "free", STD_STDLIB, false }, { "fwrite", STD_STDIO, false },
    { "getenv", STD_STDLIB, false },
    { "int16_t", STD_STDINT, false }, { "int32_t", STD_STDINT, false },
    { "int64_t", STD_STDINT, false }, { "int8_t", STD_STDINT, false },
    { "intptr_t", STD_STDINT, false }, { "isalnum", STD_CTYPE, false },
    { "isalpha", STD_CTYPE, false }, { "isdigit", STD_CTYPE, false },
    { "isprint", STD_CTYPE, false }, { "isspace", STD_CTYPE, false },
    { "iswalpha", STD_WCTYPE, false }, { "iswdigit", STD_WCTYPE, false },
    { "isxdigit", STD_CTYPE, false }, { "jmp_buf", STD_SETJMP, false },
    { "log", STD_MATH, true }, { "longjmp", STD_SETJMP, false },
    { "malloc", STD_STDLIB, false }, { "max_align_t", STD_STDDEF, false },
    { "memchr", STD_STRING, false }, { "memcmp", STD_STRING, false },
    { "memcpy", STD_STRING, false }, { "memmove", STD_STRING, false },
    { "memset", STD_STRING, false }, { "offsetof", STD_STDDEF, false },
    { "pclose", STD_STDIO, false }, { "popen", STD_STDIO, false },
    { "pow", STD_MATH, true }, { "printf", STD_STDIO, false },
    { "pthread_attr_t", STD_PTHREAD, false },
    { "pthread_cond_t", STD_PTHREAD, false },
    { "pthread_create", STD_PTHREAD, false },
    { "pthread_join", STD_PTHREAD, false },
    { "pthread_mutex_init", STD_PTHREAD, false },
    { "pthread_mutex_lock", STD_PTHREAD, false },
    { "pthread_mutex_t", STD_PTHREAD, false },
    { "pthread_mutex_unlock", STD_PTHREAD, false },
    { "pthread_t", STD_PTHREAD, false }, { "ptrdiff_t", STD_STDDEF, false },
    { "putchar", STD_STDIO, false }, { "puts", STD_STDIO, false },
    { "qsort", STD_STDLIB, false }, { "raise", STD_SIGNAL, false },
    { "realloc", STD_STDLIB, false }, { "remove", STD_STDIO, false },
    { "setjmp", STD_SETJMP, false }, { "sig_atomic_t", STD_SIGNAL, false },
    { "signal", STD_SIGNAL, false }, { "sin", STD_MATH, true },
    { "size_t", STD_STDDEF, false }, { "snprintf", STD_STDIO, false },
    { "sprintf", STD_STDIO, false }, { "sqrt", STD_MATH, true },
    { "stderr", STD_STDIO, false }, { "stdin", STD_STDIO, false },
    { "stdout", STD_STDIO, false }, { "strcat", STD_STRING, false },
    { "strchr", STD_STRING, false }, { "strcmp", STD_STRING, false },
    { "strcpy", STD_STRING, false }, { "strlen", STD_STRING, false },
    { "strncat", STD_STRING, false }, { "strncmp", STD_STRING, false },
    { "strncpy", STD_STRING, false }, { "strrchr", STD_STRING, false },
    { "strstr", STD_STRING, false }, { "strtod", STD_STDLIB, false },
    { "strtol", STD_STDLIB, false }, { "strtoul", STD_STDLIB, false },
    { "swprintf", STD_WCHAR, false }, { "tan", STD_MATH, true },
    { "time", STD_TIME, false }, { "time_t", STD_TIME, false },
    { "tolower", STD_CTYPE, false }, { "toupper", STD_CTYPE, false },
    { "towlower", STD_WCTYPE, false }, { "towupper", STD_WCTYPE, false },
    { "true", STD_STDBOOL, false }, { "uint16_t", STD_STDINT, false },
    { "uint32_t", STD_STDINT, false }, { "uint64_t", STD_STDINT, false },
    { "uint8_t", STD_STDINT, false }, { "uintptr_t", STD_STDINT, false },
    { "va_copy", STD_STDARG, false }, { "va_end", STD_STDARG, false },
    { "va_list", STD_STDARG, false }, { "va_start", STD_STDARG, false },
    { "vfprintf", STD_STDIO, false }, { "vsnprintf", STD_STDIO, false },
    { "wchar_t", STD_WCHAR, false }, { "wcscmp", STD_WCHAR, false },
    { "wcslen", STD_WCHAR, false }, { "wprintf", STD_WCHAR, false }
};

void std_usage_init(StdUsage *u)
{
    memset(u, 0, sizeof(*u));
}

bool std_mark_symbol(StdUsage *u, const char *name)
{
    if (!name) return false;
    size_t lo = 0u;
    size_t hi = sizeof(STD_SYMS) / sizeof(STD_SYMS[0]);
    while (lo < hi) {
        size_t mid = lo + (hi - lo) / 2u;
        int cmp = strcmp(STD_SYMS[mid].name, name);
        if (cmp == 0) {
            u->headers |= STD_SYMS[mid].hdr;
            if (STD_SYMS[mid].libm) {
                u->needs_libm = true;
            }
            return true;
        }
        if (cmp < 0) lo = mid + 1u;
        else hi = mid;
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

static const char *type_key_buf(char *buf, size_t bcap, StrBuf *heap,
                                const AstType *ty, size_t *out_len)
{
    size_t len = 0u;
    bool overflow = false;
    /* Small fast path using stack buffer; StrBuf fallback if long */
    if (!ty) {
        memcpy(buf, "void", 5u);
        if (out_len) *out_len = 4u;
        return buf;
    }
    if (ty->kind != TY_PTR && ty->kind != TY_SLICE && ty->kind != TY_MAP) {
        const char *cp = ty->is_const ? "c_" : "";
        const char *base = "t";
        switch (ty->kind) {
            case TY_VOID: base = "void"; break;
            case TY_BOOL: base = "bool"; break;
            case TY_CHAR: base = "char"; break;
            case TY_SCHAR: base = "schar"; break;
            case TY_UCHAR: base = "uchar"; break;
            case TY_SHORT: base = "short"; break;
            case TY_USHORT: base = "ushort"; break;
            case TY_INT: base = "int"; break;
            case TY_UINT: base = "uint"; break;
            case TY_LONG: base = "long"; break;
            case TY_ULONG: base = "ulong"; break;
            case TY_LLONG: base = "llong"; break;
            case TY_ULLONG: base = "ullong"; break;
            case TY_I8: base = "i8"; break;
            case TY_I16: base = "i16"; break;
            case TY_I32: base = "i32"; break;
            case TY_I64: base = "i64"; break;
            case TY_U8: base = "u8"; break;
            case TY_U16: base = "u16"; break;
            case TY_U32: base = "u32"; break;
            case TY_U64: base = "u64"; break;
            case TY_ISIZE: base = "isize"; break;
            case TY_USIZE: base = "usize"; break;
            case TY_F32: base = "f32"; break;
            case TY_F64: base = "f64"; break;
            case TY_LDOUBLE: base = "ldbl"; break;
            case TY_WCHAR: base = "wchar"; break;
            case TY_STR: base = "str"; break;
            case TY_WSTR: base = "wstr"; break;
            case TY_ERROR: base = "err"; break;
            case TY_NAMED: base = ty->name ? ty->name : "named"; break;
            default: base = "t"; break;
        }
        size_t cpl = ty->is_const ? 2u : 0u;
        size_t bl = strlen(base);
        if (cpl + bl + 1u <= bcap) {
            if (cpl) memcpy(buf, cp, cpl);
            memcpy(buf + cpl, base, bl + 1u);
            if (out_len) *out_len = cpl + bl;
            return buf;
        }
        overflow = true;
    }
    (void)overflow;
    sb_init(heap);
    write_type_key(heap, ty);
    len = heap->len;
    if (out_len) *out_len = len;
    return sb_cstr(heap);
}

static SliceReq *req_slice_entry(StdUsage *u, Arena *a, const AstType *elem)
{
    u->headers |= STD_STDDEF;
    std_mark_type(u, elem);
    char kbuf[256];
    StrBuf heap;
    heap.data = NULL;
    size_t klen = 0u;
    const char *k = type_key_buf(kbuf, sizeof(kbuf), &heap, elem, &klen);
    for (size_t i = 0; i < u->slice_count; ++i) {
        if (strcmp(u->slices[i].key, k) == 0) {
            if (heap.data) sb_free(&heap);
            return &u->slices[i];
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
    const char *akey = arena_strdup(a, k, klen);
    char cbuf[272];
    const char *cname = NULL;
    if (klen + 10u <= sizeof(cbuf)) {
        memcpy(cbuf, "nc_slice_", 9u);
        memcpy(cbuf + 9u, k, klen + 1u);
        cname = arena_strdup(a, cbuf, klen + 9u);
    } else {
        StrBuf cb;
        sb_init(&cb);
        sb_printf(&cb, "nc_slice_%s", k);
        cname = arena_strdup(a, sb_cstr(&cb), cb.len);
        sb_free(&cb);
    }
    if (heap.data) sb_free(&heap);
    SliceReq *r = &u->slices[u->slice_count++];
    r->key = akey;
    r->c_name = cname;
    r->elem = elem;
    return r;
}

const char *std_req_slice(StdUsage *u, Arena *a, const AstType *elem)
{
    return req_slice_entry(u, a, elem)->key;
}

const char *std_req_slice_cname(StdUsage *u, Arena *a, const AstType *elem)
{
    return req_slice_entry(u, a, elem)->c_name;
}

static ResultReq *req_result_entry(StdUsage *u, Arena *a,
                                   const AstType *val_ty)
{
    u->headers |= STD_STDDEF;
    u->rt_error = true;
    std_mark_type(u, val_ty);
    char kbuf[256];
    StrBuf heap;
    heap.data = NULL;
    size_t klen = 0u;
    const char *k = type_key_buf(kbuf, sizeof(kbuf), &heap, val_ty, &klen);
    for (size_t i = 0; i < u->res_count; ++i) {
        if (strcmp(u->results[i].key, k) == 0) {
            if (heap.data) sb_free(&heap);
            return &u->results[i];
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
    const char *akey = arena_strdup(a, k, klen);
    char cbuf[272];
    const char *cname = NULL;
    if (klen + 8u <= sizeof(cbuf)) {
        memcpy(cbuf, "nc_res_", 7u);
        memcpy(cbuf + 7u, k, klen + 1u);
        cname = arena_strdup(a, cbuf, klen + 7u);
    } else {
        StrBuf cb;
        sb_init(&cb);
        sb_printf(&cb, "nc_res_%s", k);
        cname = arena_strdup(a, sb_cstr(&cb), cb.len);
        sb_free(&cb);
    }
    if (heap.data) sb_free(&heap);
    ResultReq *r = &u->results[u->res_count++];
    r->key = akey;
    r->c_name = cname;
    r->val_ty = val_ty;
    return r;
}

const char *std_req_result(StdUsage *u, Arena *a, const AstType *val_ty)
{
    return req_result_entry(u, a, val_ty)->key;
}

const char *std_req_result_cname(StdUsage *u, Arena *a, const AstType *val_ty)
{
    return req_result_entry(u, a, val_ty)->c_name;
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

static MapReq *req_map_entry(StdUsage *u, Arena *a, const AstType *k_ty,
                             const AstType *v_ty)
{
    u->headers |= STD_STDLIB | STD_STDINT | STD_STDDEF |
                  STD_STRING | STD_STDBOOL;
    u->rt_trap = true;
    std_mark_type(u, k_ty);
    std_mark_type(u, v_ty);
    char kb[128], vb[128];
    StrBuf kh, vh;
    kh.data = NULL;
    vh.data = NULL;
    size_t kl = 0u, vl = 0u;
    const char *ks = type_key_buf(kb, sizeof(kb), &kh, k_ty, &kl);
    const char *vs = type_key_buf(vb, sizeof(vb), &vh, v_ty, &vl);
    char mk[272];
    StrBuf mheap;
    mheap.data = NULL;
    const char *key = NULL;
    size_t mlen = kl + 1u + vl;
    if (mlen + 1u <= sizeof(mk)) {
        memcpy(mk, ks, kl);
        mk[kl] = '_';
        memcpy(mk + kl + 1u, vs, vl + 1u);
        key = mk;
    } else {
        sb_init(&mheap);
        sb_printf(&mheap, "%s_%s", ks, vs);
        key = sb_cstr(&mheap);
        mlen = mheap.len;
    }
    for (size_t i = 0; i < u->map_count; ++i) {
        if (strcmp(u->maps[i].key, key) == 0) {
            if (mheap.data) sb_free(&mheap);
            if (kh.data) sb_free(&kh);
            if (vh.data) sb_free(&vh);
            return &u->maps[i];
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
    const char *akey = arena_strdup(a, key, mlen);
    char cbuf[288];
    const char *cname = NULL;
    if (mlen + 8u <= sizeof(cbuf)) {
        memcpy(cbuf, "nc_map_", 7u);
        memcpy(cbuf + 7u, key, mlen + 1u);
        cname = arena_strdup(a, cbuf, mlen + 7u);
    } else {
        StrBuf cb;
        sb_init(&cb);
        sb_printf(&cb, "nc_map_%s", key);
        cname = arena_strdup(a, sb_cstr(&cb), cb.len);
        sb_free(&cb);
    }
    if (mheap.data) sb_free(&mheap);
    if (kh.data) sb_free(&kh);
    if (vh.data) sb_free(&vh);
    MapReq *r = &u->maps[u->map_count++];
    r->key = akey;
    r->c_name = cname;
    r->k_ty = k_ty;
    r->v_ty = v_ty;
    return r;
}

const char *std_req_map(StdUsage *u, Arena *a, const AstType *k_ty,
                        const AstType *v_ty)
{
    return req_map_entry(u, a, k_ty, v_ty)->key;
}

const char *std_req_map_cname(StdUsage *u, Arena *a, const AstType *k_ty,
                              const AstType *v_ty)
{
    return req_map_entry(u, a, k_ty, v_ty)->c_name;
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
