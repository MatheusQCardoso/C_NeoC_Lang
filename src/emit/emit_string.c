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

    if (u->rt_str_fmt) {
        sb_append(o,
            "static inline nc_str nc_str_fmt(const char *fmt, ...) {\n"
            "    va_list ap, ap2;\n"
            "    va_start(ap, fmt);\n"
            "    va_copy(ap2, ap);\n"
            "    int n = vsnprintf(NULL, 0, fmt, ap);\n"
            "    va_end(ap);\n"
            "    if (n < 0) {\n"
            "        va_end(ap2);\n"
            "        return (nc_str){ (const uint8_t *)\"\", 0, 0 };\n"
            "    }\n"
            "    size_t cap = (size_t)n + 1u;\n"
            "    uint8_t *b = (uint8_t *)malloc(cap);\n"
            "    if (!b) {\n"
            "        va_end(ap2);\n"
            "        nc_trap(\"out of memory\", \"str\", 0);\n"
            "    }\n"
            "    vsnprintf((char *)b, cap, fmt, ap2);\n"
            "    va_end(ap2);\n"
            "    return (nc_str){ b, (size_t)n, cap };\n"
            "}\n");
    }
    sb_append_c(o, '\n');
}

static bool is_str_rvalue(const AstExpr *ex)
{
    if (!ex || !ex->ty || ex->ty->kind != TY_STR) return false;
    switch (ex->kind) {
        case EX_STRING:
        case EX_RAW_STRING:
        case EX_NAMEOF:
        case EX_IDENT:
        case EX_MEMBER:
        case EX_INDEX:
            return false;
        default:
            return true;
    }
}

void em_str_temp(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!e->usage->rt_str_own || !is_str_rvalue(ex)) {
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
    if (!ex->a || !is_str_rvalue(ex->a)) return false;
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
    if (ex->op == TOK_EQ && la && e->usage->rt_str_own) {
        sb_append(sb, "nc_str_assign(&(");
        em_expr(e, sb, ex->a, NULL);
        sb_append(sb, "), ");
        if (rb && (ex->b->kind == EX_IDENT || ex->b->kind == EX_MEMBER ||
                   ex->b->kind == EX_INDEX)) {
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
