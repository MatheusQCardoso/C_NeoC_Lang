#include "emit/emit.h"

#include <string.h>

static void emit_sat_helpers(StrBuf *o)
{
    sb_append(o,
        "static inline int32_t nc_sat_add_i32(int32_t a, int32_t b) {\n"
        "    int64_t r = (int64_t)a + (int64_t)b;\n"
        "    if (r > INT32_MAX) return INT32_MAX;\n"
        "    if (r < INT32_MIN) return INT32_MIN;\n"
        "    return (int32_t)r;\n"
        "}\n"
        "static inline int32_t nc_sat_sub_i32(int32_t a, int32_t b) {\n"
        "    int64_t r = (int64_t)a - (int64_t)b;\n"
        "    if (r > INT32_MAX) return INT32_MAX;\n"
        "    if (r < INT32_MIN) return INT32_MIN;\n"
        "    return (int32_t)r;\n"
        "}\n"
        "static inline int32_t nc_sat_mul_i32(int32_t a, int32_t b) {\n"
        "    int64_t r = (int64_t)a * (int64_t)b;\n"
        "    if (r > INT32_MAX) return INT32_MAX;\n"
        "    if (r < INT32_MIN) return INT32_MIN;\n"
        "    return (int32_t)r;\n"
        "}\n\n");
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

    if (u->rt_trap || u->rt_bounds) {
        sb_append(o,
            "static inline void nc_trap(const char *msg, "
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
                "static inline void nc_trap_err(nc_error err, "
                "const char *file, int line) {\n"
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
            "    if (idx >= len) "
        "nc_trap(\"index out of bounds\", file, line);\n"
            "    return idx;\n"
            "#endif\n"
            "}\n"
            "static inline size_t nc_slice_bounds(size_t lo, size_t hi, "
            "size_t len, int incl, const char *file, int line) {\n"
            "#ifdef NEOC_NO_BOUNDS_CHECK\n"
            "    (void)len; (void)file; (void)line;\n"
            "    return incl ? (hi - lo + 1u) : (hi - lo);\n"
            "#else\n"
            "    if (lo > hi || (incl ? hi >= len : hi > len))\n"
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

    if (u->rt_sat) emit_sat_helpers(o);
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
