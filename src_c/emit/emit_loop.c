#include "emit/emit.h"

#include <string.h>

static bool is_discard_name(const char *name)
{
    return name && name[0] == '_' && name[1] == '\0';
}

void em_loop_stmt(Emitter *e, const AstStmt *st)
{
    switch (st->kind) {
        case ST_WHILE: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            if (e->pre.len > 0u || e->post.len > 0u) {
                const char *wc = em_tmp(e, "wc");
                em_indent(e, &e->out);
                sb_append(&e->out, "for (;;) {\n");
                e->indent++;
                em_flush_pre(e);
                em_indent(e, &e->out);
                sb_printf(&e->out, "int %s = (%s) != 0;\n", wc, sb_cstr(&ex));
                em_flush_post(e);
                em_indent(e, &e->out);
                sb_printf(&e->out, "if (!%s) break;\n", wc);
                if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                    em_block(e, st->then_stmt, true, NULL);
                } else {
                    em_stmt(e, st->then_stmt);
                }
                e->indent--;
                em_indent(e, &e->out);
                sb_append(&e->out, "}\n");
            } else {
                em_indent(e, &e->out);
                sb_printf(&e->out, "while (%s)\n", sb_cstr(&ex));
                if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                    em_block(e, st->then_stmt, true, NULL);
                } else {
                    em_stmt(e, st->then_stmt);
                }
            }
            sb_free(&ex);
            break;
        }
        case ST_DO_WHILE:
            em_indent(e, &e->out);
            sb_append(&e->out, "do\n");
            em_stmt(e, st->then_stmt);
            em_indent(e, &e->out);
            sb_append(&e->out, "while (");
            em_expr(e, &e->out, st->expr, NULL);
            sb_append(&e->out, ");\n");
            break;
        case ST_FOR_C: {
            em_indent(e, &e->out);
            sb_append(&e->out, "for (");
            if (st->init_stmt) {
                em_type(e, &e->out, st->init_stmt->var_type,
                        st->init_stmt->name);
                if (st->init_stmt->init_expr) {
                    sb_append(&e->out, " = ");
                    em_expr(e, &e->out, st->init_stmt->init_expr,
                            st->init_stmt->var_type);
                }
            } else if (st->init_expr) {
                em_expr(e, &e->out, st->init_expr, NULL);
            }
            sb_append(&e->out, "; ");
            if (st->cond_expr) em_expr(e, &e->out, st->cond_expr, NULL);
            sb_append(&e->out, "; ");
            if (st->step_expr) em_expr(e, &e->out, st->step_expr, NULL);
            sb_append(&e->out, ")\n");
            if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                em_block(e, st->then_stmt, true, st->msg);
            } else {
                em_stmt(e, st->then_stmt);
            }
            if (st->msg) sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg);
            break;
        }
        case ST_FOR_RANGE: {
            const char *hi = em_tmp(e, "hi");
            const char *lv = is_discard_name(st->name)
                                 ? em_tmp(e, "u")
                                 : st->name;
            em_indent(e, &e->out);
            em_type(e, &e->out, st->var_type, hi);
            sb_append(&e->out, " = ");
            em_expr(e, &e->out, st->cond_expr, st->var_type);
            sb_append(&e->out, ";\n");
            em_indent(e, &e->out);
            sb_append(&e->out, "for (");
            em_type(e, &e->out, st->var_type, lv);
            sb_append(&e->out, " = ");
            em_expr(e, &e->out, st->init_expr, st->var_type);
            sb_printf(&e->out, "; %s %s %s; ++%s)\n",
                      lv, st->is_inclusive ? "<=" : "<", hi, lv);
            if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                em_block(e, st->then_stmt, true, st->msg);
            } else {
                em_stmt(e, st->then_stmt);
            }
            if (st->msg) sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg);
            break;
        }
        case ST_FOR_SLICE: {
            if (st->expr->ty && st->expr->ty->kind == TY_MAP) {
                em_map_for(e, st);
                break;
            }
            bool disc_idx = st->name2 && is_discard_name(st->name);
            bool disc_val = st->name2 ? is_discard_name(st->name2)
                                      : is_discard_name(st->name);
            const char *idx = (st->name2 && !disc_idx)
                                  ? st->name
                                  : em_tmp(e, "idx");
            const char *val = disc_val
                                  ? em_tmp(e, "u")
                                  : (st->name2 ? st->name2 : st->name);
            const AstType *vty = st->name2 ? st->var_type2 : st->var_type;
            bool is_arr = (st->expr->ty && st->expr->ty->kind == TY_ARRAY);
            bool own_str_col = (!is_arr && e->usage->rt_str_own &&
                                st->expr->ty && st->expr->ty->kind == TY_STR &&
                                em_is_str_rvalue(st->expr));
            const char *col = is_arr ? NULL : em_tmp(e, "col");
            if (!is_arr) {
                StrBuf cex;
                sb_init(&cex);
                em_expr(e, &cex, st->expr, NULL);
                em_flush_pre(e);
                em_indent(e, &e->out);
                em_type(e, &e->out, st->expr->ty, col);
                sb_printf(&e->out, " = %s;\n", sb_cstr(&cex));
                sb_free(&cex);
                em_flush_post(e);
            }
            em_indent(e, &e->out);
            sb_printf(&e->out, "for (size_t %s = 0; %s < ", idx, idx);
            if (is_arr) {
                sb_append(&e->out, "sizeof(");
                em_expr(e, &e->out, st->expr, NULL);
                sb_append(&e->out, ") / sizeof((");
                em_expr(e, &e->out, st->expr, NULL);
                sb_append(&e->out, ")[0])");
            } else {
                sb_printf(&e->out, "%s.len", col);
            }
            sb_printf(&e->out, "; ++%s) {\n", idx);
            e->indent++;
            em_indent(e, &e->out);
            em_type(e, &e->out, vty, val);
            sb_append(&e->out, " = ");
            if (vty && vty->kind == TY_PTR) sb_append_c(&e->out, '&');
            if (is_arr) {
                em_expr(e, &e->out, st->expr, NULL);
            } else {
                sb_printf(&e->out, "%s.ptr", col);
            }
            sb_printf(&e->out, "[%s];\n", idx);
            if (disc_val) {
                em_indent(e, &e->out);
                sb_printf(&e->out, "(void)%s;\n", val);
            }
            if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                em_block(e, st->then_stmt, true, st->msg);
            } else {
                em_stmt(e, st->then_stmt);
            }
            e->indent--;
            em_indent(e, &e->out);
            sb_append(&e->out, "}\n");
            if (st->msg) sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg);
            if (own_str_col) {
                em_indent(e, &e->out);
                sb_printf(&e->out, "nc_str_drop(&%s);\n", col);
            }
            break;
        }
        default:
            break;
    }
}
