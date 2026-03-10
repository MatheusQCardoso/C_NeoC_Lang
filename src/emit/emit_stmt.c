#include "emit/emit.h"

#include <string.h>

static void push_defer(Emitter *e, AstStmt *st)
{
    DeferScope *sc = e->defer_top;
    if (!sc) return;
    if (sc->count == sc->cap) {
        size_t nc = sc->cap ? sc->cap * 2u : 4u;
        AstStmt **ni = (AstStmt **)arena_alloc(
            e->arena, nc * sizeof(AstStmt *));
        if (sc->count > 0u) {
            memcpy(ni, sc->items, sc->count * sizeof(AstStmt *));
        }
        sc->items = ni;
        sc->cap = nc;
    }
    sc->items[sc->count++] = st;
}

void em_stmt_into(Emitter *e, StrBuf *dst, const AstStmt *st)
{
    StrBuf saved_pre = e->pre;
    sb_init(&e->pre);
    if (dst == &e->out) {
        em_stmt(e, st);
        sb_free(&e->pre);
        e->pre = saved_pre;
        return;
    }
    StrBuf saved_out = e->out;
    e->out = *dst;
    em_stmt(e, st);
    sb_free(&e->pre);
    *dst = e->out;
    e->out = saved_out;
    e->pre = saved_pre;
}

void em_defers_into(Emitter *e, StrBuf *dst, bool stop_at_loop,
                    const char *label)
{
    for (DeferScope *sc = e->defer_top; sc; sc = sc->parent) {
        for (size_t i = sc->count; i > 0u; --i) {
            const AstStmt *ds = sc->items[i - 1u];
            if (e->skip_defer_map && ds->kind == ST_EXPR && ds->expr &&
                ds->expr->kind == EX_CALL && ds->expr->arg_count == 1u &&
                ds->expr->args[0]->kind == EX_UNARY &&
                ds->expr->args[0]->op == TOK_AMP &&
                ds->expr->args[0]->a &&
                ds->expr->args[0]->a->kind == EX_IDENT &&
                strcmp(ds->expr->args[0]->a->text, e->skip_defer_map) == 0) {
                continue;
            }
            em_stmt_into(e, dst, ds);
        }
        if (stop_at_loop && sc->is_loop) {
            if (!label || (sc->label && strcmp(sc->label, label) == 0)) {
                break;
            }
        }
    }
}

void em_defers(Emitter *e, bool stop_at_loop, const char *label)
{
    em_defers_into(e, &e->out, stop_at_loop, label);
}

static void flush_pre(Emitter *e)
{
    if (e->pre.len > 0u) {
        sb_append_n(&e->out, sb_cstr(&e->pre), e->pre.len);
        sb_clear(&e->pre);
    }
}

static void emit_block(Emitter *e, const AstStmt *st, bool is_loop,
                       const char *label)
{
    DeferScope sc;
    memset(&sc, 0, sizeof(sc));
    sc.is_loop = is_loop;
    sc.label = label;
    sc.parent = e->defer_top;
    e->defer_top = &sc;

    em_indent(e, &e->out);
    sb_append(&e->out, "{\n");
    e->indent++;
    for (size_t i = 0; i < st->stmt_count; ++i) {
        em_stmt(e, st->stmts[i]);
    }
    for (size_t i = sc.count; i > 0u; --i) {
        em_stmt(e, sc.items[i - 1u]);
    }
    e->indent--;
    em_indent(e, &e->out);
    sb_append(&e->out, "}\n");
    e->defer_top = sc.parent;
}

void em_stmt(Emitter *e, const AstStmt *st)
{
    if (!st) return;
    em_line(e, st->loc);

    switch (st->kind) {
        case ST_EMPTY:
            em_indent(e, &e->out);
            sb_append(&e->out, ";\n");
            break;
        case ST_BLOCK:
            emit_block(e, st, false, NULL);
            break;
        case ST_DEFER:
            push_defer(e, st->then_stmt);
            break;
        case ST_VAR: {
            StrBuf ex;
            sb_init(&ex);
            if (st->init_expr) {
                em_arg_maybe_slice(e, &ex, st->init_expr, st->var_type);
            }
            flush_pre(e);
            if (st->init_expr && st->init_expr->ty &&
                st->init_expr->ty->kind == TY_RESULT &&
                (!st->var_type || st->var_type->kind != TY_RESULT) &&
                st->init_expr->kind != EX_CATCH) {
                const char *rt = em_tmp(e, "vr");
                em_indent(e, &e->out);
                em_type(e, &e->out, st->init_expr->ty, rt);
                sb_printf(&e->out, " = %s;\n", sb_cstr(&ex));
                em_indent(e, &e->out);
                sb_printf(&e->out,
                          "if (%s.err != NULL) nc_trap_err(%s.err, "
                          "\"%s\", %u);\n",
                          rt, rt, e->cur_file_path ? e->cur_file_path : "",
                          st->loc.line);
                em_indent(e, &e->out);
                if (st->is_static) sb_append(&e->out, "static ");
                em_type(e, &e->out, st->var_type, st->name);
                sb_printf(&e->out, " = %s.val;\n", rt);
                sb_free(&ex);
                break;
            }
            em_indent(e, &e->out);
            if (st->is_static) sb_append(&e->out, "static ");
            em_type(e, &e->out, st->var_type, st->name);
            if (!st->is_uninit) {
                sb_append(&e->out, " = ");
                if (st->is_map_clone) {
                    const char *mn = em_map_name(e, st->var_type);
                    sb_printf(&e->out, "%s_clone(&", mn);
                    sb_append_n(&e->out, sb_cstr(&ex), ex.len);
                    sb_append_c(&e->out, ')');
                } else if (st->init_expr) {
                    sb_append_n(&e->out, sb_cstr(&ex), ex.len);
                } else {
                    em_zero_init(e, &e->out, st->var_type);
                }
            }
            sb_append(&e->out, ";\n");
            if (st->is_map_local && e->defer_top) {
                const char *mn = em_map_name(e, st->var_type);
                AstExpr *fn = (AstExpr *)arena_alloc_zero(
                    e->arena, sizeof(AstExpr));
                fn->kind = EX_IDENT;
                StrBuf fnb;
                sb_init(&fnb);
                sb_printf(&fnb, "%s_free", mn);
                fn->text = arena_strdup(e->arena, sb_cstr(&fnb), fnb.len);
                fn->text_len = fnb.len;
                sb_free(&fnb);
                AstExpr *id = (AstExpr *)arena_alloc_zero(
                    e->arena, sizeof(AstExpr));
                id->kind = EX_IDENT;
                id->text = st->name;
                id->text_len = strlen(st->name);
                AstExpr *addr = (AstExpr *)arena_alloc_zero(
                    e->arena, sizeof(AstExpr));
                addr->kind = EX_UNARY;
                addr->op = TOK_AMP;
                addr->a = id;
                AstExpr *call = (AstExpr *)arena_alloc_zero(
                    e->arena, sizeof(AstExpr));
                call->kind = EX_CALL;
                call->a = fn;
                call->args = (AstExpr **)arena_alloc(
                    e->arena, sizeof(AstExpr *));
                call->args[0] = addr;
                call->arg_count = 1u;
                AstStmt *ds = (AstStmt *)arena_alloc_zero(
                    e->arena, sizeof(AstStmt));
                ds->kind = ST_EXPR;
                ds->expr = call;
                push_defer(e, ds);
            }
            sb_free(&ex);
            break;
        }
        case ST_EXPR: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            flush_pre(e);
            if (st->is_unhandled_res && st->expr->ty &&
                st->expr->ty->kind == TY_RESULT) {
                const char *rt = em_tmp(e, "ur");
                em_indent(e, &e->out);
                em_type(e, &e->out, st->expr->ty, rt);
                sb_printf(&e->out, " = %s;\n", sb_cstr(&ex));
                em_indent(e, &e->out);
                sb_printf(&e->out,
                          "if (%s.err != NULL) nc_trap_err(%s.err, "
                          "\"%s\", %u);\n",
                          rt, rt, e->cur_file_path ? e->cur_file_path : "",
                          st->loc.line);
            } else {
                em_indent(e, &e->out);
                sb_printf(&e->out, "%s;\n", sb_cstr(&ex));
            }
            sb_free(&ex);
            break;
        }
        case ST_IF: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            flush_pre(e);
            em_indent(e, &e->out);
            const char *cs = sb_cstr(&ex);
            if (st->expr && st->expr->kind == EX_BINARY &&
                (st->expr->op == TOK_EQEQ || st->expr->op == TOK_BANGEQ) &&
                ex.len >= 2u && cs[0] == '(' && cs[ex.len - 1u] == ')') {
                sb_printf(&e->out, "if %s\n", cs);
            } else {
                sb_printf(&e->out, "if (%s)\n", cs);
            }
            sb_free(&ex);
            em_stmt(e, st->then_stmt);
            if (st->else_stmt) {
                em_indent(e, &e->out);
                sb_append(&e->out, "else\n");
                em_stmt(e, st->else_stmt);
            }
            break;
        }
        case ST_GUARD: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            flush_pre(e);
            em_indent(e, &e->out);
            sb_printf(&e->out, "if (!(%s))\n", sb_cstr(&ex));
            sb_free(&ex);
            em_stmt(e, st->else_stmt);
            break;
        }
        case ST_RETURN: {
            bool is_res = (e->cur_fn && e->cur_fn->ty &&
                           e->cur_fn->ty->kind == TY_RESULT);
            if (st->expr) {
                StrBuf ex;
                sb_init(&ex);
                em_expr(e, &ex, st->expr,
                        is_res ? e->cur_fn->ty->base
                               : (e->cur_fn ? e->cur_fn->ty : NULL));
                flush_pre(e);
                const char *ret_t = em_tmp(e, "ret");
                em_indent(e, &e->out);
                if (is_res) {
                    const char *rn = em_res_name(e, e->cur_fn->ty->base);
                    sb_printf(&e->out, "%s %s = { .err = NULL, .val = %s };\n",
                              rn, ret_t, sb_cstr(&ex));
                } else {
                    em_type(e, &e->out, e->cur_fn->ty, ret_t);
                    sb_printf(&e->out, " = %s;\n", sb_cstr(&ex));
                }
                sb_free(&ex);
                const char *prev_skip = e->skip_defer_map;
                if (st->expr->kind == EX_IDENT && st->expr->ty &&
                    st->expr->ty->kind == TY_MAP) {
                    e->skip_defer_map = st->expr->text;
                }
                em_defers(e, false, NULL);
                e->skip_defer_map = prev_skip;
                em_indent(e, &e->out);
                sb_printf(&e->out, "return %s;\n", ret_t);
            } else {
                em_defers(e, false, NULL);
                em_indent(e, &e->out);
                if (is_res) {
                    sb_printf(&e->out, "return (%s){ .err = NULL };\n",
                              em_res_name(e, e->cur_fn->ty->base));
                } else {
                    sb_append(&e->out, "return;\n");
                }
            }
            break;
        }
        case ST_FAIL: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            flush_pre(e);
            em_defers(e, false, NULL);
            em_indent(e, &e->out);
            sb_printf(&e->out, "return (%s){ .err = %s };\n",
                      em_res_name(e, e->cur_fn->ty->base), sb_cstr(&ex));
            sb_free(&ex);
            break;
        }
        case ST_BREAK:
            em_defers(e, true, st->name);
            em_indent(e, &e->out);
            if (st->name) sb_printf(&e->out, "goto __nc_brk_%s;\n", st->name);
            else sb_append(&e->out, "break;\n");
            break;
        case ST_CONTINUE:
            em_defers(e, true, st->name);
            em_indent(e, &e->out);
            if (st->name) sb_printf(&e->out, "goto __nc_cnt_%s;\n", st->name);
            else sb_append(&e->out, "continue;\n");
            break;
        case ST_GOTO:
            em_indent(e, &e->out);
            sb_printf(&e->out, "goto %s;\n", st->name);
            break;
        case ST_LABEL:
            sb_printf(&e->out, "%s:\n", st->name);
            em_stmt(e, st->then_stmt);
            break;
        case ST_WHILE: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            flush_pre(e);
            em_indent(e, &e->out);
            sb_printf(&e->out, "while (%s)\n", sb_cstr(&ex));
            sb_free(&ex);
            if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                emit_block(e, st->then_stmt, true, NULL);
            } else {
                em_stmt(e, st->then_stmt);
            }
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
                emit_block(e, st->then_stmt, true, st->msg);
            } else {
                em_stmt(e, st->then_stmt);
            }
            if (st->msg) sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg);
            break;
        }
        case ST_FOR_RANGE: {
            const char *hi = em_tmp(e, "hi");
            em_indent(e, &e->out);
            em_type(e, &e->out, st->var_type, hi);
            sb_append(&e->out, " = ");
            em_expr(e, &e->out, st->cond_expr, st->var_type);
            sb_append(&e->out, ";\n");
            em_indent(e, &e->out);
            sb_append(&e->out, "for (");
            em_type(e, &e->out, st->var_type, st->name);
            sb_append(&e->out, " = ");
            em_expr(e, &e->out, st->init_expr, st->var_type);
            sb_printf(&e->out, "; %s %s %s; ++%s)\n",
                      st->name, st->is_inclusive ? "<=" : "<", hi, st->name);
            if (st->then_stmt && st->then_stmt->kind == ST_BLOCK) {
                emit_block(e, st->then_stmt, true, st->msg);
            } else {
                em_stmt(e, st->then_stmt);
            }
            if (st->msg) sb_printf(&e->out, "__nc_brk_%s: ;\n", st->msg);
            break;
        }
        case ST_FOR_SLICE: {
            if (st->expr->ty && st->expr->ty->kind == TY_MAP) {
                const AstType *mt = st->expr->ty;
                const char *mn = em_map_name(e, mt);
                const char *cap_t = em_tmp(e, "mc");
                const char *st_t = em_tmp(e, "ms");
                const char *ks_t = em_tmp(e, "mk");
                const char *vs_t = em_tmp(e, "mv");
                const char *ix = em_tmp(e, "mi");
                em_indent(e, &e->out);
                sb_printf(&e->out, "size_t %s = %s_cap(&", cap_t, mn);
                em_expr(e, &e->out, st->expr, NULL);
                sb_append(&e->out, ");\n");
                em_indent(e, &e->out);
                sb_printf(&e->out, "uint8_t *%s = %s_st(&", st_t, mn);
                em_expr(e, &e->out, st->expr, NULL);
                sb_append(&e->out, ");\n");
                em_indent(e, &e->out);
                em_type_plain(e, &e->out, mt->base);
                sb_printf(&e->out, " *%s = %s_ks(&", ks_t, mn);
                em_expr(e, &e->out, st->expr, NULL);
                sb_append(&e->out, ");\n");
                em_indent(e, &e->out);
                em_type_plain(e, &e->out, mt->val_ty);
                sb_printf(&e->out, " *%s = %s_vs(&", vs_t, mn);
                em_expr(e, &e->out, st->expr, NULL);
                sb_append(&e->out, ");\n");
                em_indent(e, &e->out);
                sb_printf(&e->out, "for (size_t %s = 0; %s < %s; ++%s) {\n",
                          ix, ix, cap_t, ix);
                e->indent++;
                em_indent(e, &e->out);
                sb_printf(&e->out, "if (%s[%s] != 1) continue;\n", st_t, ix);
                em_indent(e, &e->out);
                em_type(e, &e->out, st->var_type, st->name);
                sb_printf(&e->out, " = %s[%s];\n", ks_t, ix);
                if (st->name2) {
                    em_indent(e, &e->out);
                    em_type(e, &e->out, st->var_type2, st->name2);
                    sb_printf(&e->out, " = %s%s[%s];\n",
                              (st->var_type2 && st->var_type2->kind == TY_PTR)
                                  ? "&" : "",
                              vs_t, ix);
                }
                em_stmt(e, st->then_stmt);
                e->indent--;
                em_indent(e, &e->out);
                sb_append(&e->out, "}\n");
                break;
            }
            const char *idx = st->name2 ? st->name : em_tmp(e, "idx");
            const char *val = st->name2 ? st->name2 : st->name;
            const AstType *vty = st->name2 ? st->var_type2 : st->var_type;
            bool is_arr = (st->expr->ty && st->expr->ty->kind == TY_ARRAY);
            const char *col = is_arr ? NULL : em_tmp(e, "col");
            if (!is_arr) {
                StrBuf cex;
                sb_init(&cex);
                em_expr(e, &cex, st->expr, NULL);
                flush_pre(e);
                em_indent(e, &e->out);
                em_type(e, &e->out, st->expr->ty, col);
                sb_printf(&e->out, " = %s;\n", sb_cstr(&cex));
                sb_free(&cex);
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
            em_stmt(e, st->then_stmt);
            e->indent--;
            em_indent(e, &e->out);
            sb_append(&e->out, "}\n");
            break;
        }
        case ST_SWITCH_C:
            em_indent(e, &e->out);
            sb_append(&e->out, "switch (");
            em_expr(e, &e->out, st->expr, NULL);
            sb_append(&e->out, ") {\n");
            e->indent++;
            for (size_t i = 0; i < st->case_count; ++i) {
                const CaseItem *ci = &st->cases[i];
                em_indent(e, &e->out);
                if (ci->is_default) sb_append(&e->out, "default:\n");
                else {
                    sb_append(&e->out, "case ");
                    em_expr(e, &e->out, ci->val, NULL);
                    sb_append(&e->out, ":\n");
                }
                e->indent++;
                for (size_t j = 0; j < ci->stmt_count; ++j) {
                    em_stmt(e, ci->stmts[j]);
                }
                e->indent--;
            }
            e->indent--;
            em_indent(e, &e->out);
            sb_append(&e->out, "}\n");
            break;
        case ST_SWITCH_PAT: {
            const char *sw = em_tmp(e, "sp");
            em_indent(e, &e->out);
            em_type(e, &e->out, st->expr->ty, sw);
            sb_append(&e->out, " = ");
            em_expr(e, &e->out, st->expr, NULL);
            sb_append(&e->out, ";\n");
            AstDecl *tu = s_resolve_type_decl(e->sema, st->expr->ty);
            bool is_tu = (tu && tu->kind == DK_TAGGED_UNION);
            for (size_t i = 0; i < st->arm_count; ++i) {
                const SwitchArm *arm = &st->arms[i];
                em_indent(e, &e->out);
                if (i > 0u) sb_append(&e->out, "else ");
                if (arm->is_default) {
                    sb_append(&e->out, "\n");
                } else {
                    sb_append(&e->out, "if (");
                    for (size_t j = 0; j < arm->pat_count; ++j) {
                        const SwitchArmPat *pt = &arm->pats[j];
                        if (j > 0u) sb_append(&e->out, " || ");
                        if (is_tu && pt->lo && pt->lo->kind == EX_ENUM_LIT) {
                            sb_printf(&e->out, "%s.tag == %s__Tag_%s",
                                      sw, tu->name, pt->lo->text);
                        } else if (pt->is_range && pt->is_open_low) {
                            sb_printf(&e->out, "(%s < ", sw);
                            em_expr(e, &e->out, pt->hi, st->expr->ty);
                            sb_append_c(&e->out, ')');
                        } else if (pt->is_range) {
                            sb_printf(&e->out, "(%s >= ", sw);
                            em_expr(e, &e->out, pt->lo, st->expr->ty);
                            sb_printf(&e->out, " && %s %s ", sw,
                                      pt->is_inclusive ? "<=" : "<");
                            em_expr(e, &e->out, pt->hi, st->expr->ty);
                            sb_append_c(&e->out, ')');
                        } else {
                            sb_printf(&e->out, "%s == ", sw);
                            em_expr(e, &e->out, pt->lo, st->expr->ty);
                        }
                    }
                    sb_append(&e->out, ")\n");
                }
                if (is_tu && arm->pat_count == 1u &&
                    arm->pats[0].bind_name && arm->pats[0].lo &&
                    arm->pats[0].lo->kind == EX_ENUM_LIT) {
                    em_indent(e, &e->out);
                    sb_append(&e->out, "{\n");
                    e->indent++;
                    em_indent(e, &e->out);
                    em_type(e, &e->out, arm->pats[0].bind_type,
                            arm->pats[0].bind_name);
                    sb_printf(&e->out, " = %s.data.%s;\n", sw,
                              arm->pats[0].lo->text);
                    em_stmt(e, arm->body_stmt);
                    e->indent--;
                    em_indent(e, &e->out);
                    sb_append(&e->out, "}\n");
                } else {
                    em_stmt(e, arm->body_stmt);
                }
            }
            break;
        }
        case ST_STATIC_ASSERT:
            em_indent(e, &e->out);
            sb_append(&e->out, "_Static_assert(");
            em_expr(e, &e->out, st->expr, NULL);
            sb_printf(&e->out, ", \"%s\");\n", st->msg ? st->msg : "assertion");
            break;
    }
}
