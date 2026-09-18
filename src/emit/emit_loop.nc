/* NeoC self-hosted C11 loop statement emitter */

include "emit_types"

static bool nc_is_discard_name(const char *name) {
    return name != nil && name[0] == '_' && name[1] == '\0'
}

void nc_em_loop_stmt(Emitter *e, const AstStmt *st) {
    switch (st->kind) {
        case .ST_WHILE: {
            StrBuf ex
            nc_sb_init(&ex)
            nc_em_expr(e, &ex, st->expr, nil)
            if (e->pre.len > 0 || e->post.len > 0) {
                const char *wc = nc_em_tmp(e, "wc")
                nc_em_indent(e, &e->out)
                nc_sb_append(&e->out, "for (;;) {\n")
                e->indent++
                nc_em_flush_pre(e)
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "int %s = (%s) != 0;\n",
                             wc, nc_sb_cstr(&ex))
                nc_em_flush_post(e)
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "if (!%s) break;\n", wc)
                if (st->then_stmt != nil && st->then_stmt->kind == .ST_BLOCK) {
                    nc_em_block(e, st->then_stmt, true, nil)
                } else {
                    nc_em_stmt(e, st->then_stmt)
                }
                e->indent--
                nc_em_indent(e, &e->out)
                nc_sb_append(&e->out, "}\n")
            } else {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "while (%s)\n", nc_sb_cstr(&ex))
                if (st->then_stmt != nil && st->then_stmt->kind == .ST_BLOCK) {
                    nc_em_block(e, st->then_stmt, true, nil)
                } else {
                    nc_em_stmt(e, st->then_stmt)
                }
            }
            nc_sb_free(&ex)
            break
        }
        case .ST_DO_WHILE:
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "do\n")
            nc_em_stmt(e, st->then_stmt)
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "while (")
            nc_em_expr(e, &e->out, st->expr, nil)
            nc_sb_append(&e->out, ");\n")
            break
        case .ST_FOR_C: {
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "for (")
            if (st->init_stmt != nil) {
                nc_em_type(e, &e->out, st->init_stmt->var_type,
                           st->init_stmt->name)
                if (st->init_stmt->init_expr != nil) {
                    nc_sb_append(&e->out, " = ")
                    nc_em_expr(e, &e->out, st->init_stmt->init_expr,
                               st->init_stmt->var_type)
                }
            } else if (st->init_expr != nil) {
                nc_em_expr(e, &e->out, st->init_expr, nil)
            }
            nc_sb_append(&e->out, "; ")
            if (st->cond_expr != nil) nc_em_expr(e, &e->out, st->cond_expr, nil)
            nc_sb_append(&e->out, "; ")
            if (st->step_expr != nil) nc_em_expr(e, &e->out, st->step_expr, nil)
            nc_sb_append(&e->out, ")\n")
            if (st->then_stmt != nil && st->then_stmt->kind == .ST_BLOCK) {
                nc_em_block(e, st->then_stmt, true, st->msg)
            } else {
                nc_em_stmt(e, st->then_stmt)
            }
            if (st->msg != nil) {
                nc_sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg)
            }
            break
        }
        case .ST_FOR_RANGE: {
            const char *hi = nc_em_tmp(e, "hi")
            const char *lv = st->name
            if (nc_is_discard_name(st->name)) lv = nc_em_tmp(e, "u")
            nc_em_indent(e, &e->out)
            nc_em_type(e, &e->out, st->var_type, hi)
            nc_sb_append(&e->out, " = ")
            nc_em_expr(e, &e->out, st->cond_expr, st->var_type)
            nc_sb_append(&e->out, ";\n")
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "for (")
            nc_em_type(e, &e->out, st->var_type, lv)
            nc_sb_append(&e->out, " = ")
            nc_em_expr(e, &e->out, st->init_expr, st->var_type)
            const char *cmp = st->is_inclusive ? "<=" : "<"
            nc_sb_printf(&e->out, "; %s %s %s; ++%s)\n", lv, cmp, hi, lv)
            if (st->then_stmt != nil && st->then_stmt->kind == .ST_BLOCK) {
                nc_em_block(e, st->then_stmt, true, st->msg)
            } else {
                nc_em_stmt(e, st->then_stmt)
            }
            if (st->msg != nil) {
                nc_sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg)
            }
            break
        }
        case .ST_FOR_SLICE: {
            if (st->expr->ty != nil && st->expr->ty->kind == .TY_MAP) {
                nc_em_map_for(e, st)
                break
            }
            bool disc_idx = (st->name2 != nil && nc_is_discard_name(st->name))
            bool disc_val = false
            if (st->name2 != nil) disc_val = nc_is_discard_name(st->name2)
            else disc_val = nc_is_discard_name(st->name)
            const char *idx = nil
            if (st->name2 != nil && !disc_idx) idx = st->name
            else idx = nc_em_tmp(e, "idx")
            const char *val = nil
            if (disc_val) val = nc_em_tmp(e, "u")
            else if (st->name2 != nil) val = st->name2
            else val = st->name
            const AstType *vty = st->var_type
            if (st->name2 != nil) vty = st->var_type2
            bool is_arr = (st->expr->ty != nil &&
                           st->expr->ty->kind == .TY_ARRAY)
            bool own_str_col = (!is_arr && e->usage->rt_str_own &&
                                st->expr->ty != nil &&
                                st->expr->ty->kind == .TY_STR &&
                                nc_em_is_str_rvalue(st->expr))
            const char *col = is_arr ? nil : nc_em_tmp(e, "col")
            if (!is_arr) {
                StrBuf cex
                nc_sb_init(&cex)
                nc_em_expr(e, &cex, st->expr, nil)
                nc_em_flush_pre(e)
                nc_em_indent(e, &e->out)
                nc_em_type(e, &e->out, st->expr->ty, col)
                nc_sb_printf(&e->out, " = %s;\n", nc_sb_cstr(&cex))
                nc_sb_free(&cex)
                nc_em_flush_post(e)
            }
            nc_em_indent(e, &e->out)
            nc_sb_printf(&e->out, "for (size_t %s = 0; %s < ", idx, idx)
            if (is_arr) {
                nc_sb_append(&e->out, "sizeof(")
                nc_em_expr(e, &e->out, st->expr, nil)
                nc_sb_append(&e->out, ") / sizeof((")
                nc_em_expr(e, &e->out, st->expr, nil)
                nc_sb_append(&e->out, ")[0])")
            } else {
                nc_sb_printf(&e->out, "%s.len", col)
            }
            nc_sb_printf(&e->out, "; ++%s) {\n", idx)
            e->indent++
            nc_em_indent(e, &e->out)
            nc_em_type(e, &e->out, vty, val)
            nc_sb_append(&e->out, " = ")
            if (vty != nil && vty->kind == .TY_PTR) nc_sb_append_c(&e->out, '&')
            if (is_arr) {
                nc_em_expr(e, &e->out, st->expr, nil)
            } else {
                nc_sb_printf(&e->out, "%s.ptr", col)
            }
            nc_sb_printf(&e->out, "[%s];\n", idx)
            if (disc_val) {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "(void)%s;\n", val)
            }
            if (st->then_stmt != nil && st->then_stmt->kind == .ST_BLOCK) {
                nc_em_block(e, st->then_stmt, true, st->msg)
            } else {
                nc_em_stmt(e, st->then_stmt)
            }
            e->indent--
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "}\n")
            if (st->msg != nil) {
                nc_sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg)
            }
            if (own_str_col) {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "nc_str_drop(&%s);\n", col)
            }
            break
        }
        default:
            break
    }
}
