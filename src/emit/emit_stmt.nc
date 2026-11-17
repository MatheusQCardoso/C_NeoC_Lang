/* NeoC self-hosted C11 statement & defer emitter */

include "emit_types"

static void nc_push_defer_item(Emitter *e, DeferItem item) {
    DeferScope *sc = e->defer_top
    if (sc == nil) return
    if (sc->count == sc->cap) {
        usize nc = (sc->cap > 0) ? sc->cap * 2 : 4
        DeferItem *ni = (DeferItem *)nc_arena_alloc(
            e->arena, nc * sizeof(DeferItem))
        if (sc->count > 0) {
            memcpy(ni, sc->items, sc->count * sizeof(DeferItem))
        }
        sc->items = ni
        sc->cap = nc
    }
    sc->items[sc->count++] = item
}

static void nc_push_defer(Emitter *e, const AstStmt *st) {
    DeferItem it = { st, nil, nil }
    nc_push_defer_item(e, it)
}

static void nc_push_drop(Emitter *e, const char *dfn, const char *var) {
    DeferItem it = { nil, dfn, var }
    nc_push_defer_item(e, it)
}

void nc_em_stmt_into(Emitter *e, StrBuf *dst, const AstStmt *st) {
    if (dst == &e->out) {
        nc_em_stmt(e, st)
        return
    }
    if (dst == &e->pre) {
        StrBuf saved_out = e->out
        StrBuf saved_post = e->post
        e->out = *dst
        nc_sb_init(&e->pre)
        nc_sb_init(&e->post)
        nc_em_stmt(e, st)
        nc_sb_free(&e->post)
        nc_sb_free(&e->pre)
        *dst = e->out
        e->out = saved_out
        e->post = saved_post
        return
    }
    StrBuf saved_pre = e->pre
    StrBuf saved_post = e->post
    StrBuf saved_out = e->out
    nc_sb_init(&e->pre)
    nc_sb_init(&e->post)
    e->out = *dst
    nc_em_stmt(e, st)
    nc_sb_free(&e->post)
    nc_sb_free(&e->pre)
    *dst = e->out
    e->out = saved_out
    e->pre = saved_pre
    e->post = saved_post
}

static void nc_emit_defer_item(Emitter *e, StrBuf *dst, const DeferItem *it) {
    if (it->drop_fn != nil) {
        if (e->skip_defer_map != nil &&
            strcmp(it->drop_var, e->skip_defer_map) == 0) {
            return
        }
        nc_em_indent(e, dst)
        nc_sb_append(dst, it->drop_fn)
        nc_sb_append(dst, "(&")
        nc_sb_append(dst, it->drop_var)
        nc_sb_append(dst, ");\n")
    } else {
        nc_em_stmt_into(e, dst, it->stmt)
    }
}

void nc_em_defers_into(Emitter *e, StrBuf *dst, bool stop_at_loop,
                       const char *label) {
    for (DeferScope *sc = e->defer_top; sc != nil; sc = sc->parent) {
        for (usize i = sc->count; i > 0; --i) {
            nc_emit_defer_item(e, dst, &sc->items[i - 1])
        }
        if (stop_at_loop && sc->is_loop) {
            if (label == nil ||
                (sc->label != nil && strcmp(sc->label, label) == 0)) {
                break
            }
        }
    }
}

void nc_em_defers(Emitter *e, bool stop_at_loop, const char *label) {
    nc_em_defers_into(e, &e->out, stop_at_loop, label)
}

void nc_em_flush_pre(Emitter *e) {
    if (e->pre.len > 0) {
        nc_sb_append_n(&e->out, nc_sb_cstr(&e->pre), e->pre.len)
        nc_sb_clear(&e->pre)
    }
}

void nc_em_flush_post(Emitter *e) {
    if (e->post.len > 0) {
        nc_sb_append_n(&e->out, nc_sb_cstr(&e->post), e->post.len)
        nc_sb_clear(&e->post)
    }
}

static void nc_emit_braced_stmt(Emitter *e, const AstStmt *st) {
    if (st == nil || st->kind == .ST_BLOCK) {
        nc_em_stmt(e, st)
        return
    }
    nc_em_indent(e, &e->out)
    nc_sb_append(&e->out, "{\n")
    e->indent++
    nc_em_stmt(e, st)
    e->indent--
    nc_em_indent(e, &e->out)
    nc_sb_append(&e->out, "}\n")
}

void nc_em_block(Emitter *e, const AstStmt *st, bool is_loop,
                 const char *label) {
    DeferScope sc = {0}
    sc.is_loop = is_loop
    sc.label = label
    sc.parent = e->defer_top
    e->defer_top = &sc

    nc_em_indent(e, &e->out)
    nc_sb_append(&e->out, "{\n")
    e->indent++
    if (sc.parent == nil && e->cur_fn != nil && e->cur_fn->kind == .DK_FUNC) {
        for (usize k = 0; k < e->cur_fn->param_count; ++k) {
            const char *pn = e->cur_fn->params[k].name
            if (pn != nil && pn[0] == '_' && pn[1] == '\0') {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "(void)__nc_up_%zu;\n", k)
            }
        }
    }
    for (usize i = 0; i < st->stmt_count; ++i) {
        nc_em_stmt(e, st->stmts[i])
    }
    for (usize i = sc.count; i > 0; --i) {
        nc_emit_defer_item(e, &e->out, &sc.items[i - 1])
    }
    if (is_loop && label != nil) {
        nc_em_indent(e, &e->out)
        nc_sb_printf(&e->out, "__nc_cnt_%s: ;\n", label)
    }
    e->indent--
    if (e->defer_top->parent == nil && e->cur_fn != nil &&
        e->cur_fn->ty != nil && e->cur_fn->ty->kind == .TY_RESULT &&
        e->cur_fn->ty->base != nil && e->cur_fn->ty->base->kind == .TY_VOID) {
        const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
        nc_sb_printf(&e->out, "    return (%s){ .err = NULL };\n", rn)
    }
    nc_em_indent(e, &e->out)
    nc_sb_append(&e->out, "}\n")
    e->defer_top = sc.parent
}

static bool nc_has_active_defers(const Emitter *e) {
    for (const DeferScope *d = e->defer_top; d != nil; d = d->parent) {
        if (d->count > 0) return true
    }
    return false
}

void nc_em_stmt(Emitter *e, const AstStmt *st) {
    if (st == nil) return
    nc_em_line(e, st->loc)
    const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""

    switch (st->kind) {
        case .ST_EMPTY:
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, ";\n")
            break
        case .ST_BLOCK:
            nc_em_block(e, st, false, nil)
            break
        case .ST_DEFER:
            nc_push_defer(e, st->then_stmt)
            break
        case .ST_VAR: {
            bool disc = (st->name != nil && st->name[0] == '_' &&
                         st->name[1] == '\0')
            const char *vname = disc ? nc_em_tmp(e, "u") : st->name
            StrBuf ex
            nc_sb_init(&ex)
            if (st->init_expr != nil) {
                if (st->var_type != nil && st->var_type->kind == .TY_STR) {
                    nc_em_expr(e, &ex, st->init_expr, st->var_type)
                } else {
                    nc_em_arg_maybe_slice(e, &ex, st->init_expr, st->var_type)
                }
            }
            nc_em_flush_pre(e)
            if (st->init_expr != nil && st->init_expr->ty != nil &&
                st->init_expr->ty->kind == .TY_RESULT &&
                (st->var_type == nil || st->var_type->kind != .TY_RESULT) &&
                st->init_expr->kind != .EX_CATCH) {
                const char *rt = nc_em_tmp(e, "vr")
                nc_em_indent(e, &e->out)
                nc_em_type(e, &e->out, st->init_expr->ty, rt)
                nc_sb_printf(&e->out, " = %s;\n", nc_sb_cstr(&ex))
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "if (%s.err != NULL) nc_trap_err(", rt)
                nc_sb_printf(&e->out, "%s.err, \"%s\", %u);\n",
                             rt, fp, st->loc.line)
                nc_em_indent(e, &e->out)
                if (st->is_static) nc_sb_append(&e->out, "static ")
                nc_em_type(e, &e->out, st->var_type, vname)
                nc_sb_printf(&e->out, " = %s.val;\n", rt)
                if (disc) {
                    nc_em_indent(e, &e->out)
                    nc_sb_printf(&e->out, "(void)%s;\n", vname)
                }
                nc_sb_free(&ex)
                break
            }
            nc_em_indent(e, &e->out)
            if (st->is_static) nc_sb_append(&e->out, "static ")
            nc_em_type(e, &e->out, st->var_type, vname)
            if (!st->is_uninit) {
                nc_sb_append(&e->out, " = ")
                if (st->is_map_clone) {
                    const char *mn = nc_em_map_name(e, st->var_type)
                    nc_sb_printf(&e->out, "%s_clone(&", mn)
                    nc_sb_append_n(&e->out, nc_sb_cstr(&ex), ex.len)
                    nc_sb_append_c(&e->out, ')')
                } else if (st->is_str_clone && e->usage->rt_str_own) {
                    nc_sb_append(&e->out, "nc_str_clone(")
                    nc_sb_append_n(&e->out, nc_sb_cstr(&ex), ex.len)
                    nc_sb_append_c(&e->out, ')')
                } else if (st->init_expr != nil) {
                    nc_sb_append_n(&e->out, nc_sb_cstr(&ex), ex.len)
                } else {
                    nc_em_zero_init(e, &e->out, st->var_type)
                }
            }
            nc_sb_append(&e->out, ";\n")
            nc_em_flush_post(e)
            if (disc) {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "(void)%s;\n", vname)
            }
            if ((st->is_map_local ||
                 (st->is_str_local && e->usage->rt_str_own)) &&
                e->defer_top != nil) {
                const char *drop_fn = nil
                if (st->is_map_local) {
                    const char *mn = nc_em_map_name(e, st->var_type)
                    StrBuf fnb
                    nc_sb_init(&fnb)
                    nc_sb_printf(&fnb, "%s_free", mn)
                    drop_fn = nc_arena_strdup(e->arena, nc_sb_cstr(&fnb),
                                              fnb.len)
                    nc_sb_free(&fnb)
                } else {
                    bool is_c = (st->is_const ||
                                 (st->var_type != nil &&
                                  st->var_type->is_const))
                    drop_fn = is_c ? "nc_str_drop" : "nc_str_free"
                }
                nc_push_drop(e, drop_fn, vname)
            }
            nc_sb_free(&ex)
            break
        }
        case .ST_EXPR: {
            StrBuf ex
            nc_sb_init(&ex)
            nc_em_expr(e, &ex, st->expr, nil)
            nc_em_flush_pre(e)
            if (st->is_unhandled_res && st->expr->ty != nil &&
                st->expr->ty->kind == .TY_RESULT) {
                const char *rt = nc_em_tmp(e, "ur")
                nc_em_indent(e, &e->out)
                nc_em_type(e, &e->out, st->expr->ty, rt)
                nc_sb_printf(&e->out, " = %s;\n", nc_sb_cstr(&ex))
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "if (%s.err != NULL) nc_trap_err(", rt)
                nc_sb_printf(&e->out, "%s.err, \"%s\", %u);\n",
                             rt, fp, st->loc.line)
            } else if (st->expr != nil && st->expr->kind == .EX_CATCH &&
                       !st->expr->catch_clause.is_discard &&
                       st->expr->ty != nil && st->expr->ty->kind != .TY_VOID) {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "(void)(%s);\n", nc_sb_cstr(&ex))
            } else {
                nc_em_indent(e, &e->out)
                nc_sb_append_n(&e->out, nc_sb_cstr(&ex), ex.len)
                nc_sb_append(&e->out, ";\n")
            }
            nc_em_flush_post(e)
            nc_sb_free(&ex)
            break
        }
        case .ST_IF: {
            StrBuf ex
            nc_sb_init(&ex)
            nc_em_expr(e, &ex, st->expr, nil)
            nc_em_flush_pre(e)
            if (e->post.len > 0) {
                const char *ct = nc_em_tmp(e, "ifc")
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "int %s = (%s) != 0;\n",
                             ct, nc_sb_cstr(&ex))
                nc_em_flush_post(e)
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "if (%s)\n", ct)
            } else {
                nc_em_indent(e, &e->out)
                const char *cs = nc_sb_cstr(&ex)
                if (st->expr != nil && st->expr->kind == .EX_BINARY &&
                    (st->expr->op == .TOK_EQEQ ||
                     st->expr->op == .TOK_BANGEQ) &&
                    ex.len >= 2 && cs[0] == '(' && cs[ex.len - 1] == ')') {
                    nc_sb_printf(&e->out, "if %s\n", cs)
                } else {
                    nc_sb_printf(&e->out, "if (%s)\n", cs)
                }
            }
            nc_sb_free(&ex)
            nc_emit_braced_stmt(e, st->then_stmt)
            if (st->else_stmt != nil) {
                nc_em_indent(e, &e->out)
                nc_sb_append(&e->out, "else\n")
                if (st->else_stmt->kind == .ST_IF) nc_em_stmt(e, st->else_stmt)
                else nc_emit_braced_stmt(e, st->else_stmt)
            }
            break
        }
        case .ST_GUARD: {
            StrBuf ex
            nc_sb_init(&ex)
            nc_em_expr(e, &ex, st->expr, nil)
            nc_em_flush_pre(e)
            if (e->post.len > 0) {
                const char *ct = nc_em_tmp(e, "grc")
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "int %s = (%s) != 0;\n",
                             ct, nc_sb_cstr(&ex))
                nc_em_flush_post(e)
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "if (!%s)\n", ct)
            } else {
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "if (!(%s))\n", nc_sb_cstr(&ex))
            }
            nc_sb_free(&ex)
            nc_em_stmt(e, st->else_stmt)
            break
        }
        case .ST_RETURN: {
            bool is_res = (e->cur_fn != nil && e->cur_fn->ty != nil &&
                           e->cur_fn->ty->kind == .TY_RESULT)
            if (st->expr != nil) {
                AstType *rt_exp = nil
                if (is_res) rt_exp = e->cur_fn->ty->base
                else if (e->cur_fn != nil) rt_exp = e->cur_fn->ty
                StrBuf ex
                nc_sb_init(&ex)
                if (e->usage->rt_str_own && rt_exp != nil &&
                    rt_exp->kind == .TY_STR &&
                    st->expr->kind == .EX_TERNARY &&
                    ((st->expr->b != nil && st->expr->b->ty != nil &&
                      st->expr->b->ty->kind == .TY_STR &&
                      nc_em_is_str_lvalue(st->expr->b) &&
                      st->expr->b->kind != .EX_IDENT) ||
                     (st->expr->c != nil && st->expr->c->ty != nil &&
                      st->expr->c->ty->kind == .TY_STR &&
                      nc_em_is_str_lvalue(st->expr->c) &&
                      st->expr->c->kind != .EX_IDENT))) {
                    nc_sb_append(&ex, "((")
                    nc_em_expr(e, &ex, st->expr->a, nil)
                    nc_sb_append(&ex, ") ? ")
                    bool cb = (st->expr->b != nil && st->expr->b->ty != nil &&
                               st->expr->b->ty->kind == .TY_STR &&
                               nc_em_is_str_lvalue(st->expr->b) &&
                               st->expr->b->kind != .EX_IDENT)
                    if (cb) nc_sb_append(&ex, "nc_str_clone(")
                    nc_em_expr(e, &ex, st->expr->b, rt_exp)
                    if (cb) nc_sb_append_c(&ex, ')')
                    nc_sb_append(&ex, " : ")
                    bool cc = (st->expr->c != nil && st->expr->c->ty != nil &&
                               st->expr->c->ty->kind == .TY_STR &&
                               nc_em_is_str_lvalue(st->expr->c) &&
                               st->expr->c->kind != .EX_IDENT)
                    if (cc) nc_sb_append(&ex, "nc_str_clone(")
                    nc_em_expr(e, &ex, st->expr->c, rt_exp)
                    if (cc) nc_sb_append_c(&ex, ')')
                    nc_sb_append_c(&ex, ')')
                } else if (e->usage->rt_str_own && rt_exp != nil &&
                    rt_exp->kind == .TY_STR && st->expr->ty != nil &&
                    st->expr->ty->kind == .TY_STR &&
                    nc_em_is_str_lvalue(st->expr) &&
                    st->expr->kind != .EX_IDENT) {
                    nc_sb_append(&ex, "nc_str_clone(")
                    nc_em_expr(e, &ex, st->expr, nil)
                    nc_sb_append_c(&ex, ')')
                } else if (rt_exp != nil && rt_exp->kind == .TY_STR) {
                    nc_em_expr(e, &ex, st->expr, rt_exp)
                } else {
                    nc_em_arg_maybe_slice(e, &ex, st->expr, rt_exp)
                }
                nc_em_flush_pre(e)
                bool bare_lit = (st->expr->kind == .EX_COMPOUND &&
                                 st->expr->target_type == nil)
                if (!nc_has_active_defers(e) && e->post.len == 0 &&
                    (!bare_lit || is_res)) {
                    nc_em_indent(e, &e->out)
                    if (is_res) {
                        const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
                        nc_sb_printf(&e->out, "return (%s){ .err = NULL, ", rn)
                        nc_sb_printf(&e->out, ".val = %s };\n", nc_sb_cstr(&ex))
                    } else {
                        nc_sb_append(&e->out, "return ")
                        nc_sb_append_n(&e->out, nc_sb_cstr(&ex), ex.len)
                        nc_sb_append(&e->out, ";\n")
                    }
                    nc_sb_free(&ex)
                    break
                }
                const char *ret_t = nc_em_tmp(e, "ret")
                nc_em_indent(e, &e->out)
                nc_sb_append(&e->out, "{\n")
                e->indent++
                nc_em_indent(e, &e->out)
                if (is_res) {
                    const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
                    nc_sb_printf(&e->out, "%s %s = { .err = NULL, ", rn, ret_t)
                    nc_sb_printf(&e->out, ".val = %s };\n", nc_sb_cstr(&ex))
                } else {
                    nc_em_type(e, &e->out, e->cur_fn->ty, ret_t)
                    nc_sb_printf(&e->out, " = %s;\n", nc_sb_cstr(&ex))
                }
                nc_sb_free(&ex)
                nc_em_flush_post(e)
                const char *prev_skip = e->skip_defer_map
                if (st->expr->kind == .EX_IDENT && st->expr->ty != nil &&
                    (st->expr->ty->kind == .TY_MAP ||
                     (st->expr->ty->kind == .TY_STR && e->usage->rt_str_own))) {
                    e->skip_defer_map = st->expr->text
                }
                nc_em_defers(e, false, nil)
                e->skip_defer_map = prev_skip
                nc_em_indent(e, &e->out)
                nc_sb_printf(&e->out, "return %s;\n", ret_t)
                e->indent--
                nc_em_indent(e, &e->out)
                nc_sb_append(&e->out, "}\n")
            } else {
                nc_em_defers(e, false, nil)
                nc_em_indent(e, &e->out)
                if (is_res) {
                    const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
                    nc_sb_printf(&e->out, "return (%s){ .err = NULL };\n", rn)
                } else {
                    nc_sb_append(&e->out, "return;\n")
                }
            }
            break
        }
        case .ST_FAIL: {
            StrBuf ex
            nc_sb_init(&ex)
            nc_em_expr(e, &ex, st->expr, nil)
            nc_em_flush_pre(e)
            nc_em_defers(e, false, nil)
            nc_em_indent(e, &e->out)
            const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
            nc_sb_printf(&e->out, "return (%s){ .err = %s };\n",
                         rn, nc_sb_cstr(&ex))
            nc_sb_free(&ex)
            break
        }
        case .ST_BREAK:
            nc_em_defers(e, true, st->name)
            nc_em_indent(e, &e->out)
            if (st->name != nil) {
                nc_sb_printf(&e->out, "goto __nc_brk_%s;\n", st->name)
            } else {
                nc_sb_append(&e->out, "break;\n")
            }
            break
        case .ST_CONTINUE:
            nc_em_defers(e, true, st->name)
            nc_em_indent(e, &e->out)
            if (st->name != nil) {
                nc_sb_printf(&e->out, "goto __nc_cnt_%s;\n", st->name)
            } else {
                nc_sb_append(&e->out, "continue;\n")
            }
            break
        case .ST_GOTO:
            nc_em_indent(e, &e->out)
            nc_sb_printf(&e->out, "goto %s;\n", st->name)
            break
        case .ST_LABEL:
            nc_sb_printf(&e->out, "%s:\n", st->name)
            nc_em_stmt(e, st->then_stmt)
            break
        case .ST_WHILE:
        case .ST_DO_WHILE:
        case .ST_FOR_C:
        case .ST_FOR_RANGE:
        case .ST_FOR_SLICE:
            nc_em_loop_stmt(e, st)
            break
        case .ST_SWITCH_C:
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "switch (")
            nc_em_expr(e, &e->out, st->expr, nil)
            nc_sb_append(&e->out, ") {\n")
            e->indent++
            for (usize i = 0; i < st->case_count; ++i) {
                const CaseItem *ci = &st->cases[i]
                nc_em_indent(e, &e->out)
                if (ci->is_default) nc_sb_append(&e->out, "default:\n")
                else {
                    nc_sb_append(&e->out, "case ")
                    nc_em_expr(e, &e->out, ci->val, nil)
                    nc_sb_append(&e->out, ":\n")
                }
                e->indent++
                for (usize j = 0; j < ci->stmt_count; ++j) {
                    nc_em_stmt(e, ci->stmts[j])
                }
                e->indent--
            }
            e->indent--
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "}\n")
            break
        case .ST_SWITCH_PAT:
            nc_em_switch_stmt(e, st)
            break
        case .ST_STATIC_ASSERT: {
            const char *m = (st->msg != nil) ? st->msg : "assertion"
            nc_em_indent(e, &e->out)
            nc_sb_append(&e->out, "_Static_assert(")
            nc_em_expr(e, &e->out, st->expr, nil)
            nc_sb_printf(&e->out, ", \"%s\");\n", m)
            break
        }
        case .ST_PREPROC: {
            const char *m = (st->msg != nil) ? st->msg : ""
            nc_sb_printf(&e->out, "%s\n", m)
            break
        }
    }
}
