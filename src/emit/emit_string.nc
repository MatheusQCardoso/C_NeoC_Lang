/* NeoC self-hosted str/wstr/slice emitter */

include "emit_types"

void nc_em_str_runtime(Emitter *e) {
    StdUsage *u = e->usage
    StrBuf *o = &e->out
    if (!u->rt_str_own) return

    nc_sb_append(o, "static inline const char *nc_str_cstr(nc_str s) {\n")
    nc_sb_append(o, "    return s.ptr ? (const char *)s.ptr : \"\";\n}\n")
    nc_sb_append(o, "static inline void nc_str_free(nc_str *s) {\n")
    nc_sb_append(o, "    if (s->cap) free((void *)s->ptr);\n")
    nc_sb_append(o, "    s->ptr = NULL; s->len = 0; s->cap = 0;\n}\n")
    nc_sb_append(o, "static inline void nc_str_drop(const nc_str *s) {\n")
    nc_sb_append(o, "    if (s->cap) free((void *)s->ptr);\n}\n")
    nc_sb_append(o, "static inline nc_str nc_str_clone(nc_str s) {\n")
    nc_sb_append(o, "    if (!s.cap) return s;\n")
    nc_sb_append(o, "    uint8_t *b = (uint8_t *)malloc(s.len + 1u);\n")
    nc_sb_append(o, "    if (!b) nc_trap(\"out of memory\", \"str\", 0);\n")
    nc_sb_append(o, "    if (s.len > 0) memcpy(b, s.ptr, s.len);\n")
    nc_sb_append(o, "    b[s.len] = 0;\n")
    nc_sb_append(o, "    return (nc_str){ b, s.len, s.len + 1u };\n}\n")
    nc_sb_append(o, "static inline nc_str nc_str_assign(")
    nc_sb_append(o, "nc_str *dst, nc_str src) {\n")
    nc_sb_append(o, "    if (dst->cap) free((void *)dst->ptr);\n")
    nc_sb_append(o, "    *dst = src;\n    return *dst;\n}\n")

    nc_sb_append(o, "static inline void nc_str_reserve(")
    nc_sb_append(o, "nc_str *s, size_t need) {\n")
    nc_sb_append(o, "    if (s->cap && need + 1u <= s->cap) return;\n")
    nc_sb_append(o, "    size_t nc = s->cap ? s->cap * 2u : 32u;\n")
    nc_sb_append(o, "    while (nc < need + 1u) nc *= 2u;\n")
    nc_sb_append(o, "    uint8_t *nb;\n    if (s->cap) {\n")
    nc_sb_append(o, "        nb = (uint8_t *)realloc((void *)s->ptr, nc);\n")
    nc_sb_append(o, "        if (NC_UNLIKELY(!nb))\n")
    nc_sb_append(o, "            nc_trap(\"out of memory\", \"str\", 0);\n")
    nc_sb_append(o, "    } else {\n")
    nc_sb_append(o, "        nb = (uint8_t *)malloc(nc);\n")
    nc_sb_append(o, "        if (NC_UNLIKELY(!nb))\n")
    nc_sb_append(o, "            nc_trap(\"out of memory\", \"str\", 0);\n")
    nc_sb_append(o, "        if (s->len > 0 && s->ptr) ")
    nc_sb_append(o, "memcpy(nb, s->ptr, s->len);\n")
    nc_sb_append(o, "        nb[s->len] = 0;\n    }\n")
    nc_sb_append(o, "    s->ptr = nb; s->cap = nc;\n}\n")

    nc_sb_append(o, "static inline void nc_str_push_str(")
    nc_sb_append(o, "nc_str *s, nc_str src) {\n")
    nc_sb_append(o, "    if (src.len == 0u) return;\n")
    nc_sb_append(o, "    size_t ol = s->len;\n")
    nc_sb_append(o, "    bool alias = (s->ptr && src.ptr >= s->ptr &&\n")
    nc_sb_append(o, "                  src.ptr < s->ptr + ol);\n")
    nc_sb_append(o, "    size_t off = alias ? (size_t)(src.ptr - s->ptr)")
    nc_sb_append(o, " : 0u;\n")
    nc_sb_append(o, "    nc_str_reserve(s, ol + src.len);\n")
    nc_sb_append(o, "    uint8_t *dst = (uint8_t *)s->ptr;\n")
    nc_sb_append(o, "    const uint8_t *sp = alias ? (dst + off)")
    nc_sb_append(o, " : src.ptr;\n")
    nc_sb_append(o, "    memmove(dst + ol, sp, src.len);\n")
    nc_sb_append(o, "    s->len = ol + src.len; dst[s->len] = 0;\n}\n")
    nc_sb_append(o, "static inline void nc_str_push_char(")
    nc_sb_append(o, "nc_str *s, uint8_t c) {\n")
    nc_sb_append(o, "    nc_str_reserve(s, s->len + 1u);\n")
    nc_sb_append(o, "    uint8_t *dst = (uint8_t *)s->ptr;\n")
    nc_sb_append(o, "    dst[s->len++] = c; dst[s->len] = 0;\n}\n")
    nc_sb_append(o, "static inline void nc_str_clear(nc_str *s) {\n")
    nc_sb_append(o, "    s->len = 0;\n")
    nc_sb_append(o, "    if (s->cap) ((uint8_t *)s->ptr)[0] = 0;\n")
    nc_sb_append(o, "    else s->ptr = (const uint8_t *)\"\";\n}\n")

    if (u->rt_str_cat) {
        nc_sb_append(o, "static inline nc_str nc_str_concat(")
        nc_sb_append(o, "size_t n, const nc_str *parts) {\n")
        nc_sb_append(o, "    size_t tot = 0;\n")
        nc_sb_append(o, "    for (size_t i = 0; i < n; ++i) ")
        nc_sb_append(o, "tot += parts[i].len;\n")
        nc_sb_append(o, "    if (tot == 0u) return (nc_str)")
        nc_sb_append(o, "{ (const uint8_t *)\"\", 0, 0 };\n")
        nc_sb_append(o, "    uint8_t *b = (uint8_t *)malloc(tot + 1u);\n")
        nc_sb_append(o, "    if (NC_UNLIKELY(!b)) ")
        nc_sb_append(o, "nc_trap(\"out of memory\", \"str\", 0);\n")
        nc_sb_append(o, "    size_t off = 0;\n")
        nc_sb_append(o, "    for (size_t i = 0; i < n; ++i) {\n")
        nc_sb_append(o, "        if (parts[i].len > 0u) {\n")
        nc_sb_append(o, "            memcpy(b + off, parts[i].ptr, ")
        nc_sb_append(o, "parts[i].len);\n")
        nc_sb_append(o, "            off += parts[i].len;\n")
        nc_sb_append(o, "        }\n    }\n    b[tot] = 0;\n")
        nc_sb_append(o, "    return (nc_str){ b, tot, tot + 1u };\n}\n")
    }
    if (u->rt_str_fmt) {
        nc_sb_append(o, "static inline nc_str nc_str_fmt(")
        nc_sb_append(o, "const char *fmt, ...) {\n")
        nc_sb_append(o, "    char tmp[256];\n")
        nc_sb_append(o, "    va_list ap, ap2;\n")
        nc_sb_append(o, "    va_start(ap, fmt);\n")
        nc_sb_append(o, "    va_copy(ap2, ap);\n")
        nc_sb_append(o, "    int n = vsnprintf(tmp, sizeof(tmp), fmt, ap);\n")
        nc_sb_append(o, "    va_end(ap);\n    if (n <= 0) {\n")
        nc_sb_append(o, "        va_end(ap2);\n")
        nc_sb_append(o, "        return (nc_str)")
        nc_sb_append(o, "{ (const uint8_t *)\"\", 0, 0 };\n    }\n")
        nc_sb_append(o, "    size_t cap = (size_t)n + 1u;\n")
        nc_sb_append(o, "    uint8_t *b = (uint8_t *)malloc(cap);\n")
        nc_sb_append(o, "    if (NC_UNLIKELY(!b)) {\n")
        nc_sb_append(o, "        va_end(ap2);\n")
        nc_sb_append(o, "        nc_trap(\"out of memory\", \"str\", 0);\n")
        nc_sb_append(o, "    }\n    if (cap <= sizeof(tmp)) {\n")
        nc_sb_append(o, "        memcpy(b, tmp, cap);\n    } else {\n")
        nc_sb_append(o, "        vsnprintf((char *)b, cap, fmt, ap2);\n")
        nc_sb_append(o, "    }\n    va_end(ap2);\n")
        nc_sb_append(o, "    return (nc_str){ b, (size_t)n, cap };\n}\n")
    }
    nc_sb_append_c(o, '\n')
}

bool nc_em_is_str_lvalue(const AstExpr *ex) {
    if (ex == nil) return false
    return ex->kind == .EX_IDENT || ex->kind == .EX_MEMBER ||
           ex->kind == .EX_INDEX ||
           (ex->kind == .EX_UNARY && ex->op == .TOK_STAR)
}

bool nc_em_is_str_rvalue(const AstExpr *ex) {
    if (ex == nil || ex->ty == nil || ex->ty->kind != .TY_STR) return false
    if (ex->kind == .EX_STRING || ex->kind == .EX_RAW_STRING ||
        ex->kind == .EX_NAMEOF || nc_em_is_str_lvalue(ex)) {
        return false
    }
    return true
}

void nc_em_str_temp(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (!e->usage->rt_str_own || !nc_em_is_str_rvalue(ex)) {
        nc_em_expr(e, sb, ex, nil)
        return
    }
    const char *t = nc_em_tmp(e, "st")
    StrBuf eb
    nc_sb_init(&eb)
    nc_em_expr(e, &eb, ex, nil)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "nc_str %s = %s;\n", t, nc_sb_cstr(&eb))
    nc_sb_free(&eb)
    nc_em_indent(e, &e->post)
    nc_sb_printf(&e->post, "nc_str_free(&%s);\n", t)
    nc_sb_append(sb, t)
}

void nc_em_standalone_interp(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (nc_ex_is_pure_str_interp(ex)) {
        StrBuf items
        nc_sb_init(&items)
        usize cnt = 0
        for (usize i = 0; i < ex->part_count; ++i) {
            if (ex->parts[i].text_len > 0) {
                if (cnt > 0) nc_sb_append(&items, ", ")
                nc_em_nc_str_lit(&items, ex->parts[i].text,
                                 ex->parts[i].text_len, false, false)
                cnt += 1
            }
            const AstExpr *se = ex->parts[i].expr
            if (se == nil) continue
            if (cnt > 0) nc_sb_append(&items, ", ")
            nc_em_str_temp(e, &items, se)
            cnt += 1
        }
        if (cnt == 0) {
            nc_sb_append(sb, "(nc_str){ (const uint8_t *)\"\", 0, 0 }")
        } else {
            nc_sb_printf(sb, "nc_str_concat(%zu, (const nc_str[]){ %s })",
                         cnt, nc_sb_cstr(&items))
        }
        nc_sb_free(&items)
        return
    }
    StrBuf fmt
    StrBuf args
    nc_sb_init(&fmt)
    nc_sb_init(&args)
    for (usize i = 0; i < ex->part_count; ++i) {
        nc_sb_append_n(&fmt, ex->parts[i].text, ex->parts[i].text_len)
        const AstExpr *se = ex->parts[i].expr
        if (se == nil) continue
        nc_sb_append(&fmt, nc_em_interp_fmt_spec(se->ty, false))
        nc_em_interp_arg(e, &args, se)
    }
    nc_sb_append(sb, "nc_str_fmt(\"")
    nc_sb_append_n(sb, nc_sb_cstr(&fmt), fmt.len)
    nc_sb_append_c(sb, '"')
    nc_sb_append_n(sb, nc_sb_cstr(&args), args.len)
    nc_sb_append_c(sb, ')')
    nc_sb_free(&fmt)
    nc_sb_free(&args)
}

bool nc_em_str_call(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (ex->a == nil || ex->a->kind != .EX_MEMBER || ex->a->is_static_ref) {
        return false
    }
    const AstExpr *recv = ex->a->a
    if (recv == nil || recv->ty == nil) return false
    const AstType *rt = recv->ty
    if (rt->kind == .TY_PTR && rt->base != nil) rt = rt->base
    if (rt->kind != .TY_STR) return false
    const char *mn = ex->a->text
    if (strcmp(mn, "cstr") == 0) {
        nc_sb_append(sb, "nc_str_cstr(")
        if (ex->a->is_arrow) {
            nc_sb_append(sb, "*(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append_c(sb, ')')
        } else {
            nc_em_str_temp(e, sb, recv)
        }
        nc_sb_append_c(sb, ')')
        return true
    }
    if (strcmp(mn, "push_str") == 0 && ex->arg_count >= 1) {
        AstType st
        memset(&st, 0, sizeof(AstType))
        st.kind = .TY_STR
        nc_sb_append(sb, "nc_str_push_str(")
        if (!ex->a->is_arrow) nc_sb_append_c(sb, '&')
        nc_em_expr(e, sb, recv, nil)
        nc_sb_append(sb, ", ")
        nc_em_arg_maybe_slice(e, sb, ex->args[0], &st)
        nc_sb_append_c(sb, ')')
        return true
    }
    if (strcmp(mn, "push_char") == 0 && ex->arg_count >= 1) {
        nc_sb_append(sb, "nc_str_push_char(")
        if (!ex->a->is_arrow) nc_sb_append_c(sb, '&')
        nc_em_expr(e, sb, recv, nil)
        nc_sb_append(sb, ", (uint8_t)(")
        nc_em_expr(e, sb, ex->args[0], nil)
        nc_sb_append(sb, "))")
        return true
    }
    if (strcmp(mn, "clear") == 0) {
        nc_sb_append(sb, "nc_str_clear(")
        if (!ex->a->is_arrow) nc_sb_append_c(sb, '&')
        nc_em_expr(e, sb, recv, nil)
        nc_sb_append_c(sb, ')')
        return true
    }
    if (strcmp(mn, "free") == 0) {
        nc_sb_append(sb, "nc_str_free(")
        if (!ex->a->is_arrow) nc_sb_append_c(sb, '&')
        nc_em_expr(e, sb, recv, nil)
        nc_sb_append_c(sb, ')')
        return true
    }
    return false
}

bool nc_em_str_member(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (!e->usage->rt_str_own || ex->is_static_ref || ex->is_arrow) {
        return false
    }
    if (ex->a == nil || !nc_em_is_str_rvalue(ex->a)) return false
    if (strcmp(ex->text, "len") == 0 || strcmp(ex->text, "ptr") == 0) {
        nc_em_str_temp(e, sb, ex->a)
        nc_sb_printf(sb, ".%s", ex->text)
        return true
    }
    return false
}

void nc_em_str_index(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    StrBuf tb
    nc_sb_init(&tb)
    nc_em_str_temp(e, &tb, ex->a)
    nc_sb_printf(sb, "%s.ptr[nc_bounds_check(", nc_sb_cstr(&tb))
    nc_em_expr(e, sb, ex->b, nil)
    const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""
    nc_sb_printf(sb, ", %s.len, \"%s\", %u)]", nc_sb_cstr(&tb),
                 fp, ex->loc.line)
    nc_sb_free(&tb)
}

bool nc_em_str_binop(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    bool la = (ex->a != nil && ex->a->ty != nil && ex->a->ty->kind == .TY_STR)
    bool rb = (ex->b != nil && ex->b->ty != nil && ex->b->ty->kind == .TY_STR)
    if (ex->op == .TOK_PLUSEQ && la) {
        nc_sb_append(sb, "nc_str_push_str(&(")
        nc_em_expr(e, sb, ex->a, nil)
        nc_sb_append(sb, "), ")
        nc_em_str_temp(e, sb, ex->b)
        nc_sb_append_c(sb, ')')
        return true
    }
    if (ex->op == .TOK_EQ && la && e->usage->rt_str_own) {
        nc_sb_append(sb, "nc_str_assign(&(")
        nc_em_expr(e, sb, ex->a, nil)
        nc_sb_append(sb, "), ")
        if (rb && nc_em_is_str_lvalue(ex->b)) {
            nc_sb_append(sb, "nc_str_clone(")
            nc_em_expr(e, sb, ex->b, nil)
            nc_sb_append_c(sb, ')')
        } else {
            nc_em_expr(e, sb, ex->b, ex->a->ty)
        }
        nc_sb_append_c(sb, ')')
        return true
    }
    if ((ex->op == .TOK_EQEQ || ex->op == .TOK_BANGEQ) && la) {
        if (ex->op == .TOK_BANGEQ) nc_sb_append_c(sb, '!')
        nc_sb_append(sb, "nc_str_eq(")
        nc_em_str_temp(e, sb, ex->a)
        nc_sb_append(sb, ", ")
        nc_em_str_temp(e, sb, ex->b)
        nc_sb_append_c(sb, ')')
        return true
    }
    return false
}

void nc_em_slice_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                      const AstType *expected) {
    const AstType *bty = ex->a->ty
    const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""
    i32 incl = ex->is_inclusive ? 1 : 0
    if (bty != nil && bty->kind == .TY_PTR) {
        const AstType *el = bty->base
        if (expected != nil && expected->kind == .TY_SLICE &&
            expected->base != nil) el = expected->base
        const char *sl_n = nc_em_slice_name(e, el)
        const char *lo = nc_em_tmp(e, "slo")
        const char *hi = nc_em_tmp(e, "shi")
        StrBuf lbuf
        StrBuf hbuf
        nc_sb_init(&lbuf); nc_sb_init(&hbuf)
        nc_em_expr(e, &lbuf, ex->b, nil)
        nc_em_expr(e, &hbuf, ex->c, nil)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n",
                     lo, nc_sb_cstr(&lbuf))
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n",
                     hi, nc_sb_cstr(&hbuf))
        nc_sb_free(&lbuf); nc_sb_free(&hbuf)
        nc_sb_printf(sb, "(%s){ (", sl_n)
        nc_em_expr(e, sb, ex->a, nil)
        const char *inc_s = (incl != 0) ? " + 1u" : ""
        nc_sb_printf(sb, ") + %s, %s - %s%s }", lo, hi, lo, inc_s)
        return
    }
    const char *lo = nc_em_tmp(e, "slo")
    const char *hi = nc_em_tmp(e, "shi")
    StrBuf bbuf
    StrBuf lbuf
    StrBuf hbuf
    nc_sb_init(&bbuf); nc_sb_init(&lbuf); nc_sb_init(&hbuf)
    if (bty != nil && bty->kind == .TY_STR) nc_em_str_temp(e, &bbuf, ex->a)
    else nc_em_expr(e, &bbuf, ex->a, nil)
    nc_em_expr(e, &lbuf, ex->b, nil)
    nc_em_expr(e, &hbuf, ex->c, nil)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n", lo, nc_sb_cstr(&lbuf))
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "size_t %s = (size_t)(%s);\n", hi, nc_sb_cstr(&hbuf))
    nc_sb_free(&lbuf); nc_sb_free(&hbuf)
    if (bty != nil && bty->kind == .TY_STR) {
        nc_sb_printf(sb, "(nc_str){ %s.ptr + %s, ", nc_sb_cstr(&bbuf), lo)
        nc_sb_printf(sb, "nc_slice_bounds(%s, %s, %s.len, %d, \"%s\", %u), 0 }",
                     lo, hi, nc_sb_cstr(&bbuf), incl, fp, ex->loc.line)
    } else if (bty != nil && bty->kind == .TY_WSTR) {
        nc_sb_printf(sb, "(nc_wstr){ %s.ptr + %s, ", nc_sb_cstr(&bbuf), lo)
        nc_sb_printf(sb, "nc_slice_bounds(%s, %s, %s.len, %d, \"%s\", %u) }",
                     lo, hi, nc_sb_cstr(&bbuf), incl, fp, ex->loc.line)
    } else if (bty != nil && bty->kind == .TY_SLICE) {
        const AstType *el = bty->base
        if (expected != nil && expected->kind == .TY_SLICE &&
            expected->base != nil) el = expected->base
        const char *sl_n = nc_em_slice_name(e, el)
        nc_sb_printf(sb, "(%s){ %s.ptr + %s, ", sl_n, nc_sb_cstr(&bbuf), lo)
        nc_sb_printf(sb, "nc_slice_bounds(%s, %s, %s.len, %d, \"%s\", %u) }",
                     lo, hi, nc_sb_cstr(&bbuf), incl, fp, ex->loc.line)
    } else {
        const AstType *el = bty->base
        if (expected != nil && expected->kind == .TY_SLICE &&
            expected->base != nil) el = expected->base
        const char *sl_n = nc_em_slice_name(e, el)
        nc_sb_printf(sb, "(%s){ %s + %s, ", sl_n, nc_sb_cstr(&bbuf), lo)
        nc_sb_printf(sb, "nc_slice_bounds(%s, %s, ", lo, hi)
        nc_sb_printf(sb, "sizeof(%s) / sizeof((%s)[0]), %d, \"%s\", %u) }",
                     nc_sb_cstr(&bbuf), nc_sb_cstr(&bbuf), incl, fp,
                     ex->loc.line)
    }
    nc_sb_free(&bbuf)
}
