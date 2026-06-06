#include "emit/emit.h"
#include "platform.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void em_c_str_lit(StrBuf *sb, const char *s, size_t len, bool is_wide)
{
    if (is_wide) sb_append_c(sb, 'L');
    sb_append_c(sb, '"');
    for (size_t i = 0; i < len; ++i) {
        if (s[i] == '\n') sb_append(sb, "\\n");
        else if (s[i] == '\r') sb_append(sb, "\\r");
        else sb_append_c(sb, s[i]);
    }
    sb_append_c(sb, '"');
}

void em_raw_str_lit(StrBuf *sb, const char *s, size_t len)
{
    sb_append_c(sb, '"');
    for (size_t i = 0; i < len; ++i) {
        if (s[i] == '\\' || s[i] == '"') sb_append_c(sb, '\\');
        if (s[i] == '\n') sb_append(sb, "\\n");
        else if (s[i] == '\r') sb_append(sb, "\\r");
        else sb_append_c(sb, s[i]);
    }
    sb_append_c(sb, '"');
}

static const char *map_int_suffix(const char *suf, size_t slen,
                                  const char **out_c_suf)
{
    static const struct { const char *ns, *ct, *cs; } T[] = {
        { "u8", "uint8_t", "u" }, { "u16", "uint16_t", "u" },
        { "u32", "uint32_t", "u" }, { "u64", "uint64_t", "ULL" },
        { "i8", "int8_t", "" }, { "i16", "int16_t", "" },
        { "i32", "int32_t", "" }, { "i64", "int64_t", "LL" },
        { "usize", "size_t", "u" }, { "isize", "ptrdiff_t", "" }
    };
    *out_c_suf = "";
    for (size_t i = 0; i < sizeof(T) / sizeof(T[0]); ++i) {
        if (strlen(T[i].ns) == slen && memcmp(suf, T[i].ns, slen) == 0) {
            *out_c_suf = T[i].cs;
            return T[i].ct;
        }
    }
    return NULL;
}

void em_int_lit(StrBuf *sb, const char *s, size_t len)
{
    if (!s || len == 0u) {
        sb_append_c(sb, '0');
        return;
    }
    bool is_bin = (len >= 2u && s[0] == '0' && (s[1] == 'b' || s[1] == 'B'));
    bool is_hex = (len >= 2u && s[0] == '0' && (s[1] == 'x' || s[1] == 'X'));
    size_t dstart = (is_bin || is_hex) ? 2u : 0u;
    size_t dend = dstart;
    if (is_bin) {
        while (dend < len && (s[dend] == '0' || s[dend] == '1')) dend++;
    } else if (is_hex) {
        while (dend < len &&
               ((s[dend] >= '0' && s[dend] <= '9') ||
                (s[dend] >= 'a' && s[dend] <= 'f') ||
                (s[dend] >= 'A' && s[dend] <= 'F'))) {
            dend++;
        }
    } else {
        while (dend < len && s[dend] >= '0' && s[dend] <= '9') dend++;
    }

    const char *suf = s + dend;
    size_t slen = len - dend;
    const char *c_suf = "";
    const char *cast_ty = map_int_suffix(suf, slen, &c_suf);

    if (cast_ty) sb_printf(sb, "((%s)", cast_ty);
    if (is_bin) {
        uint64_t val = 0u;
        for (size_t i = dstart; i < dend; ++i) {
            val = (val << 1) | (uint64_t)(s[i] - '0');
        }
        sb_printf(sb, "0x%llX", (unsigned long long)val);
    } else {
        sb_append_n(sb, s, dend);
    }
    if (cast_ty) {
        sb_append(sb, c_suf);
        sb_append_c(sb, ')');
    } else {
        sb_append_n(sb, suf, slen);
    }
}

void em_slice_or_arr(Emitter *e, StrBuf *sb, const AstExpr *arg,
                     const AstType *elem_ty)
{
    if (arg && arg->ty && arg->ty->kind == TY_ARRAY) {
        const char *sl_name = em_slice_name(e, elem_ty);
        sb_printf(sb, "(%s){ ", sl_name);
        em_expr(e, sb, arg, NULL);
        sb_append(sb, ", ");
        if (arg->ty->array_len) {
            em_expr(e, sb, arg->ty->array_len, NULL);
        } else {
            sb_append(sb, "(sizeof(");
            em_expr(e, sb, arg, NULL);
            sb_append(sb, ") / sizeof((");
            em_expr(e, sb, arg, NULL);
            sb_append(sb, ")[0]))");
        }
        sb_append(sb, " }");
        return;
    }
    em_expr(e, sb, arg, NULL);
}

void em_arg_maybe_slice(Emitter *e, StrBuf *sb, const AstExpr *arg,
                        const AstType *param_ty)
{
    if (param_ty && param_ty->kind == TY_SLICE && arg->ty &&
        arg->ty->kind == TY_ARRAY) {
        em_slice_or_arr(e, sb, arg, param_ty->base);
        return;
    }
    if (param_ty && param_ty->kind == TY_STR && arg && arg->ty &&
        arg->ty->kind == TY_STR && e->usage->rt_str_own) {
        em_str_temp(e, sb, arg);
        return;
    }
    em_expr(e, sb, arg, param_ty);
}

const char *em_interp_fmt_spec(const AstType *ty, bool is_wide)
{
    if (!ty) return "%d";
    (void)is_wide;
    switch (ty->kind) {
        case TY_STR:     return "%.*s";
        case TY_WSTR:    return "%.*ls";
        case TY_F32:
        case TY_F64:     return "%g";
        case TY_LDOUBLE: return "%Lg";
        case TY_BOOL:    return "%s";
        case TY_CHAR:
        case TY_SCHAR:   return "%c";
        case TY_WCHAR:   return "%lc";
        case TY_I64:
        case TY_LLONG:   return "%lld";
        case TY_U64:
        case TY_ULLONG:  return "%llu";
        case TY_USIZE:   return "%zu";
        case TY_ISIZE:   return "%td";
        case TY_U8: case TY_U16: case TY_U32: case TY_UINT: return "%u";
        case TY_LONG:    return "%ld";
        case TY_ULONG:   return "%lu";
        case TY_PTR:     return "%p";
        case TY_ERROR:   return "%s";
        default:         return "%d";
    }
}

void em_interp_arg(Emitter *e, StrBuf *args, const AstExpr *se)
{
    const AstType *st = se->ty;
    sb_append(args, ", ");
    if (st && st->kind == TY_STR) {
        if (se->kind == EX_IDENT) {
            sb_printf(args, "(int)%s.len, (const char *)%s.ptr",
                      se->text, se->text);
        } else if (e->usage->rt_str_own && em_is_str_rvalue(se)) {
            StrBuf sbuf;
            sb_init(&sbuf);
            em_str_temp(e, &sbuf, se);
            const char *t = sb_cstr(&sbuf);
            sb_printf(args, "(int)%s.len, (const char *)%s.ptr", t, t);
            sb_free(&sbuf);
        } else {
            const char *t = em_tmp(e, "sp");
            StrBuf sbuf;
            sb_init(&sbuf);
            em_expr(e, &sbuf, se, NULL);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "nc_str %s = %s;\n", t, sb_cstr(&sbuf));
            sb_free(&sbuf);
            sb_printf(args, "(int)%s.len, (const char *)%s.ptr", t, t);
        }
    } else if (st && st->kind == TY_WSTR) {
        const char *t = em_tmp(e, "wp");
        StrBuf wbuf;
        sb_init(&wbuf);
        em_expr(e, &wbuf, se, NULL);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "nc_wstr %s = %s;\n", t, sb_cstr(&wbuf));
        sb_free(&wbuf);
        sb_printf(args, "(int)%s.len, %s.ptr", t, t);
    } else if (st && st->kind == TY_BOOL) {
        sb_append(args, "(");
        em_expr(e, args, se, NULL);
        sb_append(args, ") ? \"true\" : \"false\"");
    } else if (st && st->kind == TY_ERROR) {
        sb_append(args, "(");
        em_expr(e, args, se, NULL);
        sb_append(args, ")->name");
    } else if (st && (st->kind == TY_I64 || st->kind == TY_LLONG)) {
        sb_append(args, "(long long)(");
        em_expr(e, args, se, NULL);
        sb_append_c(args, ')');
    } else if (st && (st->kind == TY_U64 || st->kind == TY_ULLONG)) {
        sb_append(args, "(unsigned long long)(");
        em_expr(e, args, se, NULL);
        sb_append_c(args, ')');
    } else {
        em_expr(e, args, se, NULL);
    }
}

void em_interp_call(Emitter *e, StrBuf *sb, const AstExpr *call)
{
    const char *fn = call->a->text;
    bool is_fmt = (strcmp(fn, "fmt_buf") == 0);
    bool is_wfmt = (strcmp(fn, "wfmt_buf") == 0);
    bool is_w = (strcmp(fn, "wprintln") == 0 || is_wfmt);
    bool is_err = (strcmp(fn, "eprintln") == 0);

    size_t fmt_idx = (is_fmt || is_wfmt) ? 1u : 0u;
    if (call->arg_count <= fmt_idx) {
        sb_append(sb, is_w ? "wprintf(L\"\\n\")" : "printf(\"\\n\")");
        return;
    }

    const AstExpr *farg = call->args[fmt_idx];
    StrBuf fmt;
    StrBuf args;
    sb_init(&fmt);
    sb_init(&args);

    if (farg->kind == EX_INTERP) {
        for (size_t i = 0; i < farg->part_count; ++i) {
            sb_append_n(&fmt, farg->parts[i].text, farg->parts[i].text_len);
            const AstExpr *se = farg->parts[i].expr;
            if (!se) continue;
            sb_append(&fmt, em_interp_fmt_spec(se->ty, is_w));
            em_interp_arg(e, &args, se);
        }
    } else if (farg->kind == EX_STRING || farg->kind == EX_RAW_STRING ||
               farg->kind == EX_WSTRING) {
        sb_append_n(&fmt, farg->text, farg->text_len);
    }

    if (is_fmt || is_wfmt) {
        const char *t_buf = em_tmp(e, "fb");
        const char *t_n = em_tmp(e, "fn");
        AstType elem;
        memset(&elem, 0, sizeof(elem));
        elem.kind = is_wfmt ? TY_WCHAR : TY_U8;

        StrBuf bbuf;
        sb_init(&bbuf);
        em_slice_or_arr(e, &bbuf, call->args[0], &elem);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "%s %s = %s;\n",
                  is_wfmt ? "nc_slice_wchar" : "nc_slice_u8", t_buf,
                  sb_cstr(&bbuf));
        sb_free(&bbuf);
        em_indent(e, &e->pre);
        if (is_wfmt) {
            sb_printf(&e->pre, "int %s = swprintf(%s.ptr, %s.len, L\"",
                      t_n, t_buf, t_buf);
        } else {
            sb_printf(&e->pre,
                      "int %s = snprintf((char *)%s.ptr, %s.len, \"",
                      t_n, t_buf, t_buf);
        }
        sb_append_n(&e->pre, sb_cstr(&fmt), fmt.len);
        sb_append(&e->pre, "\"");
        sb_append_n(&e->pre, sb_cstr(&args), args.len);
        sb_append(&e->pre, ");\n");
        em_indent(e, &e->pre);
        sb_printf(&e->pre,
                  "size_t %s_len = (%s < 0) ? 0 : "
                  "((size_t)%s >= %s.len ? (%s.len ? %s.len - 1 : 0) : "
                  "(size_t)%s);\n",
                  t_n, t_n, t_n, t_buf, t_buf, t_buf, t_n);
        sb_printf(sb, is_wfmt ? "(nc_wstr){ %s.ptr, %s_len }"
                              : "(nc_str){ %s.ptr, %s_len, 0 }",
                  t_buf, t_n);
    } else if (is_w) {
        sb_append(sb, "wprintf(L\"");
        sb_append_n(sb, sb_cstr(&fmt), fmt.len);
        sb_append(sb, "\\n\"");
        sb_append_n(sb, sb_cstr(&args), args.len);
        sb_append_c(sb, ')');
    } else if (is_err) {
        sb_append(sb, "fprintf(stderr, \"");
        sb_append_n(sb, sb_cstr(&fmt), fmt.len);
        sb_append(sb, "\\n\"");
        sb_append_n(sb, sb_cstr(&args), args.len);
        sb_append_c(sb, ')');
    } else {
        sb_append(sb, "printf(\"");
        sb_append_n(sb, sb_cstr(&fmt), fmt.len);
        sb_append(sb, "\\n\"");
        sb_append_n(sb, sb_cstr(&args), args.len);
        sb_append_c(sb, ')');
    }

    sb_free(&fmt);
    sb_free(&args);
}

void em_embed_data(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    StrBuf full;
    sb_init(&full);
    const char *slash = strrchr(e->cur_file_path ? e->cur_file_path : "", '/');
    if (slash && ex->text[0] != '/') {
        sb_append_n(&full, e->cur_file_path,
                    (size_t)(slash - e->cur_file_path));
        sb_printf(&full, "/%s", ex->text);
    } else {
        sb_append(&full, ex->text);
    }

    size_t flen = 0u;
    char *data = plat_read_file(sb_cstr(&full), &flen);
    if (!data) {
        data = plat_read_file(ex->text, &flen);
    }
    sb_free(&full);

    if (!data) {
        diag_error(e->diag, ex->loc, "cannot embed file '%s'", ex->text);
        sb_append(sb, "(nc_slice_c_u8){ NULL, 0 }");
        return;
    }

    const char *arr_t = em_tmp(e, "emb");
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "static const uint8_t %s[%zu] = {",
              arr_t, flen ? flen : 1u);
    for (size_t i = 0; i < flen; ++i) {
        if (i % 16u == 0u) sb_append(&e->pre, "\n");
        sb_printf(&e->pre, "0x%02X,", (unsigned char)data[i]);
    }
    if (flen == 0u) sb_append(&e->pre, "0");
    sb_append(&e->pre, "};\n");
    free(data);

    sb_printf(sb, "(nc_slice_c_u8){ %s, %zu }", arr_t, flen);
}

static void emit_heap_sift(Emitter *e, const AstType *elem, const char *pt,
                           const char *cf, const char *kt, const char *root_v,
                           const char *lim_v)
{
    const char *cr = em_tmp(e, "hr");
    const char *cl = em_tmp(e, "hl");
    const char *cc = em_tmp(e, "hc");
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = %s;\n", cr, root_v);
    em_indent(e, &e->pre);
    sb_append(&e->pre, "for (;;) {\n");
    e->indent++;
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = %s * 2 + 1; if (%s >= %s) break;\n",
              cl, cr, cl, lim_v);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = %s;\n", cc, cl);
    em_indent(e, &e->pre);
    sb_printf(&e->pre,
              "if (%s + 1 < %s && %s(%s[%s], %s[%s + 1])) %s = %s + 1;\n",
              cl, lim_v, cf, pt, cl, pt, cl, cc, cl);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "if (!%s(%s[%s], %s[%s])) break;\n",
              cf, pt, cr, pt, cc);
    em_indent(e, &e->pre);
    em_type(e, &e->pre, elem, kt);
    sb_printf(&e->pre, " = %s[%s]; %s[%s] = %s[%s]; %s[%s] = %s; %s = %s;\n",
              pt, cr, pt, cr, pt, cc, pt, cc, kt, cr, cc);
    e->indent--;
    em_indent(e, &e->pre);
    sb_append(&e->pre, "}\n");
}

static const char *sort_cmp_name(const AstType *elem)
{
    if (!elem) return "nc_cmp_i32";
    switch (elem->kind) {
        case TY_I64:
        case TY_LLONG: return "nc_cmp_i64";
        case TY_F64:   return "nc_cmp_f64";
        default:       return "nc_cmp_i32";
    }
}

bool em_sort_call(Emitter *e, StrBuf *sb, const AstExpr *call)
{
    if (!call->a || call->a->kind != EX_MEMBER || call->a->is_static_ref) {
        return false;
    }
    const char *mn = call->a->text;
    bool is_sort = (strcmp(mn, "sort") == 0);
    bool is_sort_by = (strcmp(mn, "sort_by") == 0);
    if (!is_sort && !is_sort_by) return false;

    const AstExpr *recv = call->a->a;
    const AstType *rty = recv ? recv->ty : NULL;
    if (!rty || (rty->kind != TY_ARRAY && rty->kind != TY_SLICE)) {
        return false;
    }

    const AstType *elem = rty->base;
    if (is_sort) {
        sb_append(sb, "qsort(");
        if (rty->kind == TY_ARRAY) {
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ", sizeof(");
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ") / sizeof((");
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ")[0]), sizeof(");
        } else {
            const char *sl = em_tmp(e, "sl");
            em_indent(e, &e->pre);
            em_type(e, &e->pre, rty, sl);
            sb_append(&e->pre, " = ");
            em_expr(e, &e->pre, recv, NULL);
            sb_append(&e->pre, ";\n");
            sb_printf(sb, "%s.ptr, %s.len, sizeof(", sl, sl);
        }
        em_type_plain(e, sb, elem);
        sb_printf(sb, "), %s)", sort_cmp_name(elem));
        return true;
    }

    if (call->arg_count < 1u) return false;
    const char *pt = em_tmp(e, "sp");
    const char *ln = em_tmp(e, "sn");
    const char *kt = em_tmp(e, "sk");
    const char *ci = em_tmp(e, "si");
    const char *cj = em_tmp(e, "sj");
    const char *cf = em_tmp(e, "cf");

    em_indent(e, &e->pre);
    em_type_plain(e, &e->pre, elem);
    sb_printf(&e->pre, " *%s = ", pt);
    if (rty->kind == TY_ARRAY) {
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ";\n");
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s = sizeof(", ln);
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ") / sizeof((");
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ")[0]);\n");
    } else {
        const char *sl = em_tmp(e, "sl");
        sb_append(&e->pre, "NULL;\n");
        em_indent(e, &e->pre);
        em_type(e, &e->pre, rty, sl);
        sb_append(&e->pre, " = ");
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ";\n");
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "%s = %s.ptr;\n", pt, sl);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s = %s.len;\n", ln, sl);
    }
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "bool (*%s)(", cf);
    em_type_plain(e, &e->pre, elem);
    sb_append(&e->pre, ", ");
    em_type_plain(e, &e->pre, elem);
    sb_append(&e->pre, ") = ");
    em_expr(e, &e->pre, call->args[0], NULL);
    sb_append(&e->pre, ";\n");
    const char *ce = em_tmp(e, "he");
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "for (size_t %s = %s / 2; %s > 0; --%s) {\n",
              ci, ln, ci, ci);
    e->indent++;
    {
        char rv[32];
        snprintf(rv, sizeof(rv), "%s - 1", ci);
        emit_heap_sift(e, elem, pt, cf, kt, rv, ln);
    }
    e->indent--;
    em_indent(e, &e->pre);
    sb_append(&e->pre, "}\n");
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "for (size_t %s = %s; %s > 1; --%s) {\n",
              ce, ln, ce, ce);
    e->indent++;
    em_indent(e, &e->pre);
    em_type(e, &e->pre, elem, kt);
    sb_printf(&e->pre, " = %s[0]; %s[0] = %s[%s - 1]; %s[%s - 1] = %s;\n",
              pt, pt, pt, ce, pt, ce, kt);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = %s - 1;\n", cj, ce);
    emit_heap_sift(e, elem, pt, cf, kt, "0", cj);
    e->indent--;
    em_indent(e, &e->pre);
    sb_append(&e->pre, "}\n");
    sb_append(sb, "(void)0");
    return true;
}

bool em_bsearch_call(Emitter *e, StrBuf *sb, const AstExpr *call)
{
    if (!call->a || call->a->kind != EX_MEMBER || call->a->is_static_ref) {
        return false;
    }
    if (strcmp(call->a->text, "binary_search") != 0 || call->arg_count < 1u) {
        return false;
    }
    const AstExpr *recv = call->a->a;
    const AstType *rty = recv ? recv->ty : NULL;
    if (!rty || (rty->kind != TY_ARRAY && rty->kind != TY_SLICE)) {
        return false;
    }
    const AstType *elem = rty->base;
    const char *pt = em_tmp(e, "bsp");
    const char *ln = em_tmp(e, "bsn");
    const char *lo = em_tmp(e, "bsl");
    const char *hi = em_tmp(e, "bsh");
    const char *md = em_tmp(e, "bsm");
    const char *ky = em_tmp(e, "bsk");
    const char *rs = em_tmp(e, "bsr");

    em_indent(e, &e->pre);
    em_type_plain(e, &e->pre, elem);
    sb_printf(&e->pre, " *%s = ", pt);
    if (rty->kind == TY_ARRAY) {
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ";\n");
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s = sizeof(", ln);
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ") / sizeof((");
        em_expr(e, &e->pre, recv, NULL);
        sb_append(&e->pre, ")[0]);\n");
    } else {
        const char *sl = em_tmp(e, "sl");
        StrBuf sbuf;
        sb_init(&sbuf);
        em_expr(e, &sbuf, recv, NULL);
        sb_append(&e->pre, "NULL;\n");
        em_indent(e, &e->pre);
        em_type(e, &e->pre, rty, sl);
        sb_printf(&e->pre, " = %s;\n", sb_cstr(&sbuf));
        sb_free(&sbuf);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "%s = %s.ptr;\n", pt, sl);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s = %s.len;\n", ln, sl);
    }
    StrBuf kbuf;
    sb_init(&kbuf);
    em_expr(e, &kbuf, call->args[0], elem);
    em_indent(e, &e->pre);
    em_type(e, &e->pre, elem, ky);
    sb_printf(&e->pre, " = %s;\n", sb_cstr(&kbuf));
    sb_free(&kbuf);
    em_indent(e, &e->pre);
    sb_append(&e->pre, "const ");
    em_type_plain(e, &e->pre, elem);
    sb_printf(&e->pre, " *%s = NULL;\n", rs);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = 0, %s = %s;\n", lo, hi, ln);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "while (%s < %s) {\n", lo, hi);
    e->indent++;
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = %s + (%s - %s) / 2;\n", md, lo, hi, lo);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "if (%s[%s] == %s) { %s = &%s[%s]; break; }\n",
              pt, md, ky, rs, pt, md);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "if (%s[%s] < %s) %s = %s + 1; else %s = %s;\n",
              pt, md, ky, lo, md, hi, md);
    e->indent--;
    em_indent(e, &e->pre);
    sb_append(&e->pre, "}\n");
    sb_append(sb, rs);
    return true;
}
