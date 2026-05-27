#include "sema/sema.h"

#include <string.h>

static bool expr_is_exit_call(const AstExpr *e)
{
    if (!e) return false;
    if (e->kind == EX_TODO) return true;
    if (e->kind == EX_CALL && e->a && e->a->kind == EX_IDENT && e->a->text) {
        return strcmp(e->a->text, "exit") == 0 ||
               strcmp(e->a->text, "abort") == 0;
    }
    return false;
}

bool s_stmt_always_exits(const AstStmt *st)
{
    if (!st) return false;
    switch (st->kind) {
        case ST_RETURN:
        case ST_FAIL:
        case ST_BREAK:
        case ST_CONTINUE:
        case ST_GOTO:
            return true;
        case ST_EXPR:
            return expr_is_exit_call(st->expr);
        case ST_BLOCK:
            for (size_t i = 0; i < st->stmt_count; ++i) {
                if (s_stmt_always_exits(st->stmts[i])) return true;
            }
            return false;
        case ST_IF:
            return st->else_stmt &&
                   s_stmt_always_exits(st->then_stmt) &&
                   s_stmt_always_exits(st->else_stmt);
        default:
            return false;
    }
}

static bool s_member_eq_enum_lit(const AstExpr *mem, const AstExpr *lit,
                                 const AstType *st_ty)
{
    if (!mem || !lit || mem->kind != EX_MEMBER || !mem->is_static_ref) {
        return false;
    }
    if (lit->kind != EX_ENUM_LIT || !mem->a || mem->a->kind != EX_IDENT) {
        return false;
    }
    if (!st_ty || !st_ty->name || !mem->a->text || !mem->text || !lit->text) {
        return false;
    }
    return strcmp(mem->a->text, st_ty->name) == 0 &&
           strcmp(mem->text, lit->text) == 0;
}

static bool s_pat_expr_eq(const AstExpr *a, const AstExpr *b,
                          const AstType *st_ty)
{
    if (!a || !b) return false;
    if (a->kind == EX_ENUM_LIT && b->kind == EX_ENUM_LIT) {
        return a->text && b->text && strcmp(a->text, b->text) == 0;
    }
    if (s_member_eq_enum_lit(a, b, st_ty) ||
        s_member_eq_enum_lit(b, a, st_ty)) {
        return true;
    }
    if (a->kind == EX_MEMBER && b->kind == EX_MEMBER &&
        a->is_static_ref && b->is_static_ref) {
        if (!a->a || !b->a || a->a->kind != EX_IDENT ||
            b->a->kind != EX_IDENT) {
            return false;
        }
        return a->a->text && b->a->text && a->text && b->text &&
               strcmp(a->a->text, b->a->text) == 0 &&
               strcmp(a->text, b->text) == 0;
    }
    if (a->kind == EX_UNARY && b->kind == EX_UNARY && a->op == b->op) {
        return s_pat_expr_eq(a->a, b->a, st_ty);
    }
    if (a->kind == b->kind) {
        switch (a->kind) {
            case EX_INT:
            case EX_CHAR:
            case EX_WCHAR:
            case EX_BOOL:
            case EX_STRING:
            case EX_IDENT:
                return a->text && b->text && strcmp(a->text, b->text) == 0;
            default:
                break;
        }
    }
    return false;
}

static bool s_pat_eq(const SwitchArmPat *a, const SwitchArmPat *b,
                     const AstType *st_ty)
{
    if (a->is_range || b->is_range) {
        if (!a->is_range || !b->is_range) return false;
        if (a->is_inclusive != b->is_inclusive) return false;
        if (a->is_open_low != b->is_open_low) return false;
        if (a->is_open_low) return s_pat_expr_eq(a->hi, b->hi, st_ty);
        return s_pat_expr_eq(a->lo, b->lo, st_ty) &&
               s_pat_expr_eq(a->hi, b->hi, st_ty);
    }
    return s_pat_expr_eq(a->lo, b->lo, st_ty);
}

void s_check_switch_dups(Sema *s, const SwitchArm *arms, size_t arm_count,
                         const AstType *st_ty, SourceLoc sw_loc)
{
    bool seen_def = false;
    for (size_t i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i];
        if (arm->is_default) {
            if (seen_def) {
                SourceLoc loc = arm->body_expr
                                    ? arm->body_expr->loc
                                    : (arm->body_stmt ? arm->body_stmt->loc
                                                      : sw_loc);
                diag_error_hint(s->diag, loc,
                                "keep only one 'default' arm in a switch",
                                "duplicate 'default' arm in switch");
            }
            seen_def = true;
            continue;
        }
        for (size_t j = 0; j < arm->pat_count; ++j) {
            const SwitchArmPat *pt = &arm->pats[j];
            bool dup = false;
            for (size_t pi = 0; pi <= i && !dup; ++pi) {
                const SwitchArm *prev = &arms[pi];
                if (prev->is_default) continue;
                if (pi < i && prev->guard) continue;
                size_t pmax = (pi == i) ? j : prev->pat_count;
                for (size_t pj = 0; pj < pmax; ++pj) {
                    if (s_pat_eq(&prev->pats[pj], pt, st_ty)) {
                        SourceLoc loc = pt->lo
                                            ? pt->lo->loc
                                            : (pt->hi ? pt->hi->loc : sw_loc);
                        diag_error_hint(
                            s->diag, loc,
                            "remove or merge the duplicate switch arm "
                            "(or add an 'if' guard to the earlier arm)",
                            "duplicate pattern in switch");
                        dup = true;
                        break;
                    }
                }
            }
        }
    }
}

AstType *s_check_interp(Sema *s, AstExpr *e, AstType *expected)
{
    for (size_t i = 0; i < e->part_count; ++i) {
        if (e->parts[i].expr) {
            s_check_expr(s, e->parts[i].expr, NULL);
        }
    }
    if (s->in_interp_call) {
        if (e->is_wide) {
            s->usage->headers |= STD_WCHAR;
            s->usage->rt_wstr = true;
            return s_make_type(s, TY_WSTR, e->loc);
        }
        s->usage->headers |= STD_STDIO;
        s->usage->rt_str = true;
        return s_make_type(s, TY_STR, e->loc);
    }
    if (e->is_wide) {
        diag_error_hint(s->diag, e->loc,
                        "use wfmt_buf(wbuf, L\"...\") or wprintln(L\"...\")",
                        "standalone wide interpolated strings are disallowed");
        s->usage->headers |= STD_WCHAR;
        s->usage->rt_wstr = true;
        return s_make_type(s, TY_WSTR, e->loc);
    }
    (void)expected;
    s->usage->rt_str = true;
    s->usage->rt_str_own = true;
    s->usage->rt_str_fmt = true;
    s->usage->rt_trap = true;
    s->usage->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                         STD_STRING | STD_STDBOOL | STD_STDARG;
    return s_make_type(s, TY_STR, e->loc);
}

void s_check_stmt(Sema *s, AstStmt *st)
{
    if (!st) return;
    switch (st->kind) {
        case ST_EMPTY:
        case ST_BREAK:
        case ST_CONTINUE:
        case ST_GOTO:
            break;
        case ST_BLOCK:
            s_push_scope(s);
            for (size_t i = 0; i < st->stmt_count; ++i) {
                s_check_stmt(s, st->stmts[i]);
            }
            s_pop_scope(s);
            break;
        case ST_VAR:
            if (st->var_type) st->var_type = s_resolve_type(s, st->var_type);
            std_mark_type(s->usage, st->var_type);
            if (st->var_type && st->var_type->kind == TY_SLICE) {
                std_req_slice(s->usage, s->arena, st->var_type->base);
            }
            if (st->var_type && st->var_type->kind == TY_RESULT) {
                std_req_result(s->usage, s->arena, st->var_type->base);
            }
            if (st->var_type && st->var_type->kind == TY_MAP) {
                std_req_map(s->usage, s->arena, st->var_type->base,
                            st->var_type->val_ty);
                if (!st->var_type->is_const && !st->is_const) {
                    st->is_map_local = true;
                }
            }
            if (st->var_type && st->var_type->kind == TY_STR) {
                if (!st->is_static) st->is_str_local = true;
            }
            if (st->init_expr) {
                AstType *rt = s_check_expr(s, st->init_expr, st->var_type);
                if (st->var_type && st->var_type->kind == TY_MAP && rt &&
                    rt->kind == TY_MAP && st->init_expr->kind != EX_MAP_LIT &&
                    st->init_expr->kind != EX_COMPOUND &&
                    st->init_expr->kind != EX_CALL) {
                    st->is_map_clone = true;
                }
                if (st->var_type && st->var_type->kind == TY_STR && rt &&
                    rt->kind == TY_STR &&
                    (st->init_expr->kind == EX_IDENT ||
                     st->init_expr->kind == EX_MEMBER ||
                     st->init_expr->kind == EX_INDEX)) {
                    st->is_str_clone = true;
                }
                if (rt && rt->kind == TY_RESULT &&
                    (!st->var_type || st->var_type->kind != TY_RESULT)) {
                    s->usage->rt_trap = true;
                }
            }
            s_add_sym(s, s->scope, SYM_VAR, st->name, st->var_type, NULL);
            break;
        case ST_EXPR:
            if (st->expr) {
                AstType *et = s_check_expr(s, st->expr, NULL);
                if (et && et->kind == TY_RESULT &&
                    st->expr->kind != EX_CATCH) {
                    st->is_unhandled_res = true;
                    s->usage->rt_trap = true;
                }
            }
            break;
        case ST_IF:
            s_check_expr(s, st->expr, NULL);
            s_check_stmt(s, st->then_stmt);
            s_check_stmt(s, st->else_stmt);
            break;
        case ST_GUARD:
            s_check_expr(s, st->expr, NULL);
            s_check_stmt(s, st->else_stmt);
            if (!s_stmt_always_exits(st->else_stmt)) {
                diag_error_hint(s->diag, st->loc,
                                "end with return, fail, break, continue, "
                                "exit(...), or todo()",
                                "'guard' else block must exit enclosing scope");
            }
            break;
        case ST_DEFER:
            s_check_stmt(s, st->then_stmt);
            break;
        case ST_RETURN:
            if (st->expr) {
                AstType *exp = (s->cur_fn && s->cur_fn->ty &&
                                s->cur_fn->ty->kind == TY_RESULT)
                                   ? s->cur_fn->ty->base
                                   : (s->cur_fn ? s->cur_fn->ty : NULL);
                s_check_expr(s, st->expr, exp);
            }
            break;
        case ST_FAIL:
            if (!s->cur_fn || !s->cur_fn->ty ||
                s->cur_fn->ty->kind != TY_RESULT) {
                diag_error_hint(s->diag, st->loc,
                                "add '!' to the function return type",
                                "'fail' is only valid inside a T! function");
            }
            if (st->expr) {
                s_check_expr(s, st->expr, NULL);
            }
            break;
        case ST_WHILE:
            s_check_expr(s, st->expr, NULL);
            s->loop_depth++;
            s_check_stmt(s, st->then_stmt);
            s->loop_depth--;
            break;
        case ST_DO_WHILE:
            s->loop_depth++;
            s_check_stmt(s, st->then_stmt);
            s->loop_depth--;
            s_check_expr(s, st->expr, NULL);
            break;
        case ST_LABEL:
            s_check_stmt(s, st->then_stmt);
            break;
        case ST_FOR_C:
            s_push_scope(s);
            if (st->init_stmt) s_check_stmt(s, st->init_stmt);
            if (st->init_expr) s_check_expr(s, st->init_expr, NULL);
            if (st->cond_expr) s_check_expr(s, st->cond_expr, NULL);
            if (st->step_expr) s_check_expr(s, st->step_expr, NULL);
            s->loop_depth++;
            s_check_stmt(s, st->then_stmt);
            s->loop_depth--;
            s_pop_scope(s);
            break;
        case ST_FOR_RANGE:
            s_push_scope(s);
            std_mark_type(s->usage, st->var_type);
            s_check_expr(s, st->init_expr, st->var_type);
            s_check_expr(s, st->cond_expr, st->var_type);
            s_add_sym(s, s->scope, SYM_VAR, st->name, st->var_type, NULL);
            s->loop_depth++;
            s_check_stmt(s, st->then_stmt);
            s->loop_depth--;
            s_pop_scope(s);
            break;
        case ST_FOR_SLICE:
            s_push_scope(s);
            s_check_expr(s, st->expr, NULL);
            std_mark_type(s->usage, st->var_type);
            s_add_sym(s, s->scope, SYM_VAR, st->name, st->var_type, NULL);
            if (st->name2) {
                std_mark_type(s->usage, st->var_type2);
                s_add_sym(s, s->scope, SYM_VAR, st->name2,
                          st->var_type2, NULL);
            }
            s->loop_depth++;
            s_check_stmt(s, st->then_stmt);
            s->loop_depth--;
            s_pop_scope(s);
            break;
        case ST_SWITCH_C: {
            AstType *st_ty = s_check_expr(s, st->expr, NULL);
            for (size_t i = 0; i < st->case_count; ++i) {
                if (st->cases[i].val) {
                    s_check_expr(s, st->cases[i].val, st_ty);
                }
                for (size_t j = 0; j < st->cases[i].stmt_count; ++j) {
                    s_check_stmt(s, st->cases[i].stmts[j]);
                }
            }
            break;
        }
        case ST_SWITCH_PAT: {
            AstType *st_ty = s_check_expr(s, st->expr, NULL);
            if (st_ty && st_ty->kind == TY_STR) {
                s->usage->rt_str = true;
                s->usage->rt_str_eq = true;
                s->usage->headers |= STD_STRING | STD_STDBOOL;
            } else if (st_ty && st_ty->kind == TY_WSTR) {
                s->usage->rt_wstr = true;
                s->usage->rt_wstr_eq = true;
                s->usage->headers |= STD_STRING | STD_STDBOOL;
            }
            for (size_t i = 0; i < st->arm_count; ++i) {
                SwitchArm *arm = &st->arms[i];
                s_push_scope(s);
                for (size_t j = 0; j < arm->pat_count; ++j) {
                    if (arm->pats[j].lo) {
                        s_check_expr(s, arm->pats[j].lo, st_ty);
                    }
                    if (arm->pats[j].hi) {
                        s_check_expr(s, arm->pats[j].hi, st_ty);
                    }
                    if (arm->pats[j].bind_name) {
                        s_add_sym(s, s->scope, SYM_VAR,
                                  arm->pats[j].bind_name,
                                  arm->pats[j].bind_type, NULL);
                    }
                }
                if (arm->guard) s_check_expr(s, arm->guard, NULL);
                if (arm->body_stmt) s_check_stmt(s, arm->body_stmt);
                if (arm->body_expr) s_check_expr(s, arm->body_expr, NULL);
                s_pop_scope(s);
            }
            s_check_switch_dups(s, st->arms, st->arm_count, st_ty, st->loc);
            break;
        }
        case ST_STATIC_ASSERT:
            if (st->expr) s_check_expr(s, st->expr, NULL);
            break;
        case ST_PREPROC:
            break;
    }
}
