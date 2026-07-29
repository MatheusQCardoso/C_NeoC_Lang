#include "emit/emit.h"

#include <string.h>

static void emit_sat_signed(StrBuf *o, const char *suf, const char *ty,
                            const char *min_m, const char *max_m)
{
    sb_printf(o,
        "static inline %s nc_sat_add_%s(%s a, %s b) {\n"
        "    if (b > 0 && a > (%s)%s - b) return %s;\n"
        "    if (b < 0 && a < (%s)%s - b) return %s;\n"
        "    return (%s)(a + b);\n}\n"
        "static inline %s nc_sat_sub_%s(%s a, %s b) {\n"
        "    if (b < 0 && a > (%s)%s + b) return %s;\n"
        "    if (b > 0 && a < (%s)%s + b) return %s;\n"
        "    return (%s)(a - b);\n}\n"
        "static inline %s nc_sat_mul_%s(%s a, %s b) {\n"
        "    if (a == 0 || b == 0) return 0;\n"
        "    if (a > 0 && b > 0 && a > (%s)%s / b) return %s;\n"
        "    if (a > 0 && b < 0 && b < (%s)%s / a) return %s;\n"
        "    if (a < 0 && b > 0 && a < (%s)%s / b) return %s;\n"
        "    if (a < 0 && b < 0 && a < (%s)%s / b) return %s;\n"
        "    return (%s)(a * b);\n}\n",
        ty, suf, ty, ty, ty, max_m, max_m, ty, min_m, min_m, ty,
        ty, suf, ty, ty, ty, max_m, max_m, ty, min_m, min_m, ty,
        ty, suf, ty, ty, ty, max_m, max_m, ty, min_m, min_m,
        ty, min_m, min_m, ty, max_m, max_m, ty);
}

static void emit_sat_unsigned(StrBuf *o, const char *suf, const char *ty,
                              const char *max_m)
{
    sb_printf(o,
        "static inline %s nc_sat_add_%s(%s a, %s b) {\n"
        "    %s r = (%s)(a + b); return r < a ? (%s)%s : r;\n}\n"
        "static inline %s nc_sat_sub_%s(%s a, %s b) {\n"
        "    return a < b ? 0 : (%s)(a - b);\n}\n"
        "static inline %s nc_sat_mul_%s(%s a, %s b) {\n"
        "    if (a != 0 && b > (%s)%s / a) return (%s)%s;\n"
        "    return (%s)(a * b);\n}\n",
        ty, suf, ty, ty, ty, ty, ty, max_m,
        ty, suf, ty, ty, ty,
        ty, suf, ty, ty, ty, max_m, ty, max_m, ty);
}

static void emit_sat_helpers(StrBuf *o, uint32_t mask)
{
    if (mask & (1u << 0))
        emit_sat_signed(o, "i8", "int8_t", "INT8_MIN", "INT8_MAX");
    if (mask & (1u << 1))
        emit_sat_signed(o, "i16", "int16_t", "INT16_MIN", "INT16_MAX");
    if (mask & (1u << 2))
        emit_sat_signed(o, "i32", "int32_t", "INT32_MIN", "INT32_MAX");
    if (mask & (1u << 3))
        emit_sat_signed(o, "i64", "int64_t", "INT64_MIN", "INT64_MAX");
    if (mask & (1u << 4))
        emit_sat_signed(o, "isize", "ptrdiff_t", "PTRDIFF_MIN", "PTRDIFF_MAX");
    if (mask & (1u << 5))
        emit_sat_unsigned(o, "u8", "uint8_t", "UINT8_MAX");
    if (mask & (1u << 6))
        emit_sat_unsigned(o, "u16", "uint16_t", "UINT16_MAX");
    if (mask & (1u << 7))
        emit_sat_unsigned(o, "u32", "uint32_t", "UINT32_MAX");
    if (mask & (1u << 8))
        emit_sat_unsigned(o, "u64", "uint64_t", "UINT64_MAX");
    if (mask & (1u << 9))
        emit_sat_unsigned(o, "usize", "size_t", "SIZE_MAX");
    sb_append_c(o, '\n');
}

static const char *sat_suf(TypeKind k)
{
    switch (k) {
        case TY_I8: return "i8"; case TY_I16: return "i16";
        case TY_I32: return "i32"; case TY_I64: return "i64";
        case TY_ISIZE: return "isize"; case TY_U8: return "u8";
        case TY_U16: return "u16"; case TY_U32: return "u32";
        case TY_U64: return "u64"; case TY_USIZE: return "usize";
        default: return "i32";
    }
}

static const char *wrap_types(TypeKind k, const char **uty)
{
    switch (k) {
        case TY_I8:    *uty = "uint8_t";  return "int8_t";
        case TY_I16:   *uty = "uint16_t"; return "int16_t";
        case TY_I64:   *uty = "uint64_t"; return "int64_t";
        case TY_ISIZE: *uty = "size_t";   return "ptrdiff_t";
        case TY_U8:    *uty = "uint8_t";  return "uint8_t";
        case TY_U16:   *uty = "uint16_t"; return "uint16_t";
        case TY_U32:   *uty = "uint32_t"; return "uint32_t";
        case TY_U64:   *uty = "uint64_t"; return "uint64_t";
        case TY_USIZE: *uty = "size_t";   return "size_t";
        default:       *uty = "uint32_t"; return "int32_t";
    }
}

bool em_wrap_sat_binop(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (ex->op == TOK_PLUS_PCT || ex->op == TOK_MINUS_PCT ||
        ex->op == TOK_STAR_PCT) {
        const char *op = (ex->op == TOK_PLUS_PCT) ? "+" :
                         (ex->op == TOK_MINUS_PCT ? "-" : "*");
        const char *ut = NULL;
        const char *rt = wrap_types(ex->a->ty ? ex->a->ty->kind : TY_I32, &ut);
        sb_printf(sb, "(%s)((%s)(", rt, ut);
        em_expr(e, sb, ex->a, NULL);
        sb_printf(sb, ") %s (%s)(", op, ut);
        em_expr(e, sb, ex->b, NULL);
        sb_append(sb, "))");
        return true;
    }
    if (ex->op == TOK_PLUS_PIPE || ex->op == TOK_MINUS_PIPE ||
        ex->op == TOK_STAR_PIPE) {
        const char *op = (ex->op == TOK_PLUS_PIPE) ? "add" :
                         (ex->op == TOK_MINUS_PIPE ? "sub" : "mul");
        const char *suf = sat_suf(ex->a->ty ? ex->a->ty->kind : TY_I32);
        sb_printf(sb, "nc_sat_%s_%s(", op, suf);
        em_expr(e, sb, ex->a, NULL);
        sb_append(sb, ", ");
        em_expr(e, sb, ex->b, NULL);
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}

static void emit_utf8_helpers(StrBuf *o)
{
    sb_append(o,
        "static inline nc_res_str nc_wstr_to_utf8(nc_wstr ws, "
        "nc_slice_u8 dst) {\n"
        "    size_t out = 0;\n"
        "    for (size_t i = 0; i < ws.len; ++i) {\n"
        "        uint32_t cp = (uint32_t)ws.ptr[i];\n"
        "        if (sizeof(wchar_t) == 2 && cp >= 0xD800u &&\n"
        "            cp <= 0xDBFFu && i + 1 < ws.len) {\n"
        "            uint32_t lo = (uint32_t)ws.ptr[++i];\n"
        "            cp = 0x10000u + (((cp - 0xD800u) << 10) |\n"
        "                             (lo - 0xDC00u));\n"
        "        }\n"
        "        if (cp < 0x80u) {\n"
        "            if (out + 1 > dst.len)\n"
        "                return (nc_res_str){ &NC_ERR_EmptyError, {0} };\n"
        "            dst.ptr[out++] = (uint8_t)cp;\n"
        "        } else if (cp < 0x800u) {\n"
        "            if (out + 2 > dst.len)\n"
        "                return (nc_res_str){ &NC_ERR_EmptyError, {0} };\n"
        "            dst.ptr[out++] = (uint8_t)(0xC0u | (cp >> 6));\n"
        "            dst.ptr[out++] = (uint8_t)(0x80u | (cp & 0x3Fu));\n"
        "        } else if (cp < 0x10000u) {\n"
        "            if (out + 3 > dst.len)\n"
        "                return (nc_res_str){ &NC_ERR_EmptyError, {0} };\n"
        "            dst.ptr[out++] = (uint8_t)(0xE0u | (cp >> 12));\n"
        "            dst.ptr[out++] = (uint8_t)(0x80u | ((cp >> 6) & 0x3Fu));"
        "\n"
        "            dst.ptr[out++] = (uint8_t)(0x80u | (cp & 0x3Fu));\n"
        "        } else {\n"
        "            if (out + 4 > dst.len)\n"
        "                return (nc_res_str){ &NC_ERR_EmptyError, {0} };\n"
        "            dst.ptr[out++] = (uint8_t)(0xF0u | (cp >> 18));\n"
        "            dst.ptr[out++] = "
        "(uint8_t)(0x80u | ((cp >> 12) & 0x3Fu));\n"
        "            dst.ptr[out++] = "
        "(uint8_t)(0x80u | ((cp >> 6) & 0x3Fu));\n"
        "            dst.ptr[out++] = (uint8_t)(0x80u | (cp & 0x3Fu));\n"
        "        }\n"
        "    }\n"
        "    return (nc_res_str){ NULL, { dst.ptr, out, 0 } };\n"
        "}\n\n");
}

static void emit_wstr_conv_helper(StrBuf *o)
{
    sb_append(o,
        "static inline nc_res_wstr nc_str_to_wstr(nc_str s, "
        "nc_slice_wchar dst) {\n"
        "    size_t out = 0;\n"
        "    size_t i = 0;\n"
        "    while (i < s.len) {\n"
        "        uint32_t b = s.ptr[i];\n"
        "        uint32_t cp = b;\n"
        "        if (b < 0x80u) { i += 1; }\n"
        "        else if ((b & 0xE0u) == 0xC0u && i + 1 < s.len) {\n"
        "            cp = ((b & 0x1Fu) << 6) | (s.ptr[i + 1] & 0x3Fu);\n"
        "            i += 2;\n"
        "        } else if ((b & 0xF0u) == 0xE0u && i + 2 < s.len) {\n"
        "            cp = ((b & 0x0Fu) << 12) |\n"
        "                 ((uint32_t)(s.ptr[i + 1] & 0x3Fu) << 6) |\n"
        "                 (s.ptr[i + 2] & 0x3Fu);\n"
        "            i += 3;\n"
        "        } else if (i + 3 < s.len) {\n"
        "            cp = ((b & 0x07u) << 18) |\n"
        "                 ((uint32_t)(s.ptr[i + 1] & 0x3Fu) << 12) |\n"
        "                 ((uint32_t)(s.ptr[i + 2] & 0x3Fu) << 6) |\n"
        "                 (s.ptr[i + 3] & 0x3Fu);\n"
        "            i += 4;\n"
        "        } else { i += 1; }\n"
        "        if (sizeof(wchar_t) == 2 && cp >= 0x10000u) {\n"
        "            if (out + 2 > dst.len)\n"
        "                return (nc_res_wstr){ &NC_ERR_EmptyError, {0} };\n"
        "            cp -= 0x10000u;\n"
        "            dst.ptr[out++] = (wchar_t)(0xD800u + (cp >> 10));\n"
        "            dst.ptr[out++] = (wchar_t)(0xDC00u + (cp & 0x3FFu));\n"
        "        } else {\n"
        "            if (out + 1 > dst.len)\n"
        "                return (nc_res_wstr){ &NC_ERR_EmptyError, {0} };\n"
        "            dst.ptr[out++] = (wchar_t)cp;\n"
        "        }\n"
        "    }\n"
        "    return (nc_res_wstr){ NULL, { dst.ptr, out } };\n"
        "}\n\n");
}

static void emit_sort_helpers(StrBuf *o)
{
    sb_append(o,
        "static inline int nc_cmp_i32(const void *a, const void *b) {\n"
        "    int32_t x = *(const int32_t *)a, y = *(const int32_t *)b;\n"
        "    return (x > y) - (x < y);\n"
        "}\n"
        "static inline int nc_cmp_i64(const void *a, const void *b) {\n"
        "    int64_t x = *(const int64_t *)a, y = *(const int64_t *)b;\n"
        "    return (x > y) - (x < y);\n"
        "}\n"
        "static inline int nc_cmp_f64(const void *a, const void *b) {\n"
        "    double x = *(const double *)a, y = *(const double *)b;\n"
        "    return (x > y) - (x < y);\n"
        "}\n\n");
}

void em_runtime_core(Emitter *e)
{
    StdUsage *u = e->usage;
    StrBuf *o = &e->out;

    if (u->rt_packed) {
        sb_append(o,
            "#ifdef _MSC_VER\n"
            "#define NC_PACKED\n"
            "#else\n"
            "#define NC_PACKED __attribute__((packed))\n"
            "#endif\n\n");
    }

    if (u->rt_bounds || u->rt_trap || u->map_count > 0u || u->rt_str_own) {
        sb_append(o,
            "#ifndef NC_UNLIKELY\n"
            "#if defined(__GNUC__) || defined(__clang__)\n"
            "#define NC_UNLIKELY(x) __builtin_expect(!!(x), 0)\n"
            "#else\n"
            "#define NC_UNLIKELY(x) (x)\n"
            "#endif\n"
            "#endif\n");
    }

    if (u->rt_trap || u->rt_bounds) {
        sb_append(o,
            "#ifndef NC_COLD_NORETURN\n"
            "#if defined(__GNUC__) || defined(__clang__)\n"
            "#define NC_COLD_NORETURN __attribute__((cold, noreturn))\n"
            "#elif defined(_MSC_VER)\n"
            "#define NC_COLD_NORETURN __declspec(noreturn)\n"
            "#else\n"
            "#define NC_COLD_NORETURN\n"
            "#endif\n"
            "#endif\n"
            "static inline NC_COLD_NORETURN void nc_trap(const char *msg, "
            "const char *file, int line) {\n"
            "    fprintf(stderr, \"%s:%d: fatal: %s\\n\", file, line, msg);\n"
            "    abort();\n"
            "}\n\n");
    }

    if (u->rt_error) {
        sb_append(o,
            "typedef struct { const char *name; } nc_error_info;\n"
            "typedef const nc_error_info *nc_error;\n");
        if (u->rt_trap) {
            sb_append(o,
                "static inline NC_COLD_NORETURN void nc_trap_err("
                "nc_error err, const char *file, int line) {\n"
                "    fprintf(stderr, \"%s:%d: fatal: unhandled error %s\\n\",\n"
                "            file, line, err ? err->name : \"unknown\");\n"
                "    abort();\n"
                "}\n");
        }
        sb_append_c(o, '\n');
        em_errors(e);
    }

    if (u->rt_bounds) {
        sb_append(o,
            "static inline size_t nc_bounds_check(size_t idx, size_t len, "
            "const char *file, int line) {\n"
            "#ifdef NEOC_NO_BOUNDS_CHECK\n"
            "    (void)len; (void)file; (void)line;\n"
            "    return idx;\n"
            "#else\n"
            "    if (NC_UNLIKELY(idx >= len))\n"
            "        nc_trap(\"index out of bounds\", file, line);\n"
            "    return idx;\n"
            "#endif\n"
            "}\n"
            "static inline size_t nc_slice_bounds(size_t lo, size_t hi, "
            "size_t len, int incl, const char *file, int line) {\n"
            "#ifdef NEOC_NO_BOUNDS_CHECK\n"
            "    (void)len; (void)file; (void)line;\n"
            "    return incl ? (hi - lo + 1u) : (hi - lo);\n"
            "#else\n"
            "    if (NC_UNLIKELY(lo > hi || (incl ? hi >= len : hi > len)))\n"
            "        nc_trap(\"slice bounds out of range\", file, line);\n"
            "    return incl ? (hi - lo + 1u) : (hi - lo);\n"
            "#endif\n"
            "}\n\n");
    }

    if (u->rt_str) {
        sb_append(o,
            "typedef struct { const uint8_t *ptr; size_t len; "
            "size_t cap; } nc_str;\n");
        if (u->rt_str_eq) {
            sb_append(o,
                "static inline bool nc_str_eq(nc_str a, nc_str b) {\n"
                "    return a.len == b.len && (a.len == 0 ||\n"
                "           memcmp(a.ptr, b.ptr, a.len) == 0);\n"
                "}\n");
        }
        sb_append_c(o, '\n');
    }

    em_str_runtime(e);

    if (u->rt_typeinfo) {
        sb_append(o,
            "typedef struct {\n"
            "    nc_str name;\n"
            "    size_t size;\n"
            "    size_t align;\n"
            "    int32_t kind;\n"
            "} nc_type_info;\n\n");
    }

    if (u->rt_wstr) {
        sb_append(o,
            "typedef struct { const wchar_t *ptr; size_t len; } nc_wstr;\n");
        if (u->rt_wstr_eq) {
            sb_append(o,
                "static inline bool nc_wstr_eq(nc_wstr a, nc_wstr b) {\n"
                "    return a.len == b.len && (a.len == 0 ||\n"
                "           memcmp(a.ptr, b.ptr, "
                "a.len * sizeof(wchar_t)) == 0);\n"
                "}\n");
        }
        if (u->rt_wstr_sw) {
            sb_append(o,
                "static inline bool nc_wstr_starts_with(nc_wstr a, "
                "nc_wstr p) {\n"
                "    return p.len <= a.len && (p.len == 0 ||\n"
                "           memcmp(a.ptr, p.ptr, "
                "p.len * sizeof(wchar_t)) == 0);\n"
                "}\n");
        }
        sb_append_c(o, '\n');
    }

    for (size_t i = 0; i < u->slice_count; ++i) {
        sb_append(o, "typedef struct { ");
        em_type_plain(e, o, u->slices[i].elem);
        sb_printf(o, " *ptr; size_t len; } nc_slice_%s;\n", u->slices[i].key);
    }
    if (u->slice_count > 0u) sb_append_c(o, '\n');
}

void em_runtime_post(Emitter *e)
{
    StdUsage *u = e->usage;
    StrBuf *o = &e->out;

    for (size_t i = 0; i < u->res_count; ++i) {
        const AstType *vt = u->results[i].val_ty;
        sb_append(o, "typedef struct { nc_error err;");
        if (vt && vt->kind != TY_VOID) {
            sb_append_c(o, ' ');
            em_type(e, o, vt, "val");
            sb_append_c(o, ';');
        }
        sb_printf(o, " } nc_res_%s;\n", u->results[i].key);
    }
    if (u->res_count > 0u) sb_append_c(o, '\n');

    if (u->rt_sat_mask) emit_sat_helpers(o, u->rt_sat_mask);
    if (u->rt_sort) emit_sort_helpers(o);
    if (u->rt_utf8) {
        emit_utf8_helpers(o);
        emit_wstr_conv_helper(o);
    }
    if (u->rt_to_cstr) {
        sb_append(o,
            "static inline nc_res_ptr_c_char nc_to_cstr("
            "nc_slice_u8 buf, nc_str s) {\n"
            "    if (s.len + 1u > buf.len)\n"
            "        return (nc_res_ptr_c_char){ &NC_ERR_EmptyError, NULL };\n"
            "    if (s.len > 0u) memcpy(buf.ptr, s.ptr, s.len);\n"
            "    buf.ptr[s.len] = 0;\n"
            "    return (nc_res_ptr_c_char){ NULL, (const char *)buf.ptr };\n"
            "}\n\n");
    }
}

void em_prepare_usage(Arena *arena, StdUsage *usage)
{
    if (usage->rt_str_own) {
        usage->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                          STD_STRING | STD_STDBOOL;
        usage->rt_str = true;
        usage->rt_trap = true;
    }
    if (usage->rt_str_fmt) usage->headers |= STD_STDARG;
    if (usage->rt_trap || usage->rt_bounds)
        usage->headers |= STD_STDIO | STD_STDLIB;
    for (size_t i = 0; i < usage->map_count; ++i) {
        const AstType *kt = usage->maps[i].k_ty;
        if (kt && kt->kind == TY_STR) usage->rt_str_eq = true;
        if (kt && kt->kind == TY_WSTR) usage->rt_wstr_eq = true;
    }
    if (usage->rt_str_eq || usage->rt_wstr_eq || usage->rt_wstr_sw)
        usage->headers |= STD_STRING | STD_STDBOOL;
    if (usage->rt_utf8) {
        usage->headers |= STD_STDINT | STD_WCHAR | STD_STDDEF;
        AstType *u8t = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *wct = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *stt = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *wst = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        u8t->kind = TY_U8;
        wct->kind = TY_WCHAR;
        stt->kind = TY_STR;
        wst->kind = TY_WSTR;
        std_req_slice(usage, arena, u8t);
        std_req_slice(usage, arena, wct);
        std_req_result(usage, arena, stt);
        std_req_result(usage, arena, wst);
        std_req_error(usage, arena, "NC_ERR_EmptyError", "EmptyError");
    }
    if (usage->rt_to_cstr) {
        usage->headers |= STD_STDINT | STD_STDDEF | STD_STRING;
        usage->rt_str = true;
        AstType *u8t = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *ct = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *cpt = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        u8t->kind = TY_U8;
        ct->kind = TY_CHAR;
        ct->is_const = true;
        cpt->kind = TY_PTR;
        cpt->base = ct;
        std_req_slice(usage, arena, u8t);
        std_req_result(usage, arena, cpt);
        std_req_error(usage, arena, "NC_ERR_EmptyError", "EmptyError");
    }
    if (usage->rt_fmt) {
        usage->headers |= STD_STDIO | STD_STDINT | STD_STDDEF;
        AstType *u8t = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        u8t->kind = TY_U8;
        std_req_slice(usage, arena, u8t);
    }
    if (usage->rt_wfmt) {
        usage->headers |= STD_WCHAR | STD_STDDEF;
        AstType *wct = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        wct->kind = TY_WCHAR;
        std_req_slice(usage, arena, wct);
    }
    if (usage->rt_sat_mask) usage->headers |= STD_STDINT;
    if (usage->rt_sort) usage->headers |= STD_STDLIB;
    if (usage->rt_bsearch) usage->headers |= STD_STDDEF;
    if (usage->rt_typeinfo) {
        usage->headers |= STD_STDINT | STD_STDDEF;
        usage->rt_str = true;
    }
    if (usage->map_count > 0u) {
        usage->headers |= STD_STDLIB | STD_STDINT | STD_STDDEF |
                          STD_STRING | STD_STDBOOL;
        usage->rt_trap = true;
    }
}
