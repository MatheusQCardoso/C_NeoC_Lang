#include "emit/emit.h"

#include <stdio.h>
#include <string.h>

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
