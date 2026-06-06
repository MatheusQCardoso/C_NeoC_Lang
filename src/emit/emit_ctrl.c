#include "emit/emit.h"

#include <string.h>

static void emit_switch_pat_cond(Emitter *e, const AstExpr *scrut,
                                 const char *st, const SwitchArmPat *pt,
                                 bool is_tu, const AstDecl *tu)
{
    if (is_tu && pt->lo && pt->lo->kind == EX_ENUM_LIT) {
        sb_printf(&e->pre, "%s.tag == %s__Tag_%s", st, tu->name, pt->lo->text);
    } else if (pt->is_range && pt->is_open_low) {
        sb_printf(&e->pre, "(%s < ", st);
        em_expr(e, &e->pre, pt->hi, scrut->ty);
        sb_append_c(&e->pre, ')');
    } else if (pt->is_range) {
        sb_printf(&e->pre, "(%s >= ", st);
        em_expr(e, &e->pre, pt->lo, scrut->ty);
        sb_printf(&e->pre, " && %s %s ", st, pt->is_inclusive ? "<=" : "<");
        em_expr(e, &e->pre, pt->hi, scrut->ty);
        sb_append_c(&e->pre, ')');
    } else if (scrut->ty && scrut->ty->kind == TY_STR) {
        sb_printf(&e->pre, "nc_str_eq(%s, ", st);
        em_expr(e, &e->pre, pt->lo, scrut->ty);
        sb_append_c(&e->pre, ')');
    } else if (scrut->ty && scrut->ty->kind == TY_WSTR) {
        sb_printf(&e->pre, "nc_wstr_eq(%s, ", st);
        em_expr(e, &e->pre, pt->lo, scrut->ty);
        sb_append_c(&e->pre, ')');
    } else {
        sb_printf(&e->pre, "%s == ", st);
        em_expr(e, &e->pre, pt->lo, scrut->ty);
    }
}

static void emit_tu_binds(Emitter *e, const char *st,
                          const SwitchArmPat *pat)
{
    if (!pat->lo || pat->lo->kind != EX_ENUM_LIT) return;
    if (pat->bind_count > 1u) {
        for (size_t k = 0; k < pat->bind_count; ++k) {
            if (!pat->bind_names[k] ||
                strcmp(pat->bind_names[k], "_") == 0) {
                continue;
            }
            em_indent(e, &e->pre);
            em_type(e, &e->pre, pat->bind_types[k], pat->bind_names[k]);
            sb_printf(&e->pre, " = %s.data.%s._%zu;\n", st, pat->lo->text, k);
        }
    } else if (pat->bind_name && strcmp(pat->bind_name, "_") != 0) {
        em_indent(e, &e->pre);
        em_type(e, &e->pre, pat->bind_type, pat->bind_name);
        sb_printf(&e->pre, " = %s.data.%s;\n", st, pat->lo->text);
    }
}

static bool is_const_case_expr(const AstExpr *ex)
{
    if (!ex) return false;
    switch (ex->kind) {
        case EX_INT:
        case EX_CHAR:
        case EX_WCHAR:
        case EX_BOOL:
        case EX_ENUM_LIT:
            return true;
        case EX_UNARY:
            return (ex->op == TOK_MINUS || ex->op == TOK_PLUS ||
                    ex->op == TOK_TILDE) && ex->a &&
                   (ex->a->kind == EX_INT || ex->a->kind == EX_CHAR);
        default:
            return false;
    }
}

static bool stmt_has_free_break(const AstStmt *st)
{
    if (!st) return false;
    switch (st->kind) {
        case ST_BREAK:
            return true;
        case ST_BLOCK:
            for (size_t i = 0; i < st->stmt_count; ++i) {
                if (stmt_has_free_break(st->stmts[i])) return true;
            }
            return false;
        case ST_IF:
            return stmt_has_free_break(st->then_stmt) ||
                   stmt_has_free_break(st->else_stmt);
        case ST_DEFER:
            return stmt_has_free_break(st->then_stmt);
        case ST_SWITCH_PAT:
            for (size_t i = 0; i < st->arm_count; ++i) {
                if (stmt_has_free_break(st->arms[i].body_stmt)) return true;
            }
            return false;
        default:
            return false;
    }
}

static bool can_emit_c_switch(const AstType *sty, const SwitchArm *arms,
                              size_t arm_count, bool is_tu)
{
    if (!sty || arm_count == 0u) return false;
    if (!is_tu) {
        switch (sty->kind) {
            case TY_I8: case TY_I16: case TY_I32: case TY_I64:
            case TY_U8: case TY_U16: case TY_U32: case TY_U64:
            case TY_ISIZE: case TY_USIZE: case TY_BOOL:
            case TY_CHAR: case TY_SCHAR: case TY_UCHAR: case TY_WCHAR:
            case TY_SHORT: case TY_USHORT: case TY_INT: case TY_UINT:
            case TY_LONG: case TY_ULONG: case TY_LLONG: case TY_ULLONG:
                break;
            case TY_NAMED:
                break;
            default:
                return false;
        }
    }
    for (size_t i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i];
        if (arm->guard) return false;
        if (arm->body_stmt && stmt_has_free_break(arm->body_stmt)) {
            return false;
        }
        if (arm->is_default) continue;
        for (size_t j = 0; j < arm->pat_count; ++j) {
            const SwitchArmPat *pt = &arm->pats[j];
            if (pt->is_range) return false;
            if (is_tu) {
                if (!pt->lo || pt->lo->kind != EX_ENUM_LIT) return false;
            } else if (!is_const_case_expr(pt->lo)) {
                return false;
            }
        }
    }
    return true;
}

static void emit_c_switch_arms(Emitter *e, const AstExpr *scrut,
                               const char *st, const SwitchArm *arms,
                               size_t arm_count, const char *res,
                               const AstType *rty, bool trap_unmatched,
                               SourceLoc loc, bool is_tu, const AstDecl *tu)
{
    bool has_def = false;
    em_indent(e, &e->pre);
    sb_printf(&e->pre, is_tu ? "switch (%s.tag) {\n" : "switch (%s) {\n", st);
    e->indent++;
    for (size_t i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i];
        if (arm->is_default) {
            has_def = true;
            em_indent(e, &e->pre);
            sb_append(&e->pre, "default: {\n");
        } else {
            for (size_t j = 0; j < arm->pat_count; ++j) {
                const SwitchArmPat *pt = &arm->pats[j];
                em_indent(e, &e->pre);
                if (is_tu) {
                    sb_printf(&e->pre, "case %s__Tag_%s:\n",
                              tu->name, pt->lo->text);
                } else {
                    sb_append(&e->pre, "case ");
                    em_expr(e, &e->pre, pt->lo, scrut->ty);
                    sb_append(&e->pre, ":\n");
                }
            }
            em_indent(e, &e->pre);
            sb_append(&e->pre, "{\n");
        }
        e->indent++;
        if (is_tu && arm->pat_count == 1u &&
            (arm->pats[0].bind_name || arm->pats[0].bind_count > 0u)) {
            emit_tu_binds(e, st, &arm->pats[0]);
        }
        if (arm->body_expr) {
            StrBuf bbuf;
            sb_init(&bbuf);
            em_expr(e, &bbuf, arm->body_expr, rty);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "%s = %s;\n", res, sb_cstr(&bbuf));
            sb_free(&bbuf);
        } else if (arm->body_stmt && arm->body_stmt->kind == ST_EXPR &&
                   rty && rty->kind != TY_VOID) {
            StrBuf bbuf;
            sb_init(&bbuf);
            em_expr(e, &bbuf, arm->body_stmt->expr, rty);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "%s = %s;\n", res, sb_cstr(&bbuf));
            sb_free(&bbuf);
        } else if (arm->body_stmt) {
            em_stmt_into(e, &e->pre, arm->body_stmt);
        }
        em_indent(e, &e->pre);
        sb_append(&e->pre, "break;\n");
        e->indent--;
        em_indent(e, &e->pre);
        sb_append(&e->pre, "}\n");
    }
    if (trap_unmatched && !has_def) {
        em_indent(e, &e->pre);
        sb_printf(&e->pre,
                  "default: nc_trap(\"unmatched switch expression\", "
                  "\"%s\", %u);\n",
                  e->cur_file_path ? e->cur_file_path : "", loc.line);
    }
    e->indent--;
    em_indent(e, &e->pre);
    sb_append(&e->pre, "}\n");
}

static void emit_switch_arms_pre(Emitter *e, const AstExpr *scrut,
                                 const char *st, const SwitchArm *arms,
                                 size_t arm_count, const char *res,
                                 const AstType *rty, bool trap_unmatched,
                                 SourceLoc loc)
{
    AstDecl *tu = s_resolve_type_decl(e->sema, scrut->ty);
    bool is_tu = (tu && tu->kind == DK_TAGGED_UNION);
    bool is_enum = (tu && tu->kind == DK_ENUM);
    if ((is_tu || is_enum ||
         (scrut->ty && scrut->ty->kind != TY_NAMED)) &&
        can_emit_c_switch(scrut->ty, arms, arm_count, is_tu)) {
        emit_c_switch_arms(e, scrut, st, arms, arm_count, res, rty,
                           trap_unmatched, loc, is_tu, tu);
        return;
    }
    bool any_guard = false;
    for (size_t i = 0; i < arm_count; ++i) {
        if (arms[i].guard) any_guard = true;
    }
    const char *mflag = NULL;
    if (any_guard) {
        mflag = em_tmp(e, "swm");
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "int %s = 0;\n", mflag);
    }
    bool has_def = false;
    for (size_t i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i];
        em_indent(e, &e->pre);
        if (any_guard) {
            if (arm->is_default) {
                has_def = true;
                sb_printf(&e->pre, "if (!%s) {\n", mflag);
            } else if (arm->guard && arm->pat_count == 1u &&
                       (arm->pats[0].bind_name ||
                        arm->pats[0].bind_count > 0u)) {
                bool tu_bind = is_tu && arm->pats[0].lo &&
                               arm->pats[0].lo->kind == EX_ENUM_LIT;
                if (tu_bind) {
                    sb_printf(&e->pre, "if (!%s && %s.tag == %s__Tag_%s) {\n",
                              mflag, st, tu->name, arm->pats[0].lo->text);
                } else {
                    sb_printf(&e->pre, "if (!%s) {\n", mflag);
                }
                e->indent++;
                if (tu_bind) {
                    emit_tu_binds(e, st, &arm->pats[0]);
                } else if (arm->pats[0].bind_name &&
                           strcmp(arm->pats[0].bind_name, "_") != 0) {
                    em_indent(e, &e->pre);
                    em_type(e, &e->pre, arm->pats[0].bind_type,
                            arm->pats[0].bind_name);
                    sb_printf(&e->pre, " = %s;\n", st);
                }
                StrBuf gbuf;
                sb_init(&gbuf);
                em_expr(e, &gbuf, arm->guard, NULL);
                const char *gs = sb_cstr(&gbuf);
                em_indent(e, &e->pre);
                if (arm->guard->kind == EX_BINARY &&
                    (arm->guard->op == TOK_EQEQ ||
                     arm->guard->op == TOK_BANGEQ) &&
                    gbuf.len >= 2u && gs[0] == '(' &&
                    gs[gbuf.len - 1u] == ')') {
                    sb_printf(&e->pre, "if %s {\n", gs);
                } else {
                    sb_printf(&e->pre, "if (%s) {\n", gs);
                }
                sb_free(&gbuf);
                e->indent++;
                em_indent(e, &e->pre);
                sb_printf(&e->pre, "%s = 1;\n", mflag);
                if (arm->body_expr) {
                    StrBuf bbuf;
                    sb_init(&bbuf);
                    em_expr(e, &bbuf, arm->body_expr, rty);
                    em_indent(e, &e->pre);
                    sb_printf(&e->pre, "%s = %s;\n", res, sb_cstr(&bbuf));
                    sb_free(&bbuf);
                } else if (arm->body_stmt) {
                    em_stmt_into(e, &e->pre, arm->body_stmt);
                }
                e->indent--;
                em_indent(e, &e->pre);
                sb_append(&e->pre, "}\n");
                e->indent--;
                em_indent(e, &e->pre);
                sb_append(&e->pre, "}\n");
                continue;
            } else {
                sb_printf(&e->pre,
                          arm->guard ? "if (!%s && ((" : "if (!%s && (",
                          mflag);
                for (size_t j = 0; j < arm->pat_count; ++j) {
                    if (j > 0u) sb_append(&e->pre, " || ");
                    emit_switch_pat_cond(e, scrut, st, &arm->pats[j],
                                         is_tu, tu);
                }
                if (arm->guard) {
                    sb_append(&e->pre, ") && (");
                    em_expr(e, &e->pre, arm->guard, NULL);
                }
                sb_append(&e->pre, ")) {\n");
            }
        } else {
            if (i > 0u) sb_append(&e->pre, "else ");
            if (arm->is_default) {
                has_def = true;
                sb_append(&e->pre, "{\n");
            } else {
                sb_append(&e->pre, "if (");
                for (size_t j = 0; j < arm->pat_count; ++j) {
                    if (j > 0u) sb_append(&e->pre, " || ");
                    emit_switch_pat_cond(e, scrut, st, &arm->pats[j],
                                         is_tu, tu);
                }
                sb_append(&e->pre, ") {\n");
            }
        }
        e->indent++;
        if (any_guard && !arm->is_default) {
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "%s = 1;\n", mflag);
        }
        if (is_tu && arm->pat_count == 1u &&
            (arm->pats[0].bind_name || arm->pats[0].bind_count > 0u)) {
            emit_tu_binds(e, st, &arm->pats[0]);
        }
        if (arm->body_expr) {
            StrBuf bbuf;
            sb_init(&bbuf);
            em_expr(e, &bbuf, arm->body_expr, rty);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "%s = %s;\n", res, sb_cstr(&bbuf));
            sb_free(&bbuf);
        } else if (arm->body_stmt && arm->body_stmt->kind == ST_EXPR &&
                   rty && rty->kind != TY_VOID) {
            StrBuf bbuf;
            sb_init(&bbuf);
            em_expr(e, &bbuf, arm->body_stmt->expr, rty);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "%s = %s;\n", res, sb_cstr(&bbuf));
            sb_free(&bbuf);
        } else if (arm->body_stmt) {
            em_stmt_into(e, &e->pre, arm->body_stmt);
        }
        e->indent--;
        em_indent(e, &e->pre);
        sb_append(&e->pre, "}\n");
    }
    if (trap_unmatched && !has_def) {
        em_indent(e, &e->pre);
        if (any_guard) {
            sb_printf(&e->pre,
                      "if (!%s) { nc_trap(\"unmatched switch expression\", "
                      "\"%s\", %u); }\n",
                      mflag, e->cur_file_path ? e->cur_file_path : "",
                      loc.line);
        } else {
            sb_printf(&e->pre,
                      "else { nc_trap(\"unmatched switch expression\", "
                      "\"%s\", %u); }\n",
                      e->cur_file_path ? e->cur_file_path : "", loc.line);
        }
    }
}

void em_switch_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                    const AstType *expected)
{
    const char *st = em_tmp(e, "sw");
    const char *res = em_tmp(e, "swr");
    const AstType *rty = ex->ty ? ex->ty : expected;

    StrBuf sbuf;
    sb_init(&sbuf);
    em_expr(e, &sbuf, ex->a, NULL);
    em_indent(e, &e->pre);
    em_type(e, &e->pre, ex->a->ty, st);
    sb_printf(&e->pre, " = %s;\n", sb_cstr(&sbuf));
    sb_free(&sbuf);
    if (e->usage->rt_str_own && em_is_str_rvalue(ex->a)) {
        em_indent(e, &e->post);
        sb_printf(&e->post, "nc_str_drop(&%s);\n", st);
    }

    em_indent(e, &e->pre);
    em_type(e, &e->pre, rty, res);
    sb_append(&e->pre, " = ");
    em_zero_init(e, &e->pre, rty);
    sb_append(&e->pre, ";\n");

    emit_switch_arms_pre(e, ex->a, st, ex->arms, ex->arm_count,
                         res, rty, true, ex->loc);
    sb_append(sb, res);
}

void em_switch_stmt(Emitter *e, const AstStmt *st)
{
    const char *sw = em_tmp(e, "sp");
    StrBuf sbuf;
    sb_init(&sbuf);
    em_expr(e, &sbuf, st->expr, NULL);
    em_flush_pre(e);
    em_indent(e, &e->out);
    em_type(e, &e->out, st->expr->ty, sw);
    sb_printf(&e->out, " = %s;\n", sb_cstr(&sbuf));
    sb_free(&sbuf);
    em_flush_post(e);

    StrBuf saved_pre = e->pre;
    StrBuf saved_post = e->post;
    sb_init(&e->pre);
    sb_init(&e->post);
    emit_switch_arms_pre(e, st->expr, sw, st->arms, st->arm_count,
                         NULL, NULL, false, st->loc);
    if (e->pre.len > 0u) {
        sb_append_n(&e->out, sb_cstr(&e->pre), e->pre.len);
    }
    sb_free(&e->post);
    sb_free(&e->pre);
    e->pre = saved_pre;
    e->post = saved_post;

    if (e->usage->rt_str_own && em_is_str_rvalue(st->expr)) {
        em_indent(e, &e->out);
        sb_printf(&e->out, "nc_str_drop(&%s);\n", sw);
    }
}

void em_catch_expr(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    const char *rt = em_tmp(e, "ct");
    const CatchClause *cc = &ex->catch_clause;
    bool has_val = (ex->ty && ex->ty->kind != TY_VOID);

    StrBuf abuf;
    sb_init(&abuf);
    em_expr(e, &abuf, ex->a, NULL);
    em_indent(e, &e->pre);
    em_type(e, &e->pre, ex->a->ty, rt);
    sb_printf(&e->pre, " = %s;\n", sb_cstr(&abuf));
    sb_free(&abuf);

    if (cc->is_discard) {
        sb_printf(sb, "(void)%s", rt);
        return;
    } else if (cc->is_return) {
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt);
        e->indent++;
        em_defers_into(e, &e->pre, false, NULL);
        em_indent(e, &e->pre);
        sb_append(&e->pre, "return");
        if (cc->fallback_expr) {
            sb_append_c(&e->pre, ' ');
            em_expr(e, &e->pre, cc->fallback_expr,
                    e->cur_fn ? e->cur_fn->ty : NULL);
        }
        sb_append(&e->pre, ";\n");
        e->indent--;
        em_indent(e, &e->pre);
        sb_append(&e->pre, "}\n");
    } else if (cc->is_fail) {
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt);
        e->indent++;
        em_defers_into(e, &e->pre, false, NULL);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "return (%s){ .err = ",
                  em_res_name(e, e->cur_fn->ty->base));
        em_expr(e, &e->pre, cc->fallback_expr, NULL);
        sb_append(&e->pre, " };\n");
        e->indent--;
        em_indent(e, &e->pre);
        sb_append(&e->pre, "}\n");
    } else if (cc->handler_stmt) {
        const char *res = NULL;
        if (has_val) {
            res = em_tmp(e, "cr");
            em_indent(e, &e->pre);
            em_type(e, &e->pre, ex->ty, res);
            sb_append(&e->pre, " = ");
            em_zero_init(e, &e->pre, ex->ty);
            sb_append(&e->pre, ";\n");
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "if (%s.err == NULL) { %s = %s.val; }\n",
                      rt, res, rt);
            em_indent(e, &e->pre);
            sb_append(&e->pre, "else {\n");
        } else {
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt);
        }
        e->indent++;
        if (cc->err_name && strcmp(cc->err_name, "_") != 0) {
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "nc_error %s = %s.err;\n", cc->err_name, rt);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "(void)%s;\n", cc->err_name);
        }
        if (cc->handler_stmt->kind == ST_SWITCH_PAT && has_val) {
            const char *sw = em_tmp(e, "ce");
            StrBuf ebuf;
            sb_init(&ebuf);
            em_expr(e, &ebuf, cc->handler_stmt->expr, NULL);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "nc_error %s = %s;\n", sw, sb_cstr(&ebuf));
            sb_free(&ebuf);
            emit_switch_arms_pre(e, cc->handler_stmt->expr, sw,
                                 cc->handler_stmt->arms,
                                 cc->handler_stmt->arm_count,
                                 res, ex->ty, false, cc->handler_stmt->loc);
        } else {
            em_stmt_into(e, &e->pre, cc->handler_stmt);
        }
        e->indent--;
        em_indent(e, &e->pre);
        sb_append(&e->pre, "}\n");
        if (has_val) {
            sb_append(sb, res);
        } else {
            sb_printf(sb, "(void)%s", rt);
        }
        return;
    } else if (cc->fallback_expr) {
        sb_printf(sb, "(%s.err == NULL ? %s.val : (", rt, rt);
        em_expr(e, sb, cc->fallback_expr, ex->ty);
        sb_append(sb, "))");
        return;
    }

    if (has_val) {
        sb_printf(sb, "%s.val", rt);
    } else {
        sb_printf(sb, "(void)%s", rt);
    }
}
