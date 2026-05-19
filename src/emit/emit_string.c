#include "emit/emit.h"

#include <string.h>

void em_string_runtime(Emitter *e)
{
    StdUsage *u = e->usage;
    StrBuf *o = &e->out;
    if (!u->rt_string) return;

    sb_append(o,
        "typedef struct {\n"
        "    uint8_t sbo[32];\n"
        "    uint8_t *heap;\n"
        "    size_t len;\n"
        "    size_t cap;\n"
        "} nc_string;\n"
        "static inline const uint8_t *nc_string_ptr(const nc_string *s) {\n"
        "    return s->heap ? s->heap : s->sbo;\n"
        "}\n"
        "static inline uint8_t *nc_string_mptr(nc_string *s) {\n"
        "    return s->heap ? s->heap : s->sbo;\n"
        "}\n"
        "static inline nc_str nc_string_as_str(const nc_string *s) {\n"
        "    return (nc_str){ nc_string_ptr(s), s->len };\n"
        "}\n"
        "static inline const char *nc_string_cstr(const nc_string *s) {\n"
        "    return (const char *)nc_string_ptr(s);\n"
        "}\n"
        "static inline void nc_string_free(nc_string *s) {\n"
        "    if (s->heap) { free(s->heap); s->heap = NULL; }\n"
        "    s->sbo[0] = 0; s->len = 0; s->cap = 0;\n"
        "}\n"
        "static inline void nc_string_drop(const nc_string *s) {\n"
        "    if (s->heap) free(s->heap);\n"
        "}\n");

    sb_append(o,
        "static inline nc_string nc_string_from_bytes("
        "const uint8_t *p, size_t n) {\n"
        "    nc_string s = {0};\n"
        "    if (n < sizeof(s.sbo)) {\n"
        "        if (n > 0) memcpy(s.sbo, p, n);\n"
        "        s.sbo[n] = 0; s.len = n;\n"
        "        return s;\n"
        "    }\n"
        "    s.cap = n + 1u;\n"
        "    s.heap = (uint8_t *)malloc(s.cap);\n"
        "    if (!s.heap) nc_trap(\"out of memory\", \"String\", 0);\n"
        "    memcpy(s.heap, p, n); s.heap[n] = 0; s.len = n;\n"
        "    return s;\n"
        "}\n"
        "static inline nc_string nc_string_from_str(nc_str s) {\n"
        "    return nc_string_from_bytes(s.ptr, s.len);\n"
        "}\n"
        "static inline nc_string nc_string_clone(const nc_string *s) {\n"
        "    return nc_string_from_bytes(nc_string_ptr(s), s->len);\n"
        "}\n"
        "static inline nc_string nc_string_assign("
        "nc_string *dst, nc_string src) {\n"
        "    if (dst->heap) free(dst->heap);\n"
        "    *dst = src;\n"
        "    return *dst;\n"
        "}\n");

    sb_append(o,
        "static inline bool nc_string_eq("
        "const nc_string *a, const nc_string *b) {\n"
        "    return a->len == b->len && (a->len == 0 ||\n"
        "           memcmp(nc_string_ptr(a), nc_string_ptr(b), "
        "a->len) == 0);\n"
        "}\n"
        "static inline bool nc_string_eq_str("
        "const nc_string *a, nc_str b) {\n"
        "    return a->len == b.len && (a->len == 0 ||\n"
        "           memcmp(nc_string_ptr(a), b.ptr, a->len) == 0);\n"
        "}\n"
        "static inline void nc_string_reserve(nc_string *s, size_t need) {\n"
        "    if (need + 1u <= (s->heap ? s->cap : sizeof(s->sbo))) return;\n"
        "    size_t nc = s->heap ? s->cap * 2u : 64u;\n"
        "    while (nc < need + 1u) nc *= 2u;\n"
        "    uint8_t *nb = (uint8_t *)malloc(nc);\n"
        "    if (!nb) nc_trap(\"out of memory\", \"String\", 0);\n"
        "    if (s->len > 0) memcpy(nb, nc_string_ptr(s), s->len);\n"
        "    nb[s->len] = 0;\n"
        "    if (s->heap) free(s->heap);\n"
        "    s->heap = nb; s->cap = nc;\n"
        "}\n");

    sb_append(o,
        "static inline void nc_string_push_str(nc_string *s, nc_str src) {\n"
        "    if (src.len == 0u) return;\n"
        "    size_t ol = s->len;\n"
        "    const uint8_t *cur = nc_string_ptr(s);\n"
        "    bool alias = (src.ptr >= cur && src.ptr < cur + ol);\n"
        "    size_t off = alias ? (size_t)(src.ptr - cur) : 0u;\n"
        "    nc_string_reserve(s, ol + src.len);\n"
        "    uint8_t *dst = nc_string_mptr(s);\n"
        "    const uint8_t *sp = alias ? (dst + off) : src.ptr;\n"
        "    memmove(dst + ol, sp, src.len);\n"
        "    s->len = ol + src.len; dst[s->len] = 0;\n"
        "}\n"
        "static inline void nc_string_push_char(nc_string *s, uint8_t c) {\n"
        "    nc_string_reserve(s, s->len + 1u);\n"
        "    uint8_t *dst = nc_string_mptr(s);\n"
        "    dst[s->len++] = c; dst[s->len] = 0;\n"
        "}\n"
        "static inline void nc_string_clear(nc_string *s) {\n"
        "    s->len = 0; nc_string_mptr(s)[0] = 0;\n"
        "}\n");

    if (u->rt_string_fmt) {
        sb_append(o,
            "static inline nc_string nc_string_fmt(const char *fmt, ...) {\n"
            "    nc_string s = {0};\n"
            "    va_list ap, ap2;\n"
            "    va_start(ap, fmt);\n"
            "    va_copy(ap2, ap);\n"
            "    int n = vsnprintf((char *)s.sbo, sizeof(s.sbo), fmt, ap);\n"
            "    va_end(ap);\n"
            "    if (n < 0) { va_end(ap2); return s; }\n"
            "    if ((size_t)n < sizeof(s.sbo)) {\n"
            "        va_end(ap2); s.len = (size_t)n; return s;\n"
            "    }\n"
            "    s.cap = (size_t)n + 1u;\n"
            "    s.heap = (uint8_t *)malloc(s.cap);\n"
            "    if (!s.heap) {\n"
            "        va_end(ap2);\n"
            "        nc_trap(\"out of memory\", \"String\", 0);\n"
            "    }\n"
            "    vsnprintf((char *)s.heap, s.cap, fmt, ap2);\n"
            "    va_end(ap2); s.len = (size_t)n;\n"
            "    return s;\n"
            "}\n");
    }
    sb_append_c(o, '\n');
}

void em_string_ptr_arg(Emitter *e, StrBuf *sb, const AstExpr *ex,
                       bool is_arrow)
{
    if (is_arrow) {
        em_expr(e, sb, ex, NULL);
        return;
    }
    if (ex->kind == EX_IDENT || ex->kind == EX_MEMBER ||
        ex->kind == EX_INDEX) {
        sb_append(sb, "&(");
        em_expr(e, sb, ex, NULL);
        sb_append_c(sb, ')');
        return;
    }
    const char *t = em_tmp(e, "st");
    StrBuf eb;
    sb_init(&eb);
    em_expr(e, &eb, ex, ex->ty);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "nc_string %s = %s;\n", t, sb_cstr(&eb));
    sb_free(&eb);
    em_indent(e, &e->post);
    sb_printf(&e->post, "nc_string_free(&%s);\n", t);
    sb_printf(sb, "&%s", t);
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
    sb_append(sb, "nc_string_fmt(\"");
    sb_append_n(sb, sb_cstr(&fmt), fmt.len);
    sb_append_c(sb, '"');
    sb_append_n(sb, sb_cstr(&args), args.len);
    sb_append_c(sb, ')');
    sb_free(&fmt);
    sb_free(&args);
}

bool em_string_call(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!ex->a || ex->a->kind != EX_MEMBER || ex->a->is_static_ref) {
        return false;
    }
    const AstExpr *recv = ex->a->a;
    if (!recv || !recv->ty) return false;
    const AstType *rt = recv->ty;
    if (rt->kind == TY_PTR && rt->base) rt = rt->base;
    if (rt->kind != TY_STRING) return false;

    const char *mn = ex->a->text;
    if (strcmp(mn, "as_str") == 0) {
        sb_append(sb, "nc_string_as_str(");
        em_string_ptr_arg(e, sb, recv, ex->a->is_arrow);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "cstr") == 0) {
        sb_append(sb, "nc_string_cstr(");
        em_string_ptr_arg(e, sb, recv, ex->a->is_arrow);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "push_str") == 0 && ex->arg_count >= 1u) {
        AstType str_ty;
        memset(&str_ty, 0, sizeof(str_ty));
        str_ty.kind = TY_STR;
        sb_append(sb, "nc_string_push_str(");
        em_string_ptr_arg(e, sb, recv, ex->a->is_arrow);
        sb_append(sb, ", ");
        em_arg_maybe_slice(e, sb, ex->args[0], &str_ty);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "push_char") == 0 && ex->arg_count >= 1u) {
        sb_append(sb, "nc_string_push_char(");
        em_string_ptr_arg(e, sb, recv, ex->a->is_arrow);
        sb_append(sb, ", (uint8_t)(");
        em_expr(e, sb, ex->args[0], NULL);
        sb_append(sb, "))");
        return true;
    }
    if (strcmp(mn, "clear") == 0) {
        sb_append(sb, "nc_string_clear(");
        em_string_ptr_arg(e, sb, recv, ex->a->is_arrow);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "free") == 0) {
        sb_append(sb, "nc_string_free(");
        em_string_ptr_arg(e, sb, recv, ex->a->is_arrow);
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}

bool em_string_member(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!ex->a || !ex->a->ty || ex->is_static_ref) return false;
    const AstType *rt = ex->a->ty;
    if (rt->kind == TY_PTR && rt->base) rt = rt->base;
    if (rt->kind != TY_STRING) return false;
    if (strcmp(ex->text, "len") == 0) {
        sb_append_c(sb, '(');
        em_string_ptr_arg(e, sb, ex->a, ex->is_arrow);
        sb_append(sb, ")->len");
        return true;
    }
    if (strcmp(ex->text, "ptr") == 0) {
        sb_append(sb, "nc_string_ptr(");
        em_string_ptr_arg(e, sb, ex->a, ex->is_arrow);
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}

void em_string_lit(StrBuf *sb, const char *text, size_t len, bool is_raw)
{
    sb_append(sb, "nc_string_from_bytes((const uint8_t *)");
    if (is_raw) em_raw_str_lit(sb, text, len);
    else em_c_str_lit(sb, text, len, false);
    sb_append(sb, ", sizeof(");
    if (is_raw) em_raw_str_lit(sb, text, len);
    else em_c_str_lit(sb, text, len, false);
    sb_append(sb, ") - 1)");
}

void em_string_index(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    StrBuf pb;
    sb_init(&pb);
    em_string_ptr_arg(e, &pb, ex->a, false);
    sb_printf(sb, "nc_string_ptr(%s)[nc_bounds_check(", sb_cstr(&pb));
    em_expr(e, sb, ex->b, NULL);
    sb_printf(sb, ", (%s)->len, \"%s\", %u)]", sb_cstr(&pb),
              e->cur_file_path ? e->cur_file_path : "", ex->loc.line);
    sb_free(&pb);
}

bool em_string_binop(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    bool la = (ex->a && ex->a->ty && ex->a->ty->kind == TY_STRING);
    bool rb = (ex->b && ex->b->ty && ex->b->ty->kind == TY_STRING);
    if (ex->op == TOK_EQ && la) {
        sb_append(sb, "nc_string_assign(&(");
        em_expr(e, sb, ex->a, NULL);
        sb_append(sb, "), ");
        if (rb && (ex->b->kind == EX_IDENT || ex->b->kind == EX_MEMBER ||
                   ex->b->kind == EX_INDEX)) {
            sb_append(sb, "nc_string_clone(&(");
            em_expr(e, sb, ex->b, NULL);
            sb_append(sb, "))");
        } else {
            em_arg_maybe_slice(e, sb, ex->b, ex->a->ty);
        }
        sb_append_c(sb, ')');
        return true;
    }
    if ((ex->op == TOK_EQEQ || ex->op == TOK_BANGEQ) && (la || rb)) {
        bool a_lit = (ex->a && (ex->a->kind == EX_STRING ||
                                ex->a->kind == EX_RAW_STRING));
        bool b_lit = (ex->b && (ex->b->kind == EX_STRING ||
                                ex->b->kind == EX_RAW_STRING));
        if (ex->op == TOK_BANGEQ) sb_append_c(sb, '!');
        if (la && rb && !a_lit && !b_lit) {
            sb_append(sb, "nc_string_eq(");
            em_string_ptr_arg(e, sb, ex->a, false);
            sb_append(sb, ", ");
            em_string_ptr_arg(e, sb, ex->b, false);
        } else {
            AstType st;
            memset(&st, 0, sizeof(st));
            st.kind = TY_STR;
            bool left_owned = (la && !a_lit);
            sb_append(sb, "nc_string_eq_str(");
            em_string_ptr_arg(e, sb, left_owned ? ex->a : ex->b, false);
            sb_append(sb, ", ");
            em_expr(e, sb, left_owned ? ex->b : ex->a, &st);
        }
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}
