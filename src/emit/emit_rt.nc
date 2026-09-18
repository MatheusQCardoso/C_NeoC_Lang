/* NeoC self-hosted C11 runtime helper emitter */

include "emit_types"

static void nc_emit_sat_signed(StrBuf *o, const char *suf, const char *ty,
                               const char *min_m, const char *max_m) {
    nc_sb_printf(o, "static inline %s nc_sat_add_%s(%s a, %s b) {\n",
                 ty, suf, ty, ty)
    nc_sb_printf(o, "    if (b > 0 && a > (%s)%s - b) return %s;\n",
                 ty, max_m, max_m)
    nc_sb_printf(o, "    if (b < 0 && a < (%s)%s - b) return %s;\n",
                 ty, min_m, min_m)
    nc_sb_printf(o, "    return (%s)(a + b);\n}\n", ty)
    nc_sb_printf(o, "static inline %s nc_sat_sub_%s(%s a, %s b) {\n",
                 ty, suf, ty, ty)
    nc_sb_printf(o, "    if (b < 0 && a > (%s)%s + b) return %s;\n",
                 ty, max_m, max_m)
    nc_sb_printf(o, "    if (b > 0 && a < (%s)%s + b) return %s;\n",
                 ty, min_m, min_m)
    nc_sb_printf(o, "    return (%s)(a - b);\n}\n", ty)
    nc_sb_printf(o, "static inline %s nc_sat_mul_%s(%s a, %s b) {\n",
                 ty, suf, ty, ty)
    nc_sb_append(o, "    if (a == 0 || b == 0) return 0;\n")
    nc_sb_printf(o, "    if (a > 0 && b > 0 && a > (%s)%s / b) return %s;\n",
                 ty, max_m, max_m)
    nc_sb_printf(o, "    if (a > 0 && b < 0 && b < (%s)%s / a) return %s;\n",
                 ty, min_m, min_m)
    nc_sb_printf(o, "    if (a < 0 && b > 0 && a < (%s)%s / b) return %s;\n",
                 ty, min_m, min_m)
    nc_sb_printf(o, "    if (a < 0 && b < 0 && a < (%s)%s / b) return %s;\n",
                 ty, max_m, max_m)
    nc_sb_printf(o, "    return (%s)(a * b);\n}\n", ty)
}

static void nc_emit_sat_unsigned(StrBuf *o, const char *suf, const char *ty,
                                 const char *max_m) {
    nc_sb_printf(o, "static inline %s nc_sat_add_%s(%s a, %s b) {\n",
                 ty, suf, ty, ty)
    nc_sb_printf(o, "    %s r = (%s)(a + b); return r < a ? (%s)%s : r;\n}\n",
                 ty, ty, ty, max_m)
    nc_sb_printf(o, "static inline %s nc_sat_sub_%s(%s a, %s b) {\n",
                 ty, suf, ty, ty)
    nc_sb_printf(o, "    return a < b ? 0 : (%s)(a - b);\n}\n", ty)
    nc_sb_printf(o, "static inline %s nc_sat_mul_%s(%s a, %s b) {\n",
                 ty, suf, ty, ty)
    nc_sb_printf(o, "    if (a != 0 && b > (%s)%s / a) return (%s)%s;\n",
                 ty, max_m, ty, max_m)
    nc_sb_printf(o, "    return (%s)(a * b);\n}\n", ty)
}

static void nc_emit_sat_helpers(StrBuf *o, u32 mask) {
    if (mask & (1u << 0)) nc_emit_sat_signed(o, "i8", "int8_t",
                                             "INT8_MIN", "INT8_MAX")
    if (mask & (1u << 1)) nc_emit_sat_signed(o, "i16", "int16_t",
                                             "INT16_MIN", "INT16_MAX")
    if (mask & (1u << 2)) nc_emit_sat_signed(o, "i32", "int32_t",
                                             "INT32_MIN", "INT32_MAX")
    if (mask & (1u << 3)) nc_emit_sat_signed(o, "i64", "int64_t",
                                             "INT64_MIN", "INT64_MAX")
    if (mask & (1u << 4)) nc_emit_sat_signed(o, "isize", "ptrdiff_t",
                                             "PTRDIFF_MIN", "PTRDIFF_MAX")
    if (mask & (1u << 5)) nc_emit_sat_unsigned(o, "u8", "uint8_t", "UINT8_MAX")
    if (mask & (1u << 6)) nc_emit_sat_unsigned(o, "u16", "uint16_t",
                                               "UINT16_MAX")
    if (mask & (1u << 7)) nc_emit_sat_unsigned(o, "u32", "uint32_t",
                                               "UINT32_MAX")
    if (mask & (1u << 8)) nc_emit_sat_unsigned(o, "u64", "uint64_t",
                                               "UINT64_MAX")
    if (mask & (1u << 9)) nc_emit_sat_unsigned(o, "usize", "size_t",
                                               "SIZE_MAX")
    nc_sb_append_c(o, '\n')
}

static const char *nc_sat_suf(TypeKind k) {
    switch (k) {
        case .TY_I8: return "i8"; case .TY_I16: return "i16"
        case .TY_I32: return "i32"; case .TY_I64: return "i64"
        case .TY_ISIZE: return "isize"; case .TY_U8: return "u8"
        case .TY_U16: return "u16"; case .TY_U32: return "u32"
        case .TY_U64: return "u64"; case .TY_USIZE: return "usize"
        default: return "i32"
    }
}

static const char *nc_wrap_types(TypeKind k, const char **uty) {
    switch (k) {
        case .TY_I8: *uty = "uint8_t"; return "int8_t"
        case .TY_I16: *uty = "uint16_t"; return "int16_t"
        case .TY_I64: *uty = "uint64_t"; return "int64_t"
        case .TY_ISIZE: *uty = "size_t"; return "ptrdiff_t"
        case .TY_U8: *uty = "uint8_t"; return "uint8_t"
        case .TY_U16: *uty = "uint16_t"; return "uint16_t"
        case .TY_U32: *uty = "uint32_t"; return "uint32_t"
        case .TY_U64: *uty = "uint64_t"; return "uint64_t"
        case .TY_USIZE: *uty = "size_t"; return "size_t"
        default: *uty = "uint32_t"; return "int32_t"
    }
}

bool nc_em_wrap_sat_binop(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (ex->op == .TOK_PLUS_PCT || ex->op == .TOK_MINUS_PCT ||
        ex->op == .TOK_STAR_PCT) {
        const char *op = "*"
        if (ex->op == .TOK_PLUS_PCT) op = "+"
        else if (ex->op == .TOK_MINUS_PCT) op = "-"
        const char *ut = nil
        TypeKind tk = (ex->a->ty != nil) ? ex->a->ty->kind : .TY_I32
        const char *rt = nc_wrap_types(tk, &ut)
        nc_sb_printf(sb, "(%s)((%s)(", rt, ut)
        nc_em_expr(e, sb, ex->a, nil)
        nc_sb_printf(sb, ") %s (%s)(", op, ut)
        nc_em_expr(e, sb, ex->b, nil)
        nc_sb_append(sb, "))")
        return true
    }
    if (ex->op == .TOK_PLUS_PIPE || ex->op == .TOK_MINUS_PIPE ||
        ex->op == .TOK_STAR_PIPE) {
        const char *op = "mul"
        if (ex->op == .TOK_PLUS_PIPE) op = "add"
        else if (ex->op == .TOK_MINUS_PIPE) op = "sub"
        TypeKind tk = (ex->a->ty != nil) ? ex->a->ty->kind : .TY_I32
        nc_sb_printf(sb, "nc_sat_%s_%s(", op, nc_sat_suf(tk))
        nc_em_expr(e, sb, ex->a, nil)
        nc_sb_append(sb, ", ")
        nc_em_expr(e, sb, ex->b, nil)
        nc_sb_append_c(sb, ')')
        return true
    }
    return false
}

static void nc_emit_utf8_helpers(StrBuf *o) {
    nc_sb_append(o, "static inline nc_res_str nc_wstr_to_utf8(")
    nc_sb_append(o, "nc_wstr ws, nc_slice_u8 dst) {\n")
    nc_sb_append(o, "    size_t out = 0;\n")
    nc_sb_append(o, "    for (size_t i = 0; i < ws.len; ++i) {\n")
    nc_sb_append(o, "        uint32_t cp = (uint32_t)ws.ptr[i];\n")
    nc_sb_append(o, "        if (sizeof(wchar_t) == 2 && cp >= 0xD800u &&\n")
    nc_sb_append(o, "            cp <= 0xDBFFu && i + 1 < ws.len) {\n")
    nc_sb_append(o, "            uint32_t lo = (uint32_t)ws.ptr[++i];\n")
    nc_sb_append(o, "            cp = 0x10000u + (((cp - 0xD800u) << 10) |")
    nc_sb_append(o, " (lo - 0xDC00u));\n        }\n")
    nc_sb_append(o, "        if (cp < 0x80u) {\n")
    nc_sb_append(o, "            if (out + 1 > dst.len) return ")
    nc_sb_append(o, "(nc_res_str){ &NC_ERR_EmptyError, {0} };\n")
    nc_sb_append(o, "            dst.ptr[out++] = (uint8_t)cp;\n")
    nc_sb_append(o, "        } else if (cp < 0x800u) {\n")
    nc_sb_append(o, "            if (out + 2 > dst.len) return ")
    nc_sb_append(o, "(nc_res_str){ &NC_ERR_EmptyError, {0} };\n")
    nc_sb_append(o, "            dst.ptr[out++] = (uint8_t)(0xC0u|(cp>>6));\n")
    nc_sb_append(o,
        "            dst.ptr[out++] = (uint8_t)(0x80u|(cp&0x3F));\n")
    nc_sb_append(o, "        } else if (cp < 0x10000u) {\n")
    nc_sb_append(o, "            if (out + 3 > dst.len) return ")
    nc_sb_append(o, "(nc_res_str){ &NC_ERR_EmptyError, {0} };\n")
    nc_sb_append(o, "            dst.ptr[out++] = (uint8_t)(0xE0u|(cp>>12));\n")
    nc_sb_append(o, "            dst.ptr[out++] = ")
    nc_sb_append(o, "(uint8_t)(0x80u|((cp>>6)&0x3Fu));\n")
    nc_sb_append(o,
        "            dst.ptr[out++] = (uint8_t)(0x80u|(cp&0x3F));\n")
    nc_sb_append(o, "        } else {\n")
    nc_sb_append(o, "            if (out + 4 > dst.len) return ")
    nc_sb_append(o, "(nc_res_str){ &NC_ERR_EmptyError, {0} };\n")
    nc_sb_append(o, "            dst.ptr[out++] = (uint8_t)(0xF0u|(cp>>18));\n")
    nc_sb_append(o, "            dst.ptr[out++] = ")
    nc_sb_append(o, "(uint8_t)(0x80u|((cp>>12)&0x3Fu));\n")
    nc_sb_append(o, "            dst.ptr[out++] = ")
    nc_sb_append(o, "(uint8_t)(0x80u|((cp>>6)&0x3Fu));\n")
    nc_sb_append(o,
        "            dst.ptr[out++] = (uint8_t)(0x80u|(cp&0x3F));\n")
    nc_sb_append(o, "        }\n    }\n")
    nc_sb_append(o, "    return (nc_res_str){ NULL, { dst.ptr, out, 0 } };\n")
    nc_sb_append(o, "}\n\n")
}

static void nc_emit_wstr_conv_helper(StrBuf *o) {
    nc_sb_append(o, "static inline nc_res_wstr nc_str_to_wstr(")
    nc_sb_append(o, "nc_str s, nc_slice_wchar dst) {\n")
    nc_sb_append(o, "    size_t out = 0, i = 0;\n")
    nc_sb_append(o, "    while (i < s.len) {\n")
    nc_sb_append(o, "        uint32_t b = s.ptr[i], cp = b;\n")
    nc_sb_append(o, "        if (b < 0x80u) { i += 1; }\n")
    nc_sb_append(o,
        "        else if ((b & 0xE0u) == 0xC0u && i+1 < s.len) {\n")
    nc_sb_append(o, "            cp = ((b & 0x1Fu) << 6) | ")
    nc_sb_append(o, "(s.ptr[i+1] & 0x3Fu); i += 2;\n")
    nc_sb_append(o,
        "        } else if ((b & 0xF0u) == 0xE0u && i+2 < s.len) {\n")
    nc_sb_append(o, "            cp = ((b & 0x0Fu) << 12) | ")
    nc_sb_append(o, "((uint32_t)(s.ptr[i+1] & 0x3Fu) << 6) | ")
    nc_sb_append(o, "(s.ptr[i+2] & 0x3Fu); i += 3;\n")
    nc_sb_append(o, "        } else if (i + 3 < s.len) {\n")
    nc_sb_append(o, "            cp = ((b & 0x07u) << 18) | ")
    nc_sb_append(o, "((uint32_t)(s.ptr[i+1] & 0x3Fu) << 12) | ")
    nc_sb_append(o, "((uint32_t)(s.ptr[i+2] & 0x3Fu) << 6) | ")
    nc_sb_append(o, "(s.ptr[i+3] & 0x3Fu); i += 4;\n")
    nc_sb_append(o, "        } else { i += 1; }\n")
    nc_sb_append(o, "        if (sizeof(wchar_t) == 2 && cp >= 0x10000u) {\n")
    nc_sb_append(o, "            if (out + 2 > dst.len) return ")
    nc_sb_append(o, "(nc_res_wstr){ &NC_ERR_EmptyError, {0} };\n")
    nc_sb_append(o, "            cp -= 0x10000u;\n")
    nc_sb_append(o, "            dst.ptr[out++] = ")
    nc_sb_append(o, "(wchar_t)(0xD800u + (cp >> 10));\n")
    nc_sb_append(o, "            dst.ptr[out++] = ")
    nc_sb_append(o, "(wchar_t)(0xDC00u + (cp & 0x3FFu));\n")
    nc_sb_append(o, "        } else {\n")
    nc_sb_append(o, "            if (out + 1 > dst.len) return ")
    nc_sb_append(o, "(nc_res_wstr){ &NC_ERR_EmptyError, {0} };\n")
    nc_sb_append(o, "            dst.ptr[out++] = (wchar_t)cp;\n")
    nc_sb_append(o, "        }\n    }\n")
    nc_sb_append(o,
        "    return (nc_res_wstr){ NULL, { dst.ptr, out } };\n}\n\n")
}

static void nc_emit_sort_helpers(StrBuf *o) {
    nc_sb_append(o, "static inline int nc_cmp_i32(")
    nc_sb_append(o, "const void *a, const void *b) {\n")
    nc_sb_append(o, "    int32_t x = *(const int32_t *)a, ")
    nc_sb_append(o, "y = *(const int32_t *)b;\n")
    nc_sb_append(o, "    return (x > y) - (x < y);\n}\n")
    nc_sb_append(o, "static inline int nc_cmp_i64(")
    nc_sb_append(o, "const void *a, const void *b) {\n")
    nc_sb_append(o, "    int64_t x = *(const int64_t *)a, ")
    nc_sb_append(o, "y = *(const int64_t *)b;\n")
    nc_sb_append(o, "    return (x > y) - (x < y);\n}\n")
    nc_sb_append(o, "static inline int nc_cmp_f64(")
    nc_sb_append(o, "const void *a, const void *b) {\n")
    nc_sb_append(o, "    double x = *(const double *)a, ")
    nc_sb_append(o, "y = *(const double *)b;\n")
    nc_sb_append(o, "    return (x > y) - (x < y);\n}\n\n")
}

void nc_em_runtime_core(Emitter *e) {
    StdUsage *u = e->usage
    StrBuf *o = &e->out
    if (u->rt_packed) {
        nc_sb_append(o, "#ifdef _MSC_VER\n#define NC_PACKED\n#else\n")
        nc_sb_append(o, "#define NC_PACKED __attribute__((packed))\n#endif\n\n")
    }
    if (u->rt_bounds || u->rt_trap || u->map_count > 0 || u->rt_str_own) {
        nc_sb_append(o, "#ifndef NC_UNLIKELY\n")
        nc_sb_append(o, "#if defined(__GNUC__) || defined(__clang__)\n")
        nc_sb_append(o,
            "#define NC_UNLIKELY(x) __builtin_expect(!!(x), 0)\n")
        nc_sb_append(o, "#else\n#define NC_UNLIKELY(x) (x)\n#endif\n#endif\n")
    }
    if (u->rt_trap || u->rt_bounds) {
        nc_sb_append(o, "#ifndef NC_COLD_NORETURN\n")
        nc_sb_append(o, "#if defined(__GNUC__) || defined(__clang__)\n")
        nc_sb_append(o, "#define NC_COLD_NORETURN ")
        nc_sb_append(o, "__attribute__((cold, noreturn))\n")
        nc_sb_append(o, "#elif defined(_MSC_VER)\n")
        nc_sb_append(o, "#define NC_COLD_NORETURN __declspec(noreturn)\n")
        nc_sb_append(o, "#else\n#define NC_COLD_NORETURN\n#endif\n#endif\n")
        nc_sb_append(o, "static inline NC_COLD_NORETURN void nc_trap(")
        nc_sb_append(o, "const char *msg, const char *file, int line) {\n")
        nc_sb_append(o, "    fprintf(stderr, \"%s:%d: fatal: %s\\n\", ")
        nc_sb_append(o, "file, line, msg);\n    abort();\n}\n\n")
    }
    if (u->rt_error) {
        nc_sb_append(o, "typedef struct { const char *name; } ")
        nc_sb_append(o, "nc_error_info;\n")
        nc_sb_append(o, "typedef const nc_error_info *nc_error;\n")
        if (u->rt_trap) {
            nc_sb_append(o, "static inline NC_COLD_NORETURN void ")
            nc_sb_append(o, "nc_trap_err(nc_error err, const char *file, ")
            nc_sb_append(o, "int line) {\n")
            nc_sb_append(o, "    fprintf(stderr, \"%s:%d: fatal: unhandled ")
            nc_sb_append(o, "error %s\\n\", file, line, ")
            nc_sb_append(o, "err ? err->name : \"unknown\");\n")
            nc_sb_append(o, "    abort();\n}\n")
        }
        nc_sb_append_c(o, '\n')
        nc_em_errors(e)
    }
    if (u->rt_bounds) {
        nc_sb_append(o, "static inline size_t nc_bounds_check(size_t idx, ")
        nc_sb_append(o, "size_t len, const char *file, int line) {\n")
        nc_sb_append(o, "#ifdef NEOC_NO_BOUNDS_CHECK\n")
        nc_sb_append(o, "    (void)len; (void)file; (void)line; return idx;\n")
        nc_sb_append(o, "#else\n    if (NC_UNLIKELY(idx >= len))\n")
        nc_sb_append(o, "        nc_trap(\"index out of bounds\", ")
        nc_sb_append(o, "file, line);\n    return idx;\n#endif\n}\n")
        nc_sb_append(o, "static inline size_t nc_slice_bounds(size_t lo, ")
        nc_sb_append(o, "size_t hi, size_t len, int incl, ")
        nc_sb_append(o, "const char *file, int line) {\n")
        nc_sb_append(o, "#ifdef NEOC_NO_BOUNDS_CHECK\n")
        nc_sb_append(o, "    (void)len; (void)file; (void)line;\n")
        nc_sb_append(o, "    return incl ? (hi - lo + 1u) : (hi - lo);\n")
        nc_sb_append(o, "#else\n    if (NC_UNLIKELY(lo > hi || ")
        nc_sb_append(o, "(incl ? hi >= len : hi > len)))\n")
        nc_sb_append(o, "        nc_trap(\"slice bounds out of range\", ")
        nc_sb_append(o, "file, line);\n")
        nc_sb_append(o, "    return incl ? (hi - lo + 1u) : (hi - lo);\n")
        nc_sb_append(o, "#endif\n}\n\n")
    }
    if (u->rt_str) {
        nc_sb_append(o, "typedef struct { const uint8_t *ptr; size_t len; ")
        nc_sb_append(o, "size_t cap; } nc_str;\n")
        if (u->rt_str_eq) {
            nc_sb_append(o, "static inline bool nc_str_eq(")
            nc_sb_append(o, "nc_str a, nc_str b) {\n")
            nc_sb_append(o, "    return a.len == b.len && (a.len == 0 ||\n")
            nc_sb_append(o,
                "           memcmp(a.ptr, b.ptr, a.len) == 0);\n}\n")
        }
        nc_sb_append_c(o, '\n')
    }
    nc_em_str_runtime(e)
    if (u->rt_typeinfo) {
        nc_sb_append(o, "typedef struct {\n    nc_str name;\n")
        nc_sb_append(o, "    size_t size;\n    size_t align;\n")
        nc_sb_append(o, "    int32_t kind;\n} nc_type_info;\n\n")
    }
    if (u->rt_wstr) {
        nc_sb_append(o, "typedef struct { const wchar_t *ptr; ")
        nc_sb_append(o, "size_t len; } nc_wstr;\n")
        if (u->rt_wstr_eq) {
            nc_sb_append(o, "static inline bool nc_wstr_eq(")
            nc_sb_append(o, "nc_wstr a, nc_wstr b) {\n")
            nc_sb_append(o, "    return a.len == b.len && (a.len == 0 ||\n")
            nc_sb_append(o, "           memcmp(a.ptr, b.ptr, ")
            nc_sb_append(o, "a.len * sizeof(wchar_t)) == 0);\n}\n")
        }
        if (u->rt_wstr_sw) {
            nc_sb_append(o, "static inline bool nc_wstr_starts_with(")
            nc_sb_append(o, "nc_wstr a, nc_wstr p) {\n")
            nc_sb_append(o, "    return p.len <= a.len && (p.len == 0 ||\n")
            nc_sb_append(o, "           memcmp(a.ptr, p.ptr, ")
            nc_sb_append(o, "p.len * sizeof(wchar_t)) == 0);\n}\n")
        }
        nc_sb_append_c(o, '\n')
    }
    for (usize i = 0; i < u->slice_count; ++i) {
        nc_sb_append(o, "typedef struct { ")
        nc_em_type_plain(e, o, u->slices[i].elem)
        nc_sb_printf(o, " *ptr; size_t len; } nc_slice_%s;\n",
                     u->slices[i].key)
    }
    if (u->slice_count > 0) nc_sb_append_c(o, '\n')
}

void nc_em_runtime_post(Emitter *e) {
    StdUsage *u = e->usage
    StrBuf *o = &e->out
    for (usize i = 0; i < u->res_count; ++i) {
        const AstType *vt = u->results[i].val_ty
        nc_sb_append(o, "typedef struct { nc_error err;")
        if (vt != nil && vt->kind != .TY_VOID) {
            nc_sb_append_c(o, ' ')
            nc_em_type(e, o, vt, "val")
            nc_sb_append_c(o, ';')
        }
        nc_sb_printf(o, " } nc_res_%s;\n", u->results[i].key)
    }
    if (u->res_count > 0) nc_sb_append_c(o, '\n')
    if (u->rt_sat_mask != 0) nc_emit_sat_helpers(o, u->rt_sat_mask)
    if (u->rt_sort) nc_emit_sort_helpers(o)
    if (u->rt_utf8) {
        nc_emit_utf8_helpers(o)
        nc_emit_wstr_conv_helper(o)
    }
    if (u->rt_to_cstr) {
        nc_sb_append(o, "static inline nc_res_ptr_c_char nc_to_cstr(")
        nc_sb_append(o, "nc_slice_u8 buf, nc_str s) {\n")
        nc_sb_append(o, "    if (s.len + 1u > buf.len) return ")
        nc_sb_append(o, "(nc_res_ptr_c_char){ &NC_ERR_EmptyError, NULL };\n")
        nc_sb_append(o, "    if (s.len > 0u) memcpy(buf.ptr, s.ptr, s.len);\n")
        nc_sb_append(o, "    buf.ptr[s.len] = 0;\n")
        nc_sb_append(o, "    return (nc_res_ptr_c_char){ NULL, ")
        nc_sb_append(o, "(const char *)buf.ptr };\n}\n\n")
    }
}

void nc_em_prepare_usage(Arena *arena, StdUsage *usage) {
    if (usage->rt_str_own) {
        usage->headers |= NC_STD_STDIO | NC_STD_STDLIB | NC_STD_STDINT |
                          NC_STD_STDDEF | NC_STD_STRING | NC_STD_STDBOOL
        usage->rt_str = true
        usage->rt_trap = true
    }
    if (usage->rt_str_fmt) usage->headers |= NC_STD_STDARG
    if (usage->rt_trap || usage->rt_bounds) {
        usage->headers |= NC_STD_STDIO | NC_STD_STDLIB
    }
    for (usize i = 0; i < usage->map_count; ++i) {
        const AstType *kt = usage->maps[i].k_ty
        if (kt != nil && kt->kind == .TY_STR) usage->rt_str_eq = true
        if (kt != nil && kt->kind == .TY_WSTR) usage->rt_wstr_eq = true
    }
    if (usage->rt_str_eq || usage->rt_wstr_eq || usage->rt_wstr_sw) {
        usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
    }
    if (usage->rt_utf8) {
        usage->headers |= NC_STD_STDINT | NC_STD_WCHAR | NC_STD_STDDEF
        AstType *u8t = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        AstType *wct = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        AstType *stt = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        AstType *wst = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        u8t->kind = .TY_U8; wct->kind = .TY_WCHAR
        stt->kind = .TY_STR; wst->kind = .TY_WSTR
        nc_std_req_slice(usage, arena, u8t)
        nc_std_req_slice(usage, arena, wct)
        nc_std_req_result(usage, arena, stt)
        nc_std_req_result(usage, arena, wst)
        nc_std_req_error(usage, arena, "NC_ERR_EmptyError", "EmptyError")
    }
    if (usage->rt_to_cstr) {
        usage->headers |= NC_STD_STDINT | NC_STD_STDDEF | NC_STD_STRING
        usage->rt_str = true
        AstType *u8t = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        AstType *ct = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        AstType *cpt = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        u8t->kind = .TY_U8; ct->kind = .TY_CHAR; ct->is_const = true
        cpt->kind = .TY_PTR; cpt->base = ct
        nc_std_req_slice(usage, arena, u8t)
        nc_std_req_result(usage, arena, cpt)
        nc_std_req_error(usage, arena, "NC_ERR_EmptyError", "EmptyError")
    }
    if (usage->rt_fmt) {
        usage->headers |= NC_STD_STDIO | NC_STD_STDINT | NC_STD_STDDEF
        AstType *u8t = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        u8t->kind = .TY_U8
        nc_std_req_slice(usage, arena, u8t)
    }
    if (usage->rt_wfmt) {
        usage->headers |= NC_STD_WCHAR | NC_STD_STDDEF
        AstType *wct = (AstType *)nc_arena_alloc_zero(arena, sizeof(AstType))
        wct->kind = .TY_WCHAR
        nc_std_req_slice(usage, arena, wct)
    }
    if (usage->rt_sat_mask != 0) usage->headers |= NC_STD_STDINT
    if (usage->rt_sort) usage->headers |= NC_STD_STDLIB
    if (usage->rt_bsearch) usage->headers |= NC_STD_STDDEF
    if (usage->rt_typeinfo) {
        usage->headers |= NC_STD_STDINT | NC_STD_STDDEF
        usage->rt_str = true
    }
    if (usage->map_count > 0) {
        usage->headers |= NC_STD_STDLIB | NC_STD_STDINT | NC_STD_STDDEF |
                          NC_STD_STRING | NC_STD_STDBOOL
        usage->rt_trap = true
    }
}
