/* NeoC self-hosted map<K, V> expression/statement lowering */

include "emit_types"

const char *nc_em_map_name(Emitter *e, const AstType *mty) {
    return nc_std_req_map_cname(e->usage, e->arena, mty->base, mty->val_ty)
}

void nc_em_map_lit(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    const AstType *mty = ex->target_type
    const char *mname = nc_em_map_name(e, mty)
    const char *mt = nc_em_tmp(e, "mp")
    bool k_str = (e->usage->rt_str_own && mty->base->kind == .TY_STR)
    bool v_str = (e->usage->rt_str_own && mty->val_ty->kind == .TY_STR)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "%s %s = {0};\n", mname, mt)
    for (usize i = 0; i < ex->init_count; ++i) {
        const AstExpr *kx = ex->inits[i].index_expr
        const AstExpr *vx = ex->inits[i].value
        bool mk = (k_str && nc_em_is_str_rvalue(kx))
        bool mv = (v_str && nc_em_is_str_rvalue(vx))
        StrBuf kb
        StrBuf vb
        nc_sb_init(&kb); nc_sb_init(&vb)
        if (mk) nc_em_expr(e, &kb, kx, mty->base)
        else nc_em_arg_maybe_slice(e, &kb, kx, mty->base)
        if (mv) nc_em_expr(e, &vb, vx, mty->val_ty)
        else nc_em_arg_maybe_slice(e, &vb, vx, mty->val_ty)
        nc_em_indent(e, &e->pre)
        if (mk || mv) {
            const char *mks = mk ? "true" : "false"
            const char *mvs = mv ? "true" : "false"
            nc_sb_printf(&e->pre, "%s_put_mv(&%s, %s, %s, %s, %s);\n",
                         mname, mt, nc_sb_cstr(&kb), nc_sb_cstr(&vb), mks, mvs)
        } else {
            nc_sb_printf(&e->pre, "%s_put(&%s, %s, %s);\n",
                         mname, mt, nc_sb_cstr(&kb), nc_sb_cstr(&vb))
        }
        nc_sb_free(&kb); nc_sb_free(&vb)
    }
    nc_sb_append(sb, mt)
}

bool nc_em_map_call(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (ex->a == nil || ex->a->kind != .EX_MEMBER || ex->a->is_static_ref) {
        return false
    }
    const AstExpr *recv = ex->a->a
    if (recv == nil || recv->ty == nil) return false
    bool is_ptr = (recv->ty->kind == .TY_PTR)
    const AstType *mt = is_ptr ? recv->ty->base : recv->ty
    if (mt == nil || mt->kind != .TY_MAP) return false
    const char *mn = ex->a->text
    const char *mname = nc_em_map_name(e, mt)
    if (strcmp(mn, "free") == 0) {
        const char *amp = is_ptr ? "" : "&"
        nc_sb_printf(sb, "%s_free(%s", mname, amp)
        nc_em_expr(e, sb, recv, nil)
        nc_sb_append_c(sb, ')')
        return true
    }
    if (strcmp(mn, "get") == 0 || strcmp(mn, "has") == 0 ||
        strcmp(mn, "remove") == 0) {
        const char *amp = is_ptr ? "" : "&"
        nc_sb_printf(sb, "%s_%s(%s", mname, mn, amp)
        nc_em_expr(e, sb, recv, nil)
        nc_sb_append(sb, ", ")
        nc_em_arg_maybe_slice(e, sb, ex->args[0], mt->base)
        nc_sb_append_c(sb, ')')
        return true
    }
    return false
}

void nc_em_map_for(Emitter *e, const AstStmt *st) {
    const AstType *mt = st->expr->ty
    const char *mn = nc_em_map_name(e, mt)
    const char *cap_t = nc_em_tmp(e, "mc")
    const char *st_t = nc_em_tmp(e, "ms")
    const char *ks_t = nc_em_tmp(e, "mk")
    const char *vs_t = nc_em_tmp(e, "mv")
    const char *ix = nc_em_tmp(e, "mi")
    nc_em_indent(e, &e->out)
    nc_sb_printf(&e->out, "size_t %s = %s_cap(&", cap_t, mn)
    nc_em_expr(e, &e->out, st->expr, nil)
    nc_sb_append(&e->out, ");\n")
    nc_em_indent(e, &e->out)
    nc_sb_printf(&e->out, "uint8_t *%s = %s_st(&", st_t, mn)
    nc_em_expr(e, &e->out, st->expr, nil)
    nc_sb_append(&e->out, ");\n")
    nc_em_indent(e, &e->out)
    nc_em_type_plain(e, &e->out, mt->base)
    nc_sb_printf(&e->out, " *%s = %s_ks(&", ks_t, mn)
    nc_em_expr(e, &e->out, st->expr, nil)
    nc_sb_append(&e->out, ");\n")
    nc_em_indent(e, &e->out)
    nc_em_type_plain(e, &e->out, mt->val_ty)
    nc_sb_printf(&e->out, " *%s = %s_vs(&", vs_t, mn)
    nc_em_expr(e, &e->out, st->expr, nil)
    nc_sb_append(&e->out, ");\n")
    nc_em_indent(e, &e->out)
    nc_sb_printf(&e->out, "for (size_t %s = 0; %s < %s; ++%s) {\n",
                 ix, ix, cap_t, ix)
    e->indent += 1
    nc_em_indent(e, &e->out)
    nc_sb_printf(&e->out, "if (%s[%s] != 1) continue;\n", st_t, ix)
    bool disc_k = (st->name != nil && st->name[0] == '_' &&
                   st->name[1] == '\0')
    const char *kvar = disc_k ? nc_em_tmp(e, "u") : st->name
    nc_em_indent(e, &e->out)
    nc_em_type(e, &e->out, st->var_type, kvar)
    nc_sb_printf(&e->out, " = %s[%s];\n", ks_t, ix)
    if (disc_k) {
        nc_em_indent(e, &e->out)
        nc_sb_printf(&e->out, "(void)%s;\n", kvar)
    }
    if (st->name2 != nil) {
        bool disc_v = (st->name2[0] == '_' && st->name2[1] == '\0')
        const char *vvar = disc_v ? nc_em_tmp(e, "u") : st->name2
        nc_em_indent(e, &e->out)
        nc_em_type(e, &e->out, st->var_type2, vvar)
        const char *amp = ""
        if (st->var_type2 != nil && st->var_type2->kind == .TY_PTR) amp = "&"
        nc_sb_printf(&e->out, " = %s%s[%s];\n", amp, vs_t, ix)
        if (disc_v) {
            nc_em_indent(e, &e->out)
            nc_sb_printf(&e->out, "(void)%s;\n", vvar)
        }
    }
    nc_em_stmt(e, st->then_stmt)
    e->indent -= 1
    nc_em_indent(e, &e->out)
    nc_sb_append(&e->out, "}\n")
}
