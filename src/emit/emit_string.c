#include "emit/emit.h"

#include <string.h>

void em_str_runtime(Emitter *e)
{
    StdUsage *u = e->usage;
    StrBuf *o = &e->out;
    if (!u->rt_str_own) return;

    sb_append(o,
        "static inline const char *nc_str_cstr(nc_str s) {\n"
        "    return s.ptr ? (const char *)s.ptr : \"\";\n"
        "}\n"
        "static inline void nc_str_free(nc_str *s) {\n"
        "    if (s->cap) free((void *)s->ptr);\n"
        "    s->ptr = NULL; s->len = 0; s->cap = 0;\n"
        "}\n"
        "static inline void nc_str_drop(const nc_str *s) {\n"
        "    if (s->cap) free((void *)s->ptr);\n"
        "}\n"
        "static inline nc_str nc_str_clone(nc_str s) {\n"
        "    if (!s.cap) return s;\n"
        "    uint8_t *b = (uint8_t *)malloc(s.len + 1u);\n"
        "    if (!b) nc_trap(\"out of memory\", \"str\", 0);\n"
        "    if (s.len > 0) memcpy(b, s.ptr, s.len);\n"
        "    b[s.len] = 0;\n"
        "    return (nc_str){ b, s.len, s.len + 1u };\n"
        "}\n"
        "static inline nc_str nc_str_assign(nc_str *dst, nc_str src) {\n"
        "    if (dst->cap) free((void *)dst->ptr);\n"
        "    *dst = src;\n"
        "    return *dst;\n"
        "}\n");

    sb_append(o,
        "static inline void nc_str_reserve(nc_str *s, size_t need) {\n"
        "    if (s->cap && need + 1u <= s->cap) return;\n"
        "    size_t nc = s->cap ? s->cap * 2u : 32u;\n"
        "    while (nc < need + 1u) nc *= 2u;\n"
        "    uint8_t *nb = (uint8_t *)malloc(nc);\n"
        "    if (!nb) nc_trap(\"out of memory\", \"str\", 0);\n"
        "    if (s->len > 0 && s->ptr) memcpy(nb, s->ptr, s->len);\n"
        "    nb[s->len] = 0;\n"
        "    if (s->cap) free((void *)s->ptr);\n"
        "    s->ptr = nb; s->cap = nc;\n"
        "}\n"
        "static inline void nc_str_push_str(nc_str *s, nc_str src) {\n"
        "    if (src.len == 0u) return;\n"
        "    size_t ol = s->len;\n"
        "    bool alias = (s->ptr && src.ptr >= s->ptr &&\n"
        "                  src.ptr < s->ptr + ol);\n"
        "    size_t off = alias ? (size_t)(src.ptr - s->ptr) : 0u;\n"
        "    nc_str_reserve(s, ol + src.len);\n"
        "    uint8_t *dst = (uint8_t *)s->ptr;\n"
        "    const uint8_t *sp = alias ? (dst + off) : src.ptr;\n"
        "    memmove(dst + ol, sp, src.len);\n"
        "    s->len = ol + src.len; dst[s->len] = 0;\n"
        "}\n"
        "static inline void nc_str_push_char(nc_str *s, uint8_t c) {\n"
        "    nc_str_reserve(s, s->len + 1u);\n"
        "    uint8_t *dst = (uint8_t *)s->ptr;\n"
        "    dst[s->len++] = c; dst[s->len] = 0;\n"
        "}\n"
        "static inline void nc_str_clear(nc_str *s) {\n"
        "    s->len = 0;\n"
        "    if (s->cap) ((uint8_t *)s->ptr)[0] = 0;\n"
        "    else s->ptr = (const uint8_t *)\"\";\n"
        "}\n");

    if (u->rt_str_cat) {
        sb_append(o,
            "static inline nc_str nc_str_concat(size_t n, "
            "const nc_str *parts) {\n"
            "    size_t tot = 0;\n"
            "    for (size_t i = 0; i < n; ++i) tot += parts[i].len;\n"
            "    if (tot == 0u) "
            "return (nc_str){ (const uint8_t *)\"\", 0, 0 };\n"
            "    uint8_t *b = (uint8_t *)malloc(tot + 1u);\n"
            "    if (NC_UNLIKELY(!b)) nc_trap(\"out of memory\", \"str\", 0);\n"
            "    size_t off = 0;\n"
            "    for (size_t i = 0; i < n; ++i) {\n"
            "        if (parts[i].len > 0u) {\n"
            "            memcpy(b + off, parts[i].ptr, parts[i].len);\n"
            "            off += parts[i].len;\n"
            "        }\n"
            "    }\n"
            "    b[tot] = 0;\n"
            "    return (nc_str){ b, tot, tot + 1u };\n"
            "}\n");
    }

    if (u->rt_str_fmt) {
        sb_append(o,
            "static inline nc_str nc_str_fmt(const char *fmt, ...) {\n"
            "    char tmp[256];\n"
            "    va_list ap, ap2;\n"
            "    va_start(ap, fmt);\n"
            "    va_copy(ap2, ap);\n"
            "    int n = vsnprintf(tmp, sizeof(tmp), fmt, ap);\n"
            "    va_end(ap);\n"
            "    if (n <= 0) {\n"
            "        va_end(ap2);\n"
            "        return (nc_str){ (const uint8_t *)\"\", 0, 0 };\n"
            "    }\n"
            "    size_t cap = (size_t)n + 1u;\n"
            "    uint8_t *b = (uint8_t *)malloc(cap);\n"
            "    if (NC_UNLIKELY(!b)) {\n"
            "        va_end(ap2);\n"
            "        nc_trap(\"out of memory\", \"str\", 0);\n"
            "    }\n"
            "    if (cap <= sizeof(tmp)) {\n"
            "        memcpy(b, tmp, cap);\n"
            "    } else {\n"
            "        vsnprintf((char *)b, cap, fmt, ap2);\n"
            "    }\n"
            "    va_end(ap2);\n"
            "    return (nc_str){ b, (size_t)n, cap };\n"
            "}\n");
    }
    sb_append_c(o, '\n');
}

bool em_is_str_lvalue(const AstExpr *ex)
{
    if (!ex) return false;
    return ex->kind == EX_IDENT || ex->kind == EX_MEMBER ||
           ex->kind == EX_INDEX ||
           (ex->kind == EX_UNARY && ex->op == TOK_STAR);
}

bool em_is_str_rvalue(const AstExpr *ex)
{
    if (!ex || !ex->ty || ex->ty->kind != TY_STR) return false;
    if (ex->kind == EX_STRING || ex->kind == EX_RAW_STRING ||
        ex->kind == EX_NAMEOF || em_is_str_lvalue(ex)) {
        return false;
    }
    return true;
}

void em_str_temp(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!e->usage->rt_str_own || !em_is_str_rvalue(ex)) {
        em_expr(e, sb, ex, NULL);
        return;
    }
    const char *t = em_tmp(e, "st");
    StrBuf eb;
    sb_init(&eb);
    em_expr(e, &eb, ex, NULL);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "nc_str %s = %s;\n", t, sb_cstr(&eb));
    sb_free(&eb);
    em_indent(e, &e->post);
    sb_printf(&e->post, "nc_str_free(&%s);\n", t);
    sb_append(sb, t);
}

void em_standalone_interp(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (ex_is_pure_str_interp(ex)) {
        StrBuf items;
        sb_init(&items);
        size_t cnt = 0u;
        for (size_t i = 0; i < ex->part_count; ++i) {
            if (ex->parts[i].text_len > 0u) {
                if (cnt > 0u) sb_append(&items, ", ");
                sb_append(&items, "(nc_str){ (const uint8_t *)");
                em_c_str_lit(&items, ex->parts[i].text,
                             ex->parts[i].text_len, false);
                sb_append(&items, ", sizeof(");
                em_c_str_lit(&items, ex->parts[i].text,
                             ex->parts[i].text_len, false);
                sb_append(&items, ") - 1, 0 }");
                cnt++;
            }
            const AstExpr *se = ex->parts[i].expr;
            if (!se) continue;
            if (cnt > 0u) sb_append(&items, ", ");
            em_str_temp(e, &items, se);
            cnt++;
        }
        if (cnt == 0u) {
            sb_append(sb, "(nc_str){ (const uint8_t *)\"\", 0, 0 }");
        } else {
            sb_printf(sb, "nc_str_concat(%zu, (const nc_str[]){ %s })",
                      cnt, sb_cstr(&items));
        }
        sb_free(&items);
        return;
    }
    StrBuf fmt;
    StrBuf args;
    sb_init(&fmt);
    sb_init(&args);
    for (size_t i = 0; i < ex->part_count; ++i) {
        sb_append_n(&fmt, ex->parts[i].text, ex->parts[i].text_len);
        const AstExpr *se = ex->parts[i].expr;
        if (!se) continue;
        sb_append(&fmt, em_interp_fmt_spec(se->ty, false));
        em_interp_arg(e, &args, se);
    }
    sb_append(sb, "nc_str_fmt(\"");
    sb_append_n(sb, sb_cstr(&fmt), fmt.len);
    sb_append_c(sb, '"');
    sb_append_n(sb, sb_cstr(&args), args.len);
    sb_append_c(sb, ')');
    sb_free(&fmt);
    sb_free(&args);
}

bool em_str_call(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!ex->a || ex->a->kind != EX_MEMBER || ex->a->is_static_ref) {
        return false;
    }
    const AstExpr *recv = ex->a->a;
    if (!recv || !recv->ty) return false;
    const AstType *rt = recv->ty;
    if (rt->kind == TY_PTR && rt->base) rt = rt->base;
    if (rt->kind != TY_STR) return false;

    const char *mn = ex->a->text;
    if (strcmp(mn, "cstr") == 0) {
        sb_append(sb, "nc_str_cstr(");
        if (ex->a->is_arrow) {
            sb_append(sb, "*(");
            em_expr(e, sb, recv, NULL);
            sb_append_c(sb, ')');
        } else {
            em_str_temp(e, sb, recv);
        }
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "push_str") == 0 && ex->arg_count >= 1u) {
        AstType st;
        memset(&st, 0, sizeof(st));
        st.kind = TY_STR;
        sb_append(sb, "nc_str_push_str(");
        if (!ex->a->is_arrow) sb_append_c(sb, '&');
        em_expr(e, sb, recv, NULL);
        sb_append(sb, ", ");
        em_arg_maybe_slice(e, sb, ex->args[0], &st);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "push_char") == 0 && ex->arg_count >= 1u) {
        sb_append(sb, "nc_str_push_char(");
        if (!ex->a->is_arrow) sb_append_c(sb, '&');
        em_expr(e, sb, recv, NULL);
        sb_append(sb, ", (uint8_t)(");
        em_expr(e, sb, ex->args[0], NULL);
        sb_append(sb, "))");
        return true;
    }
    if (strcmp(mn, "clear") == 0) {
        sb_append(sb, "nc_str_clear(");
        if (!ex->a->is_arrow) sb_append_c(sb, '&');
        em_expr(e, sb, recv, NULL);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "free") == 0) {
        sb_append(sb, "nc_str_free(");
        if (!ex->a->is_arrow) sb_append_c(sb, '&');
        em_expr(e, sb, recv, NULL);
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}

bool em_str_member(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!e->usage->rt_str_own || ex->is_static_ref || ex->is_arrow) {
        return false;
    }
    if (!ex->a || !em_is_str_rvalue(ex->a)) return false;
    if (strcmp(ex->text, "len") == 0 || strcmp(ex->text, "ptr") == 0) {
        em_str_temp(e, sb, ex->a);
        sb_printf(sb, ".%s", ex->text);
        return true;
    }
    return false;
}

void em_str_index(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    StrBuf tb;
    sb_init(&tb);
    em_str_temp(e, &tb, ex->a);
    sb_printf(sb, "%s.ptr[nc_bounds_check(", sb_cstr(&tb));
    em_expr(e, sb, ex->b, NULL);
    sb_printf(sb, ", %s.len, \"%s\", %u)]", sb_cstr(&tb),
              e->cur_file_path ? e->cur_file_path : "", ex->loc.line);
    sb_free(&tb);
}

bool em_str_binop(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    bool la = (ex->a && ex->a->ty && ex->a->ty->kind == TY_STR);
    bool rb = (ex->b && ex->b->ty && ex->b->ty->kind == TY_STR);
    if (ex->op == TOK_PLUSEQ && la) {
        sb_append(sb, "nc_str_push_str(&(");
        em_expr(e, sb, ex->a, NULL);
        sb_append(sb, "), ");
        em_str_temp(e, sb, ex->b);
        sb_append_c(sb, ')');
        return true;
    }
    if (ex->op == TOK_EQ && la && e->usage->rt_str_own) {
        sb_append(sb, "nc_str_assign(&(");
        em_expr(e, sb, ex->a, NULL);
        sb_append(sb, "), ");
        if (rb && em_is_str_lvalue(ex->b)) {
            sb_append(sb, "nc_str_clone(");
            em_expr(e, sb, ex->b, NULL);
            sb_append_c(sb, ')');
        } else {
            em_expr(e, sb, ex->b, ex->a->ty);
        }
        sb_append_c(sb, ')');
        return true;
    }
    if ((ex->op == TOK_EQEQ || ex->op == TOK_BANGEQ) && la) {
        if (ex->op == TOK_BANGEQ) sb_append_c(sb, '!');
        sb_append(sb, "nc_str_eq(");
        em_str_temp(e, sb, ex->a);
        sb_append(sb, ", ");
        em_str_temp(e, sb, ex->b);
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}

void em_slice_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                   const AstType *expected)
{
    const AstType *bty = ex->a->ty;
    const char *fp = e->cur_file_path ? e->cur_file_path : "";
    int incl = ex->is_inclusive ? 1 : 0;

    if (bty && bty->kind == TY_PTR) {
        const AstType *el = (expected && expected->kind == TY_SLICE &&
                             expected->base)
                                ? expected->base : bty->base;
        const char *sl_n = em_slice_name(e, el);
        const char *lo = em_tmp(e, "slo");
        const char *hi = em_tmp(e, "shi");
        StrBuf lbuf, hbuf;
        sb_init(&lbuf); sb_init(&hbuf);
        em_expr(e, &lbuf, ex->b, NULL);
        em_expr(e, &hbuf, ex->c, NULL);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n", lo, sb_cstr(&lbuf));
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n", hi, sb_cstr(&hbuf));
        sb_free(&lbuf); sb_free(&hbuf);
        sb_printf(sb, "(%s){ (", sl_n);
        em_expr(e, sb, ex->a, NULL);
        sb_printf(sb, ") + %s, %s - %s%s }", lo, hi, lo, incl ? " + 1u" : "");
        return;
    }

    const char *lo = em_tmp(e, "slo");
    const char *hi = em_tmp(e, "shi");
    StrBuf bbuf, lbuf, hbuf;
    sb_init(&bbuf); sb_init(&lbuf); sb_init(&hbuf);
    if (bty && bty->kind == TY_STR) em_str_temp(e, &bbuf, ex->a);
    else em_expr(e, &bbuf, ex->a, NULL);
    em_expr(e, &lbuf, ex->b, NULL);
    em_expr(e, &hbuf, ex->c, NULL);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n", lo, sb_cstr(&lbuf));
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n", hi, sb_cstr(&hbuf));
    sb_free(&lbuf); sb_free(&hbuf);

    if (bty && bty->kind == TY_STR) {
        sb_printf(sb,
                  "(nc_str){ %s.ptr + %s, "
                  "nc_slice_bounds(%s, %s, %s.len, %d, \"%s\", %u), 0 }",
                  sb_cstr(&bbuf), lo, lo, hi, sb_cstr(&bbuf), incl, fp,
                  ex->loc.line);
    } else if (bty && bty->kind == TY_WSTR) {
        sb_printf(sb,
                  "(nc_wstr){ %s.ptr + %s, "
                  "nc_slice_bounds(%s, %s, %s.len, %d, \"%s\", %u) }",
                  sb_cstr(&bbuf), lo, lo, hi, sb_cstr(&bbuf), incl, fp,
                  ex->loc.line);
    } else if (bty && bty->kind == TY_SLICE) {
        const AstType *el = (expected && expected->kind == TY_SLICE &&
                             expected->base)
                                ? expected->base : bty->base;
        const char *sl_n = em_slice_name(e, el);
        sb_printf(sb,
                  "(%s){ %s.ptr + %s, "
                  "nc_slice_bounds(%s, %s, %s.len, %d, \"%s\", %u) }",
                  sl_n, sb_cstr(&bbuf), lo, lo, hi, sb_cstr(&bbuf), incl, fp,
                  ex->loc.line);
    } else {
        const AstType *el = (expected && expected->kind == TY_SLICE &&
                             expected->base)
                                ? expected->base : bty->base;
        const char *sl_n = em_slice_name(e, el);
        sb_printf(sb,
                  "(%s){ %s + %s, "
                  "nc_slice_bounds(%s, %s, sizeof(%s) / sizeof((%s)[0]), "
                  "%d, \"%s\", %u) }",
                  sl_n, sb_cstr(&bbuf), lo, lo, hi, sb_cstr(&bbuf),
                  sb_cstr(&bbuf), incl, fp, ex->loc.line);
    }
    sb_free(&bbuf);
}
