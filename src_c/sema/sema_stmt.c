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

bool ex_is_pure_str_interp(const AstExpr *ex)
{
    if (!ex || ex->kind != EX_INTERP || ex->is_wide) return false;
    for (size_t i = 0; i < ex->part_count; ++i) {
        const AstExpr *se = ex->parts[i].expr;
        if (se && (!se->ty || se->ty->kind != TY_STR)) return false;
    }
    return true;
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
    s->usage->rt_trap = true;
    if (ex_is_pure_str_interp(e)) {
        s->usage->rt_str_cat = true;
        s->usage->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                             STD_STRING | STD_STDBOOL;
    } else {
        s->usage->rt_str_fmt = true;
        s->usage->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                             STD_STRING | STD_STDBOOL | STD_STDARG;
    }
    return s_make_type(s, TY_STR, e->loc);
}

TypeKind s_int_lit_kind(const char *s, size_t len)
{
    if (!s || len < 2u) return TY_I32;
    if (len >= 5u && memcmp(s + len - 5u, "usize", 5u) == 0) return TY_USIZE;
    if (len >= 5u && memcmp(s + len - 5u, "isize", 5u) == 0) return TY_ISIZE;
    if (len >= 3u) {
        const char *p = s + len - 3u;
        if (memcmp(p, "i16", 3u) == 0) return TY_I16;
        if (memcmp(p, "i32", 3u) == 0) return TY_I32;
        if (memcmp(p, "i64", 3u) == 0) return TY_I64;
        if (memcmp(p, "u16", 3u) == 0) return TY_U16;
        if (memcmp(p, "u32", 3u) == 0) return TY_U32;
        if (memcmp(p, "u64", 3u) == 0) return TY_U64;
    }
    const char *p = s + len - 2u;
    if (memcmp(p, "i8", 2u) == 0) return TY_I8;
    if (memcmp(p, "u8", 2u) == 0) return TY_U8;
    return TY_I32;
}

uint32_t s_sat_bit(TypeKind k)
{
    switch (k) {
        case TY_I8:    return 1u << 0;
        case TY_I16:   return 1u << 1;
        case TY_I32:   return 1u << 2;
        case TY_I64:   return 1u << 3;
        case TY_ISIZE: return 1u << 4;
        case TY_U8:    return 1u << 5;
        case TY_U16:   return 1u << 6;
        case TY_U32:   return 1u << 7;
        case TY_U64:   return 1u << 8;
        case TY_USIZE: return 1u << 9;
        default:       return 1u << 2;
    }
}

void s_check_const_mut(Sema *s, const AstExpr *lhs, SourceLoc loc)
{
    if (!lhs) return;
    if (lhs->kind == EX_IDENT && lhs->text) {
        if (lhs->text[0] == '_' && lhs->text[1] == '\0') return;
        if (strcmp(lhs->text, "self") == 0 && s->cur_fn &&
            s->cur_fn->owner_type && !s->cur_fn->owner_ty) {
            return;
        }
        Symbol *sym = s_lookup(s, lhs->text);
        if (sym && sym->kind == SYM_VAR &&
            (sym->is_const || (sym->ty && sym->ty->is_const))) {
            diag_error_hint(
                s->diag, loc,
                "remove 'const' from the declaration to allow mutation",
                "cannot mutate 'const' value '%s'", lhs->text);
        }
    } else if (lhs->kind == EX_UNARY && lhs->op == TOK_STAR) {
        if (lhs->a && lhs->a->ty && lhs->a->ty->kind == TY_PTR &&
            lhs->a->ty->base && lhs->a->ty->base->is_const) {
            diag_error_hint(
                s->diag, loc,
                "use a pointer to a mutable type instead",
                "cannot mutate through pointer to 'const'");
        }
    } else if (lhs->kind == EX_INDEX && lhs->a && lhs->a->ty) {
        AstType *bt = lhs->a->ty;
        if ((bt->kind == TY_SLICE || bt->kind == TY_ARRAY ||
             bt->kind == TY_PTR) && bt->base && bt->base->is_const) {
            diag_error_hint(
                s->diag, loc,
                "use a mutable element type instead",
                "cannot mutate 'const' element");
        } else if (bt->kind == TY_STR) {
            diag_error_hint(
                s->diag, loc,
                "use push_str/push_char or a u8[] buffer to mutate bytes",
                "cannot mutate bytes of 'str' via index");
        } else if (bt->kind == TY_MAP) {
            s_check_const_mut(s, lhs->a, loc);
        }
    } else if (lhs->kind == EX_MEMBER && lhs->a) {
        if (lhs->is_arrow) {
            if (lhs->a->ty && lhs->a->ty->kind == TY_PTR &&
                lhs->a->ty->base && lhs->a->ty->base->is_const) {
                diag_error_hint(
                    s->diag, loc,
                    "use a pointer to a mutable struct instead",
                    "cannot mutate field through pointer to 'const'");
            }
        } else {
            s_check_const_mut(s, lhs->a, loc);
        }
    }
}

void s_bind_switch_pat(Sema *s, const AstType *st_ty,
                       const SwitchArmPat *pat)
{
    AstDecl *tu = s_resolve_type_decl(s, st_ty);
    if (tu && tu->kind == DK_TAGGED_UNION && pat->lo &&
        pat->lo->kind == EX_ENUM_LIT && pat->bind_count > 0u) {
        for (size_t k = 0; k < tu->item_count; ++k) {
            if (strcmp(tu->items[k].name, pat->lo->text) == 0) {
                if (pat->bind_count != tu->items[k].payload_count) {
                    diag_error(s->diag, pat->lo->loc,
                               "variant '.%s' expects %zu binding(s), "
                               "got %zu",
                               pat->lo->text, tu->items[k].payload_count,
                               pat->bind_count);
                }
                break;
            }
        }
    }
    if (pat->bind_count > 0u) {
        for (size_t k = 0; k < pat->bind_count; ++k) {
            s_add_sym(s, s->scope, SYM_VAR,
                      pat->bind_names[k], pat->bind_types[k], NULL);
        }
    } else if (pat->bind_name) {
        s_add_sym(s, s->scope, SYM_VAR,
                  pat->bind_name, pat->bind_type, NULL);
    }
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
                     st->init_expr->kind == EX_INDEX ||
                     (st->init_expr->kind == EX_UNARY &&
                      st->init_expr->op == TOK_STAR))) {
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
                    s_bind_switch_pat(s, st_ty, &arm->pats[j]);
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
