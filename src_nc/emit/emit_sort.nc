/* NeoC self-hosted sort and binary_search emitter */

include "emit_types"

static void nc_emit_heap_sift(Emitter *e, const AstType *elem, const char *pt,
                              const char *cf, const char *kt,
                              const char *root_v, const char *lim_v) {
    const char *cr = nc_em_tmp(e, "hr")
    const char *cl = nc_em_tmp(e, "hl")
    const char *cc = nc_em_tmp(e, "hc")
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = %s;\n", cr, root_v)
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "for (;;) {\n")
    e->indent += 1
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = %s * 2 + 1; if (%s >= %s) break;\n",
                 cl, cr, cl, lim_v)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = %s;\n", cc, cl)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre,
                 "if (%s + 1 < %s && %s(%s[%s], %s[%s + 1])) %s = %s + 1;\n",
                 cl, lim_v, cf, pt, cl, pt, cl, cc, cl)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "if (!%s(%s[%s], %s[%s])) break;\n",
                 cf, pt, cr, pt, cc)
    nc_em_indent(e, &e->pre)
    nc_em_type(e, &e->pre, elem, kt)
    nc_sb_printf(&e->pre,
                 " = %s[%s]; %s[%s] = %s[%s]; %s[%s] = %s; %s = %s;\n",
                 pt, cr, pt, cr, pt, cc, pt, cc, kt, cr, cc)
    e->indent -= 1
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "}\n")
}

static const char *nc_sort_cmp_name(const AstType *elem) {
    if (elem == nil) return "nc_cmp_i32"
    switch (elem->kind) {
        case .TY_I64: case .TY_LLONG: return "nc_cmp_i64"
        case .TY_F64: return "nc_cmp_f64"
        default: return "nc_cmp_i32"
    }
}

bool nc_em_sort_call(Emitter *e, StrBuf *sb, const AstExpr *call) {
    if (call->a == nil || call->a->kind != .EX_MEMBER ||
        call->a->is_static_ref) return false
    const char *mn = call->a->text
    bool is_sort = (strcmp(mn, "sort") == 0)
    bool is_sort_by = (strcmp(mn, "sort_by") == 0)
    if (!is_sort && !is_sort_by) return false
    const AstExpr *recv = call->a->a
    const AstType *rty = (recv != nil) ? recv->ty : nil
    if (rty == nil || (rty->kind != .TY_ARRAY && rty->kind != .TY_SLICE)) {
        return false
    }
    const AstType *elem = rty->base
    if (is_sort) {
        nc_sb_append(sb, "qsort(")
        if (rty->kind == .TY_ARRAY) {
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ", sizeof(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ") / sizeof((")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ")[0]), sizeof(")
        } else {
            const char *sl = nc_em_tmp(e, "sl")
            nc_em_indent(e, &e->pre)
            nc_em_type(e, &e->pre, rty, sl)
            nc_sb_append(&e->pre, " = ")
            nc_em_expr(e, &e->pre, recv, nil)
            nc_sb_append(&e->pre, ";\n")
            nc_sb_printf(sb, "%s.ptr, %s.len, sizeof(", sl, sl)
        }
        nc_em_type_plain(e, sb, elem)
        nc_sb_printf(sb, "), %s)", nc_sort_cmp_name(elem))
        return true
    }
    if (call->arg_count < 1) return false
    const char *pt = nc_em_tmp(e, "sp")
    const char *ln = nc_em_tmp(e, "sn")
    const char *kt = nc_em_tmp(e, "sk")
    const char *ci = nc_em_tmp(e, "si")
    const char *cj = nc_em_tmp(e, "sj")
    const char *cf = nc_em_tmp(e, "cf")
    nc_em_indent(e, &e->pre)
    nc_em_type_plain(e, &e->pre, elem)
    nc_sb_printf(&e->pre, " *%s = ", pt)
    if (rty->kind == .TY_ARRAY) {
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ";\n")
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s = sizeof(", ln)
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ") / sizeof((")
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ")[0]);\n")
    } else {
        const char *sl = nc_em_tmp(e, "sl")
        nc_sb_append(&e->pre, "NULL;\n")
        nc_em_indent(e, &e->pre)
        nc_em_type(e, &e->pre, rty, sl)
        nc_sb_append(&e->pre, " = ")
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ";\n")
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "%s = %s.ptr;\n", pt, sl)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s = %s.len;\n", ln, sl)
    }
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "bool (*%s)(", cf)
    nc_em_type_plain(e, &e->pre, elem)
    nc_sb_append(&e->pre, ", ")
    nc_em_type_plain(e, &e->pre, elem)
    nc_sb_append(&e->pre, ") = ")
    nc_em_expr(e, &e->pre, call->args[0], nil)
    nc_sb_append(&e->pre, ";\n")
    const char *ce = nc_em_tmp(e, "he")
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "for (size_t %s = %s / 2; %s > 0; --%s) {\n",
                 ci, ln, ci, ci)
    e->indent += 1
    char[32] rv
    snprintf(rv, 32, "%s - 1", ci)
    nc_emit_heap_sift(e, elem, pt, cf, kt, rv, ln)
    e->indent -= 1
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "}\n")
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "for (size_t %s = %s; %s > 1; --%s) {\n",
                 ce, ln, ce, ce)
    e->indent += 1
    nc_em_indent(e, &e->pre)
    nc_em_type(e, &e->pre, elem, kt)
    nc_sb_printf(&e->pre,
                 " = %s[0]; %s[0] = %s[%s - 1]; %s[%s - 1] = %s;\n",
                 pt, pt, pt, ce, pt, ce, kt)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = %s - 1;\n", cj, ce)
    nc_emit_heap_sift(e, elem, pt, cf, kt, "0", cj)
    e->indent -= 1
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "}\n")
    nc_sb_append(sb, "(void)0")
    return true
}

bool nc_em_bsearch_call(Emitter *e, StrBuf *sb, const AstExpr *call) {
    if (call->a == nil || call->a->kind != .EX_MEMBER ||
        call->a->is_static_ref) return false
    if (strcmp(call->a->text, "binary_search") != 0 || call->arg_count < 1) {
        return false
    }
    const AstExpr *recv = call->a->a
    const AstType *rty = (recv != nil) ? recv->ty : nil
    if (rty == nil || (rty->kind != .TY_ARRAY && rty->kind != .TY_SLICE)) {
        return false
    }
    const AstType *elem = rty->base
    const char *pt = nc_em_tmp(e, "bsp")
    const char *ln = nc_em_tmp(e, "bsn")
    const char *lo = nc_em_tmp(e, "bsl")
    const char *hi = nc_em_tmp(e, "bsh")
    const char *md = nc_em_tmp(e, "bsm")
    const char *ky = nc_em_tmp(e, "bsk")
    const char *rs = nc_em_tmp(e, "bsr")
    nc_em_indent(e, &e->pre)
    nc_em_type_plain(e, &e->pre, elem)
    nc_sb_printf(&e->pre, " *%s = ", pt)
    if (rty->kind == .TY_ARRAY) {
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ";\n")
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s = sizeof(", ln)
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ") / sizeof((")
        nc_em_expr(e, &e->pre, recv, nil)
        nc_sb_append(&e->pre, ")[0]);\n")
    } else {
        const char *sl = nc_em_tmp(e, "sl")
        StrBuf sbuf
        nc_sb_init(&sbuf)
        nc_em_expr(e, &sbuf, recv, nil)
        nc_sb_append(&e->pre, "NULL;\n")
        nc_em_indent(e, &e->pre)
        nc_em_type(e, &e->pre, rty, sl)
        nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&sbuf))
        nc_sb_free(&sbuf)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "%s = %s.ptr;\n", pt, sl)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s = %s.len;\n", ln, sl)
    }
    StrBuf kbuf
    nc_sb_init(&kbuf)
    nc_em_expr(e, &kbuf, call->args[0], elem)
    nc_em_indent(e, &e->pre)
    nc_em_type(e, &e->pre, elem, ky)
    nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&kbuf))
    nc_sb_free(&kbuf)
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "const ")
    nc_em_type_plain(e, &e->pre, elem)
    nc_sb_printf(&e->pre, " *%s = NULL;\n", rs)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = 0, %s = %s;\n", lo, hi, ln)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "while (%s < %s) {\n", lo, hi)
    e->indent += 1
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = %s + (%s - %s) / 2;\n", md, lo, hi, lo)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "if (%s[%s] == %s) { %s = &%s[%s]; break; }\n",
                 pt, md, ky, rs, pt, md)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "if (%s[%s] < %s) %s = %s + 1; else %s = %s;\n",
                 pt, md, ky, lo, md, hi, md)
    e->indent -= 1
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "}\n")
    nc_sb_append(sb, rs)
    return true
}
