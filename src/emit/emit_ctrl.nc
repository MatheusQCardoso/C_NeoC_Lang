/* NeoC self-hosted C11 switch & catch control-flow emitter */

include "emit_types"

static void nc_emit_switch_pat_cond(Emitter *e, const AstExpr *scrut,
                                    const char *st, const SwitchArmPat *pt,
                                    bool is_tu, const AstDecl *tu) {
    if (is_tu && pt->lo != nil && pt->lo->kind == .EX_ENUM_LIT) {
        nc_sb_printf(&e->pre, "%s.tag == %s__Tag_%s", st, tu->name,
                     pt->lo->text)
    } else if (pt->is_range && pt->is_open_low) {
        nc_sb_printf(&e->pre, "(%s < ", st)
        nc_em_expr(e, &e->pre, pt->hi, scrut->ty)
        nc_sb_append_c(&e->pre, ')')
    } else if (pt->is_range) {
        nc_sb_printf(&e->pre, "(%s >= ", st)
        nc_em_expr(e, &e->pre, pt->lo, scrut->ty)
        const char *cmp = pt->is_inclusive ? "<=" : "<"
        nc_sb_printf(&e->pre, " && %s %s ", st, cmp)
        nc_em_expr(e, &e->pre, pt->hi, scrut->ty)
        nc_sb_append_c(&e->pre, ')')
    } else if (scrut->ty != nil && scrut->ty->kind == .TY_STR) {
        nc_sb_printf(&e->pre, "nc_str_eq(%s, ", st)
        nc_em_expr(e, &e->pre, pt->lo, scrut->ty)
        nc_sb_append_c(&e->pre, ')')
    } else if (scrut->ty != nil && scrut->ty->kind == .TY_WSTR) {
        nc_sb_printf(&e->pre, "nc_wstr_eq(%s, ", st)
        nc_em_expr(e, &e->pre, pt->lo, scrut->ty)
        nc_sb_append_c(&e->pre, ')')
    } else {
        nc_sb_printf(&e->pre, "%s == ", st)
        nc_em_expr(e, &e->pre, pt->lo, scrut->ty)
    }
}

static void nc_emit_tu_binds(Emitter *e, const char *st,
                             const SwitchArmPat *pat) {
    if (pat->lo == nil || pat->lo->kind != .EX_ENUM_LIT) return
    if (pat->bind_count > 1) {
        for (usize k = 0; k < pat->bind_count; ++k) {
            if (pat->bind_names[k] == nil ||
                strcmp(pat->bind_names[k], "_") == 0) {
                continue
            }
            nc_em_indent(e, &e->pre)
            nc_em_type(e, &e->pre, pat->bind_types[k], pat->bind_names[k])
            nc_sb_printf(&e->pre, " = %s.data.%s._%zu;\n",
                         st, pat->lo->text, k)
        }
    } else if (pat->bind_name != nil && strcmp(pat->bind_name, "_") != 0) {
        nc_em_indent(e, &e->pre)
        nc_em_type(e, &e->pre, pat->bind_type, pat->bind_name)
        nc_sb_printf(&e->pre, " = %s.data.%s;\n", st, pat->lo->text)
    }
}

static bool nc_is_const_case_expr(const AstExpr *ex) {
    if (ex == nil) return false
    switch (ex->kind) {
        case .EX_INT:
        case .EX_CHAR:
        case .EX_WCHAR:
        case .EX_BOOL:
        case .EX_ENUM_LIT:
            return true
        case .EX_UNARY:
            return (ex->op == .TOK_MINUS || ex->op == .TOK_PLUS ||
                    ex->op == .TOK_TILDE) && ex->a != nil &&
                   (ex->a->kind == .EX_INT || ex->a->kind == .EX_CHAR)
        default:
            return false
    }
}

static bool nc_stmt_has_free_break(const AstStmt *st) {
    if (st == nil) return false
    switch (st->kind) {
        case .ST_BREAK:
            return true
        case .ST_BLOCK:
            for (usize i = 0; i < st->stmt_count; ++i) {
                if (nc_stmt_has_free_break(st->stmts[i])) return true
            }
            return false
        case .ST_IF:
            return nc_stmt_has_free_break(st->then_stmt) ||
                   nc_stmt_has_free_break(st->else_stmt)
        case .ST_DEFER:
            return nc_stmt_has_free_break(st->then_stmt)
        case .ST_SWITCH_PAT:
            for (usize i = 0; i < st->arm_count; ++i) {
                if (nc_stmt_has_free_break(st->arms[i].body_stmt)) return true
            }
            return false
        default:
            return false
    }
}

static bool nc_can_emit_c_switch(const AstType *sty, const SwitchArm *arms,
                                 usize arm_count, bool is_tu) {
    if (sty == nil || arm_count == 0) return false
    if (!is_tu) {
        switch (sty->kind) {
            case .TY_I8: case .TY_I16: case .TY_I32: case .TY_I64:
            case .TY_U8: case .TY_U16: case .TY_U32: case .TY_U64:
            case .TY_ISIZE: case .TY_USIZE: case .TY_BOOL:
            case .TY_CHAR: case .TY_SCHAR: case .TY_UCHAR: case .TY_WCHAR:
            case .TY_SHORT: case .TY_USHORT: case .TY_INT: case .TY_UINT:
            case .TY_LONG: case .TY_ULONG: case .TY_LLONG: case .TY_ULLONG:
            case .TY_NAMED:
                break
            default:
                return false
        }
    }
    for (usize i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i]
        if (arm->guard_expr != nil) return false
        if (arm->body_stmt != nil && nc_stmt_has_free_break(arm->body_stmt)) {
            return false
        }
        if (arm->is_default) continue
        for (usize j = 0; j < arm->pat_count; ++j) {
            const SwitchArmPat *pt = &arm->pats[j]
            if (pt->is_range) return false
            if (is_tu) {
                if (pt->lo == nil || pt->lo->kind != .EX_ENUM_LIT) return false
            } else if (!nc_is_const_case_expr(pt->lo)) {
                return false
            }
        }
    }
    return true
}

static void nc_emit_arm_body(Emitter *e, const SwitchArm *arm, const char *res,
                             const AstType *rty) {
    if (arm->body_expr != nil) {
        StrBuf bbuf
        nc_sb_init(&bbuf)
        nc_em_expr(e, &bbuf, arm->body_expr, rty)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "%s = %s;\n", res, nc_sb_cstr(&bbuf))
        nc_sb_free(&bbuf)
    } else if (arm->body_stmt != nil && arm->body_stmt->kind == .ST_EXPR &&
               rty != nil && rty->kind != .TY_VOID) {
        StrBuf bbuf
        nc_sb_init(&bbuf)
        nc_em_expr(e, &bbuf, arm->body_stmt->expr, rty)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "%s = %s;\n", res, nc_sb_cstr(&bbuf))
        nc_sb_free(&bbuf)
    } else if (arm->body_stmt != nil) {
        nc_em_stmt_into(e, &e->pre, arm->body_stmt)
    }
}

static void nc_emit_c_switch_arms(Emitter *e, const AstExpr *scrut,
                                  const char *st, const SwitchArm *arms,
                                  usize arm_count, const char *res,
                                  const AstType *rty, bool trap_unmatched,
                                  SourceLoc loc, bool is_tu,
                                  const AstDecl *tu) {
    bool has_def = false
    const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""
    nc_em_indent(e, &e->pre)
    const char *fmt = is_tu ? "switch (%s.tag) {\n" : "switch (%s) {\n"
    nc_sb_printf(&e->pre, fmt, st)
    e->indent++
    for (usize i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i]
        if (arm->is_default) {
            has_def = true
            nc_em_indent(e, &e->pre)
            nc_sb_append(&e->pre, "default: {\n")
        } else {
            for (usize j = 0; j < arm->pat_count; ++j) {
                const SwitchArmPat *pt = &arm->pats[j]
                nc_em_indent(e, &e->pre)
                if (is_tu) {
                    nc_sb_printf(&e->pre, "case %s__Tag_%s:\n",
                                 tu->name, pt->lo->text)
                } else {
                    nc_sb_append(&e->pre, "case ")
                    nc_em_expr(e, &e->pre, pt->lo, scrut->ty)
                    nc_sb_append(&e->pre, ":\n")
                }
            }
            nc_em_indent(e, &e->pre)
            nc_sb_append(&e->pre, "{\n")
        }
        e->indent++
        if (is_tu && arm->pat_count == 1 &&
            (arm->pats[0].bind_name != nil || arm->pats[0].bind_count > 0)) {
            nc_emit_tu_binds(e, st, &arm->pats[0])
        }
        nc_emit_arm_body(e, arm, res, rty)
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "break;\n")
        e->indent--
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "}\n")
    }
    if (trap_unmatched && !has_def) {
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre,
            "default: nc_trap(\"unmatched switch expression\"")
        nc_sb_printf(&e->pre, ", \"%s\", %u);\n", fp, loc.line)
    }
    e->indent--
    nc_em_indent(e, &e->pre)
    nc_sb_append(&e->pre, "}\n")
}

static void nc_emit_switch_arms_pre(Emitter *e, const AstExpr *scrut,
                                    const char *st, const SwitchArm *arms,
                                    usize arm_count, const char *res,
                                    const AstType *rty, bool trap_unmatched,
                                    SourceLoc loc) {
    AstDecl *tu = nc_s_resolve_type_decl(e->sema, scrut->ty)
    bool is_tu = (tu != nil && tu->kind == .DK_TAGGED_UNION)
    bool is_enum = (tu != nil && tu->kind == .DK_ENUM)
    const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""
    if ((is_tu || is_enum ||
         (scrut->ty != nil && scrut->ty->kind != .TY_NAMED)) &&
        nc_can_emit_c_switch(scrut->ty, arms, arm_count, is_tu)) {
        nc_emit_c_switch_arms(e, scrut, st, arms, arm_count, res, rty,
                              trap_unmatched, loc, is_tu, tu)
        return
    }
    bool any_guard = false
    for (usize i = 0; i < arm_count; ++i) {
        if (arms[i].guard_expr != nil) any_guard = true
    }
    const char *mflag = nil
    if (any_guard) {
        mflag = nc_em_tmp(e, "swm")
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "int %s = 0;\n", mflag)
    }
    bool has_def = false
    for (usize i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i]
        nc_em_indent(e, &e->pre)
        if (any_guard) {
            if (arm->is_default) {
                has_def = true
                nc_sb_printf(&e->pre, "if (!%s) {\n", mflag)
            } else if (arm->guard_expr != nil && arm->pat_count == 1 &&
                       (arm->pats[0].bind_name != nil ||
                        arm->pats[0].bind_count > 0)) {
                bool tu_bind = (is_tu && arm->pats[0].lo != nil &&
                                arm->pats[0].lo->kind == .EX_ENUM_LIT)
                if (tu_bind) {
                    nc_sb_printf(&e->pre,
                                 "if (!%s && %s.tag == %s__Tag_%s) {\n",
                                 mflag, st, tu->name, arm->pats[0].lo->text)
                } else {
                    nc_sb_printf(&e->pre, "if (!%s) {\n", mflag)
                }
                e->indent++
                if (tu_bind) {
                    nc_emit_tu_binds(e, st, &arm->pats[0])
                } else if (arm->pats[0].bind_name != nil &&
                           strcmp(arm->pats[0].bind_name, "_") != 0) {
                    nc_em_indent(e, &e->pre)
                    nc_em_type(e, &e->pre, arm->pats[0].bind_type,
                               arm->pats[0].bind_name)
                    nc_sb_printf(&e->pre, " = %s;\n", st)
                }
                StrBuf gbuf
                nc_sb_init(&gbuf)
                nc_em_expr(e, &gbuf, arm->guard_expr, nil)
                const char *gs = nc_sb_cstr(&gbuf)
                nc_em_indent(e, &e->pre)
                if (arm->guard_expr->kind == .EX_BINARY &&
                    (arm->guard_expr->op == .TOK_EQEQ ||
                     arm->guard_expr->op == .TOK_BANGEQ) &&
                    gbuf.len >= 2 && gs[0] == '(' &&
                    gs[gbuf.len - 1] == ')') {
                    nc_sb_printf(&e->pre, "if %s {\n", gs)
                } else {
                    nc_sb_printf(&e->pre, "if (%s) {\n", gs)
                }
                nc_sb_free(&gbuf)
                e->indent++
                nc_em_indent(e, &e->pre)
                nc_sb_printf(&e->pre, "%s = 1;\n", mflag)
                if (arm->body_expr != nil) {
                    StrBuf bbuf
                    nc_sb_init(&bbuf)
                    nc_em_expr(e, &bbuf, arm->body_expr, rty)
                    nc_em_indent(e, &e->pre)
                    nc_sb_printf(&e->pre, "%s = %s;\n", res, nc_sb_cstr(&bbuf))
                    nc_sb_free(&bbuf)
                } else if (arm->body_stmt != nil) {
                    nc_em_stmt_into(e, &e->pre, arm->body_stmt)
                }
                e->indent--
                nc_em_indent(e, &e->pre)
                nc_sb_append(&e->pre, "}\n")
                e->indent--
                nc_em_indent(e, &e->pre)
                nc_sb_append(&e->pre, "}\n")
                continue
            } else {
                const char *gf = "if (!%s && ("
                if (arm->guard_expr != nil) gf = "if (!%s && (("
                nc_sb_printf(&e->pre, gf, mflag)
                for (usize j = 0; j < arm->pat_count; ++j) {
                    if (j > 0) nc_sb_append(&e->pre, " || ")
                    nc_emit_switch_pat_cond(e, scrut, st, &arm->pats[j],
                                            is_tu, tu)
                }
                if (arm->guard_expr != nil) {
                    nc_sb_append(&e->pre, ") && (")
                    nc_em_expr(e, &e->pre, arm->guard_expr, nil)
                }
                nc_sb_append(&e->pre, ")) {\n")
            }
        } else {
            if (i > 0) nc_sb_append(&e->pre, "else ")
            if (arm->is_default) {
                has_def = true
                nc_sb_append(&e->pre, "{\n")
            } else {
                nc_sb_append(&e->pre, "if (")
                for (usize j = 0; j < arm->pat_count; ++j) {
                    if (j > 0) nc_sb_append(&e->pre, " || ")
                    nc_emit_switch_pat_cond(e, scrut, st, &arm->pats[j],
                                            is_tu, tu)
                }
                nc_sb_append(&e->pre, ") {\n")
            }
        }
        e->indent++
        if (any_guard && !arm->is_default) {
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "%s = 1;\n", mflag)
        }
        if (is_tu && arm->pat_count == 1 &&
            (arm->pats[0].bind_name != nil || arm->pats[0].bind_count > 0)) {
            nc_emit_tu_binds(e, st, &arm->pats[0])
        }
        nc_emit_arm_body(e, arm, res, rty)
        e->indent--
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "}\n")
    }
    if (trap_unmatched && !has_def) {
        nc_em_indent(e, &e->pre)
        if (any_guard) {
            nc_sb_printf(&e->pre, "if (!%s) { nc_trap(", mflag)
        } else {
            nc_sb_append(&e->pre, "else { nc_trap(")
        }
        nc_sb_printf(&e->pre, "\"unmatched switch expression\", ")
        nc_sb_printf(&e->pre, "\"%s\", %u); }\n", fp, loc.line)
    }
}

void nc_em_switch_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                       const AstType *expected) {
    const char *st = nc_em_tmp(e, "sw")
    const char *res = nc_em_tmp(e, "swr")
    const AstType *rty = (ex->ty != nil) ? ex->ty : expected

    StrBuf sbuf
    nc_sb_init(&sbuf)
    nc_em_expr(e, &sbuf, ex->a, nil)
    nc_em_indent(e, &e->pre)
    nc_em_type(e, &e->pre, ex->a->ty, st)
    nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&sbuf))
    nc_sb_free(&sbuf)
    if (e->usage->rt_str_own && nc_em_is_str_rvalue(ex->a)) {
        nc_em_indent(e, &e->post)
        nc_sb_printf(&e->post, "nc_str_drop(&%s);\n", st)
    }

    nc_em_indent(e, &e->pre)
    nc_em_type(e, &e->pre, rty, res)
    nc_sb_append(&e->pre, " = ")
    nc_em_zero_init(e, &e->pre, rty)
    nc_sb_append(&e->pre, ";\n")

    nc_emit_switch_arms_pre(e, ex->a, st, ex->arms, ex->arm_count,
                            res, rty, true, ex->loc)
    nc_sb_append(sb, res)
}

void nc_em_switch_stmt(Emitter *e, const AstStmt *st) {
    const char *sw = nc_em_tmp(e, "sp")
    StrBuf sbuf
    nc_sb_init(&sbuf)
    nc_em_expr(e, &sbuf, st->expr, nil)
    nc_em_flush_pre(e)
    nc_em_indent(e, &e->out)
    nc_em_type(e, &e->out, st->expr->ty, sw)
    nc_sb_printf(&e->out, " = %s;\n", nc_sb_cstr(&sbuf))
    nc_sb_free(&sbuf)
    nc_em_flush_post(e)

    StrBuf saved_pre = e->pre
    StrBuf saved_post = e->post
    nc_sb_init(&e->pre)
    nc_sb_init(&e->post)
    nc_emit_switch_arms_pre(e, st->expr, sw, st->arms, st->arm_count,
                            nil, nil, false, st->loc)
    if (e->pre.len > 0) {
        nc_sb_append_n(&e->out, nc_sb_cstr(&e->pre), e->pre.len)
    }
    nc_sb_free(&e->post)
    nc_sb_free(&e->pre)
    e->pre = saved_pre
    e->post = saved_post

    if (e->usage->rt_str_own && nc_em_is_str_rvalue(st->expr)) {
        nc_em_indent(e, &e->out)
        nc_sb_printf(&e->out, "nc_str_drop(&%s);\n", sw)
    }
}

void nc_em_catch_expr(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    const char *rt = nc_em_tmp(e, "ct")
    const CatchClause *cc = &ex->catch_clause
    bool has_val = (ex->ty != nil && ex->ty->kind != .TY_VOID)

    StrBuf abuf
    nc_sb_init(&abuf)
    nc_em_expr(e, &abuf, ex->a, nil)
    nc_em_indent(e, &e->pre)
    nc_em_type(e, &e->pre, ex->a->ty, rt)
    nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&abuf))
    nc_sb_free(&abuf)

    if (cc->is_discard) {
        nc_sb_printf(sb, "(void)%s", rt)
        return
    } else if (cc->is_return) {
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt)
        e->indent++
        nc_em_defers_into(e, &e->pre, false, nil)
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "return")
        if (cc->fallback_expr != nil) {
            nc_sb_append_c(&e->pre, ' ')
            const AstType *ft = (e->cur_fn != nil) ? e->cur_fn->ty : nil
            nc_em_expr(e, &e->pre, cc->fallback_expr, ft)
        }
        nc_sb_append(&e->pre, ";\n")
        e->indent--
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "}\n")
    } else if (cc->is_fail) {
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt)
        e->indent++
        nc_em_defers_into(e, &e->pre, false, nil)
        nc_em_indent(e, &e->pre)
        const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
        nc_sb_printf(&e->pre, "return (%s){ .err = ", rn)
        nc_em_expr(e, &e->pre, cc->fallback_expr, nil)
        nc_sb_append(&e->pre, " };\n")
        e->indent--
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "}\n")
    } else if (cc->handler_stmt != nil) {
        const char *res = nil
        if (has_val) {
            res = nc_em_tmp(e, "cr")
            nc_em_indent(e, &e->pre)
            nc_em_type(e, &e->pre, ex->ty, res)
            nc_sb_append(&e->pre, " = ")
            nc_em_zero_init(e, &e->pre, ex->ty)
            nc_sb_append(&e->pre, ";\n")
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "if (%s.err == NULL) { %s = %s.val; }\n",
                         rt, res, rt)
            nc_em_indent(e, &e->pre)
            nc_sb_append(&e->pre, "else {\n")
        } else {
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt)
        }
        e->indent++
        if (cc->err_name != nil && strcmp(cc->err_name, "_") != 0) {
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "nc_error %s = %s.err;\n", cc->err_name, rt)
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "(void)%s;\n", cc->err_name)
        }
        if (cc->handler_stmt->kind == .ST_SWITCH_PAT && has_val) {
            const char *sw = nc_em_tmp(e, "ce")
            StrBuf ebuf
            nc_sb_init(&ebuf)
            nc_em_expr(e, &ebuf, cc->handler_stmt->expr, nil)
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "nc_error %s = %s;\n", sw, nc_sb_cstr(&ebuf))
            nc_sb_free(&ebuf)
            nc_emit_switch_arms_pre(e, cc->handler_stmt->expr, sw,
                                    cc->handler_stmt->arms,
                                    cc->handler_stmt->arm_count,
                                    res, ex->ty, false, cc->handler_stmt->loc)
        } else {
            nc_em_stmt_into(e, &e->pre, cc->handler_stmt)
        }
        e->indent--
        nc_em_indent(e, &e->pre)
        nc_sb_append(&e->pre, "}\n")
        if (has_val) nc_sb_append(sb, res)
        else nc_sb_printf(sb, "(void)%s", rt)
        return
    } else if (cc->fallback_expr != nil) {
        nc_sb_printf(sb, "(%s.err == NULL ? %s.val : (", rt, rt)
        nc_em_expr(e, sb, cc->fallback_expr, ex->ty)
        nc_sb_append(sb, "))")
        return
    }

    if (has_val) nc_sb_printf(sb, "%s.val", rt)
    else nc_sb_printf(sb, "(void)%s", rt)
}
