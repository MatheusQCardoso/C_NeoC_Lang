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
    if (dst == &e->out) {
        em_stmt(e, st);
        return;
    }
    if (dst == &e->pre) {
        StrBuf saved_out = e->out;
        StrBuf saved_post = e->post;
        e->out = *dst;
        sb_init(&e->pre);
        sb_init(&e->post);
        em_stmt(e, st);
        sb_free(&e->post);
        sb_free(&e->pre);
        *dst = e->out;
        e->out = saved_out;
        e->post = saved_post;
        return;
    }
    StrBuf saved_pre = e->pre;
    StrBuf saved_post = e->post;
    StrBuf saved_out = e->out;
    sb_init(&e->pre);
    sb_init(&e->post);
    e->out = *dst;
    em_stmt(e, st);
    sb_free(&e->post);
    sb_free(&e->pre);
    *dst = e->out;
    e->out = saved_out;
    e->pre = saved_pre;
    e->post = saved_post;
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

void em_flush_pre(Emitter *e)
{
    if (e->pre.len > 0u) {
        sb_append_n(&e->out, sb_cstr(&e->pre), e->pre.len);
        sb_clear(&e->pre);
    }
}

void em_flush_post(Emitter *e)
{
    if (e->post.len > 0u) {
        sb_append_n(&e->out, sb_cstr(&e->post), e->post.len);
        sb_clear(&e->post);
    }
}

static void emit_braced_stmt(Emitter *e, const AstStmt *st)
{
    if (!st || st->kind == ST_BLOCK) {
        em_stmt(e, st);
        return;
    }
    em_indent(e, &e->out);
    sb_append(&e->out, "{\n");
    e->indent++;
    em_stmt(e, st);
    e->indent--;
    em_indent(e, &e->out);
    sb_append(&e->out, "}\n");
}

void em_block(Emitter *e, const AstStmt *st, bool is_loop, const char *label)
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
    if (!sc.parent && e->cur_fn && e->cur_fn->kind == DK_FUNC) {
        for (size_t k = 0; k < e->cur_fn->param_count; ++k) {
            const char *pn = e->cur_fn->params[k].name;
            if (pn && pn[0] == '_' && pn[1] == '\0') {
                em_indent(e, &e->out);
                sb_printf(&e->out, "(void)__nc_up_%zu;\n", k);
            }
        }
    }
    for (size_t i = 0; i < st->stmt_count; ++i) {
        em_stmt(e, st->stmts[i]);
    }
    for (size_t i = sc.count; i > 0u; --i) {
        em_stmt(e, sc.items[i - 1u]);
    }
    if (is_loop && label) {
        em_indent(e, &e->out);
        sb_printf(&e->out, "__nc_cnt_%s: ;\n", label);
    }
    e->indent--;
    if (!e->defer_top->parent && e->cur_fn && e->cur_fn->ty &&
        e->cur_fn->ty->kind == TY_RESULT && e->cur_fn->ty->base &&
        e->cur_fn->ty->base->kind == TY_VOID) {
        sb_printf(&e->out, "    return (%s){ .err = NULL };\n",
                  em_res_name(e, e->cur_fn->ty->base));
    }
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
            em_block(e, st, false, NULL);
            break;
        case ST_DEFER:
            push_defer(e, st->then_stmt);
            break;
        case ST_VAR: {
            bool disc = (st->name && st->name[0] == '_' &&
                         st->name[1] == '\0');
            const char *vname = disc ? em_tmp(e, "u") : st->name;
            StrBuf ex;
            sb_init(&ex);
            if (st->init_expr) {
                if (st->var_type && st->var_type->kind == TY_STR) {
                    em_expr(e, &ex, st->init_expr, st->var_type);
                } else {
                    em_arg_maybe_slice(e, &ex, st->init_expr, st->var_type);
                }
            }
            em_flush_pre(e);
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
                em_type(e, &e->out, st->var_type, vname);
                sb_printf(&e->out, " = %s.val;\n", rt);
                if (disc) {
                    em_indent(e, &e->out);
                    sb_printf(&e->out, "(void)%s;\n", vname);
                }
                sb_free(&ex);
                break;
            }
            em_indent(e, &e->out);
            if (st->is_static) sb_append(&e->out, "static ");
            em_type(e, &e->out, st->var_type, vname);
            if (!st->is_uninit) {
                sb_append(&e->out, " = ");
                if (st->is_map_clone) {
                    const char *mn = em_map_name(e, st->var_type);
                    sb_printf(&e->out, "%s_clone(&", mn);
                    sb_append_n(&e->out, sb_cstr(&ex), ex.len);
                    sb_append_c(&e->out, ')');
                } else if (st->is_str_clone && e->usage->rt_str_own) {
                    sb_append(&e->out, "nc_str_clone(");
                    sb_append_n(&e->out, sb_cstr(&ex), ex.len);
                    sb_append_c(&e->out, ')');
                } else if (st->init_expr) {
                    sb_append_n(&e->out, sb_cstr(&ex), ex.len);
                } else {
                    em_zero_init(e, &e->out, st->var_type);
                }
            }
            sb_append(&e->out, ";\n");
            em_flush_post(e);
            if (disc) {
                em_indent(e, &e->out);
                sb_printf(&e->out, "(void)%s;\n", vname);
            }
            if ((st->is_map_local ||
                 (st->is_str_local && e->usage->rt_str_own)) &&
                e->defer_top) {
                const char *drop_fn = NULL;
                if (st->is_map_local) {
                    const char *mn = em_map_name(e, st->var_type);
                    StrBuf fnb;
                    sb_init(&fnb);
                    sb_printf(&fnb, "%s_free", mn);
                    drop_fn = arena_strdup(e->arena, sb_cstr(&fnb), fnb.len);
                    sb_free(&fnb);
                } else {
                    bool is_c = (st->is_const ||
                                 (st->var_type && st->var_type->is_const));
                    drop_fn = is_c ? "nc_str_drop" : "nc_str_free";
                }
                AstExpr *fn = (AstExpr *)arena_alloc_zero(
                    e->arena, sizeof(AstExpr));
                fn->kind = EX_IDENT;
                fn->text = drop_fn;
                fn->text_len = strlen(drop_fn);
                AstExpr *id = (AstExpr *)arena_alloc_zero(
                    e->arena, sizeof(AstExpr));
                id->kind = EX_IDENT;
                id->text = vname;
                id->text_len = strlen(vname);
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
            em_flush_pre(e);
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
            } else if (st->expr && st->expr->kind == EX_CATCH &&
                       !st->expr->catch_clause.is_discard &&
                       st->expr->ty && st->expr->ty->kind != TY_VOID) {
                em_indent(e, &e->out);
                sb_printf(&e->out, "(void)(%s);\n", sb_cstr(&ex));
            } else {
                em_indent(e, &e->out);
                sb_printf(&e->out, "%s;\n", sb_cstr(&ex));
            }
            em_flush_post(e);
            sb_free(&ex);
            break;
        }
        case ST_IF: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            em_flush_pre(e);
            if (e->post.len > 0u) {
                const char *ct = em_tmp(e, "ifc");
                em_indent(e, &e->out);
                sb_printf(&e->out, "int %s = (%s) != 0;\n", ct, sb_cstr(&ex));
                em_flush_post(e);
                em_indent(e, &e->out);
                sb_printf(&e->out, "if (%s)\n", ct);
            } else {
                em_indent(e, &e->out);
                const char *cs = sb_cstr(&ex);
                if (st->expr && st->expr->kind == EX_BINARY &&
                    (st->expr->op == TOK_EQEQ || st->expr->op == TOK_BANGEQ) &&
                    ex.len >= 2u && cs[0] == '(' && cs[ex.len - 1u] == ')') {
                    sb_printf(&e->out, "if %s\n", cs);
                } else {
                    sb_printf(&e->out, "if (%s)\n", cs);
                }
            }
            sb_free(&ex);
            emit_braced_stmt(e, st->then_stmt);
            if (st->else_stmt) {
                em_indent(e, &e->out);
                sb_append(&e->out, "else\n");
                if (st->else_stmt->kind == ST_IF) em_stmt(e, st->else_stmt);
                else emit_braced_stmt(e, st->else_stmt);
            }
            break;
        }
        case ST_GUARD: {
            StrBuf ex;
            sb_init(&ex);
            em_expr(e, &ex, st->expr, NULL);
            em_flush_pre(e);
            if (e->post.len > 0u) {
                const char *ct = em_tmp(e, "grc");
                em_indent(e, &e->out);
                sb_printf(&e->out, "int %s = (%s) != 0;\n", ct, sb_cstr(&ex));
                em_flush_post(e);
                em_indent(e, &e->out);
                sb_printf(&e->out, "if (!%s)\n", ct);
            } else {
                em_indent(e, &e->out);
                sb_printf(&e->out, "if (!(%s))\n", sb_cstr(&ex));
            }
            sb_free(&ex);
            em_stmt(e, st->else_stmt);
            break;
        }
        case ST_RETURN: {
            bool is_res = (e->cur_fn && e->cur_fn->ty &&
                           e->cur_fn->ty->kind == TY_RESULT);
            if (st->expr) {
                AstType *rt_exp = is_res ? e->cur_fn->ty->base
                                         : (e->cur_fn ? e->cur_fn->ty : NULL);
                StrBuf ex;
                sb_init(&ex);
                if (e->usage->rt_str_own && rt_exp &&
                    rt_exp->kind == TY_STR && st->expr->ty &&
                    st->expr->ty->kind == TY_STR &&
                    (st->expr->kind == EX_MEMBER ||
                     st->expr->kind == EX_INDEX)) {
                    sb_append(&ex, "nc_str_clone(");
                    em_expr(e, &ex, st->expr, NULL);
                    sb_append_c(&ex, ')');
                } else if (rt_exp && rt_exp->kind == TY_STR) {
                    em_expr(e, &ex, st->expr, rt_exp);
                } else {
                    em_arg_maybe_slice(e, &ex, st->expr, rt_exp);
                }
                em_flush_pre(e);
                const char *ret_t = em_tmp(e, "ret");
                em_indent(e, &e->out);
                sb_append(&e->out, "{\n");
                e->indent++;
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
                em_flush_post(e);
                const char *prev_skip = e->skip_defer_map;
                if (st->expr->kind == EX_IDENT && st->expr->ty &&
                    (st->expr->ty->kind == TY_MAP ||
                     (st->expr->ty->kind == TY_STR &&
                      e->usage->rt_str_own))) {
                    e->skip_defer_map = st->expr->text;
                }
                em_defers(e, false, NULL);
                e->skip_defer_map = prev_skip;
                em_indent(e, &e->out);
                sb_printf(&e->out, "return %s;\n", ret_t);
                e->indent--;
                em_indent(e, &e->out);
                sb_append(&e->out, "}\n");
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
            em_flush_pre(e);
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
        case ST_WHILE:
        case ST_DO_WHILE:
        case ST_FOR_C:
        case ST_FOR_RANGE:
        case ST_FOR_SLICE:
            em_loop_stmt(e, st);
            break;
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
        case ST_PREPROC:
            sb_printf(&e->out, "%s\n", st->msg ? st->msg : "");
            break;
    }
}
