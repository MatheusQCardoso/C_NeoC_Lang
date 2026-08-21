/* NeoC self-hosted statement and pattern checking */

include "sema_types"

static bool nc_expr_is_exit_call(const AstExpr *e) {
    if (e == nil) return false
    if (e->kind == .EX_TODO) return true
    if (e->kind == .EX_CALL && e->a != nil && e->a->kind == .EX_IDENT &&
        e->a->text != nil) {
        return strcmp(e->a->text, "exit") == 0 ||
               strcmp(e->a->text, "abort") == 0
    }
    return false
}

bool nc_s_stmt_always_exits(const AstStmt *st) {
    if (st == nil) return false
    switch (st->kind) {
        case .ST_RETURN:
        case .ST_FAIL:
        case .ST_BREAK:
        case .ST_CONTINUE:
        case .ST_GOTO:
            return true
        case .ST_EXPR:
            return nc_expr_is_exit_call(st->expr)
        case .ST_BLOCK:
            for (usize i = 0; i < st->stmt_count; ++i) {
                if (nc_s_stmt_always_exits(st->stmts[i])) return true
            }
            return false
        case .ST_IF:
            return st->else_stmt != nil &&
                   nc_s_stmt_always_exits(st->then_stmt) &&
                   nc_s_stmt_always_exits(st->else_stmt)
        default:
            return false
    }
}

static bool nc_member_eq_enum_lit(const AstExpr *mem, const AstExpr *lit,
                                  const AstType *st_ty) {
    if (mem == nil || lit == nil || mem->kind != .EX_MEMBER ||
        !mem->is_static_ref) return false
    if (lit->kind != .EX_ENUM_LIT || mem->a == nil ||
        mem->a->kind != .EX_IDENT) return false
    if (st_ty == nil || st_ty->name == nil || mem->a->text == nil ||
        mem->text == nil || lit->text == nil) return false
    return strcmp(mem->a->text, st_ty->name) == 0 &&
           strcmp(mem->text, lit->text) == 0
}

static bool nc_pat_expr_eq(const AstExpr *a, const AstExpr *b,
                           const AstType *st_ty) {
    if (a == nil || b == nil) return false
    if (a->kind == .EX_ENUM_LIT && b->kind == .EX_ENUM_LIT) {
        return a->text != nil && b->text != nil &&
               strcmp(a->text, b->text) == 0
    }
    if (nc_member_eq_enum_lit(a, b, st_ty) ||
        nc_member_eq_enum_lit(b, a, st_ty)) return true
    if (a->kind == .EX_MEMBER && b->kind == .EX_MEMBER &&
        a->is_static_ref && b->is_static_ref) {
        if (a->a == nil || b->a == nil || a->a->kind != .EX_IDENT ||
            b->a->kind != .EX_IDENT) return false
        return a->a->text != nil && b->a->text != nil && a->text != nil &&
               b->text != nil && strcmp(a->a->text, b->a->text) == 0 &&
               strcmp(a->text, b->text) == 0
    }
    if (a->kind == .EX_UNARY && b->kind == .EX_UNARY && a->op == b->op) {
        return nc_pat_expr_eq(a->a, b->a, st_ty)
    }
    if (a->kind == b->kind) {
        switch (a->kind) {
            case .EX_INT: case .EX_CHAR: case .EX_WCHAR:
            case .EX_BOOL: case .EX_STRING: case .EX_IDENT:
                return a->text != nil && b->text != nil &&
                       strcmp(a->text, b->text) == 0
            default: break
        }
    }
    return false
}

static bool nc_pat_eq(const SwitchArmPat *a, const SwitchArmPat *b,
                      const AstType *st_ty) {
    if (a->is_range || b->is_range) {
        if (!a->is_range || !b->is_range) return false
        if (a->is_inclusive != b->is_inclusive) return false
        if (a->is_open_low != b->is_open_low) return false
        if (a->is_open_low) return nc_pat_expr_eq(a->hi, b->hi, st_ty)
        return nc_pat_expr_eq(a->lo, b->lo, st_ty) &&
               nc_pat_expr_eq(a->hi, b->hi, st_ty)
    }
    return nc_pat_expr_eq(a->lo, b->lo, st_ty)
}

void nc_s_check_switch_dups(Sema *s, const SwitchArm *arms, usize arm_count,
                            const AstType *st_ty, SourceLoc sw_loc) {
    bool seen_def = false
    for (usize i = 0; i < arm_count; ++i) {
        const SwitchArm *arm = &arms[i]
        if (arm->is_default) {
            if (seen_def) {
                SourceLoc loc = sw_loc
                if (arm->body_expr != nil) loc = arm->body_expr->loc
                else if (arm->body_stmt != nil) loc = arm->body_stmt->loc
                nc_diag_error_hint(s->diag, loc,
                                   "keep only one 'default' arm in a switch",
                                   "duplicate 'default' arm in switch")
            }
            seen_def = true
            continue
        }
        for (usize j = 0; j < arm->pat_count; ++j) {
            const SwitchArmPat *pt = &arm->pats[j]
            bool dup = false
            for (usize pi = 0; pi <= i && !dup; ++pi) {
                const SwitchArm *prev = &arms[pi]
                if (prev->is_default) continue
                if (pi < i && prev->guard_expr != nil) continue
                usize pmax = (pi == i) ? j : prev->pat_count
                for (usize pj = 0; pj < pmax; ++pj) {
                    if (nc_pat_eq(&prev->pats[pj], pt, st_ty)) {
                        SourceLoc loc = sw_loc
                        if (pt->lo != nil) loc = pt->lo->loc
                        else if (pt->hi != nil) loc = pt->hi->loc
                        nc_diag_error_hint(
                            s->diag, loc,
                            "remove or merge the duplicate switch arm",
                            "duplicate pattern in switch")
                        dup = true
                        break
                    }
                }
            }
        }
    }
}

bool nc_ex_is_pure_str_interp(const AstExpr *ex) {
    if (ex == nil || ex->kind != .EX_INTERP || ex->is_wide) return false
    for (usize i = 0; i < ex->part_count; ++i) {
        const AstExpr *se = ex->parts[i].expr
        if (se != nil && (se->ty == nil || se->ty->kind != .TY_STR)) {
            return false
        }
    }
    return true
}

AstType *nc_s_check_interp(Sema *s, AstExpr *e, AstType *_) {
    for (usize i = 0; i < e->part_count; ++i) {
        if (e->parts[i].expr != nil) {
            nc_s_check_expr(s, e->parts[i].expr, nil)
        }
    }
    if (s->in_interp_call) {
        if (e->is_wide) {
            s->usage->headers |= NC_STD_WCHAR
            s->usage->rt_wstr = true
            return nc_s_make_type(s, .TY_WSTR, e->loc)
        }
        s->usage->headers |= NC_STD_STDIO
        s->usage->rt_str = true
        return nc_s_make_type(s, .TY_STR, e->loc)
    }
    if (e->is_wide) {
        nc_diag_error_hint(
            s->diag, e->loc,
            "use wfmt_buf(wbuf, L\"...\") or wprintln(L\"...\")",
            "standalone wide interpolated strings are disallowed")
        s->usage->headers |= NC_STD_WCHAR
        s->usage->rt_wstr = true
        return nc_s_make_type(s, .TY_WSTR, e->loc)
    }
    s->usage->rt_str = true
    s->usage->rt_str_own = true
    s->usage->rt_trap = true
    if (nc_ex_is_pure_str_interp(e)) {
        s->usage->rt_str_cat = true
        s->usage->headers |= NC_STD_STDIO | NC_STD_STDLIB | NC_STD_STDINT |
                             NC_STD_STDDEF | NC_STD_STRING | NC_STD_STDBOOL
    } else {
        s->usage->rt_str_fmt = true
        s->usage->headers |= NC_STD_STDIO | NC_STD_STDLIB | NC_STD_STDINT |
                             NC_STD_STDDEF | NC_STD_STRING | NC_STD_STDBOOL |
                             NC_STD_STDARG
    }
    return nc_s_make_type(s, .TY_STR, e->loc)
}

TypeKind nc_s_int_lit_kind(const char *s, usize len) {
    if (s == nil || len < 2) return .TY_I32
    if (len >= 5 && memcmp(s + len - 5, "usize", 5) == 0) return .TY_USIZE
    if (len >= 5 && memcmp(s + len - 5, "isize", 5) == 0) return .TY_ISIZE
    if (len >= 3) {
        const char *p = s + len - 3
        if (memcmp(p, "i16", 3) == 0) return .TY_I16
        if (memcmp(p, "i32", 3) == 0) return .TY_I32
        if (memcmp(p, "i64", 3) == 0) return .TY_I64
        if (memcmp(p, "u16", 3) == 0) return .TY_U16
        if (memcmp(p, "u32", 3) == 0) return .TY_U32
        if (memcmp(p, "u64", 3) == 0) return .TY_U64
    }
    const char *p = s + len - 2
    if (memcmp(p, "i8", 2) == 0) return .TY_I8
    if (memcmp(p, "u8", 2) == 0) return .TY_U8
    return .TY_I32
}

u32 nc_s_sat_bit(TypeKind k) {
    switch (k) {
        case .TY_I8: return 1u << 0
        case .TY_I16: return 1u << 1
        case .TY_I32: return 1u << 2
        case .TY_I64: return 1u << 3
        case .TY_ISIZE: return 1u << 4
        case .TY_U8: return 1u << 5
        case .TY_U16: return 1u << 6
        case .TY_U32: return 1u << 7
        case .TY_U64: return 1u << 8
        case .TY_USIZE: return 1u << 9
        default: return 1u << 2
    }
}

void nc_s_check_const_mut(Sema *s, const AstExpr *lhs, SourceLoc loc) {
    if (lhs == nil) return
    if (lhs->kind == .EX_IDENT && lhs->text != nil) {
        if (lhs->text[0] == '_' && lhs->text[1] == '\0') return
        if (strcmp(lhs->text, "self") == 0 && s->cur_fn != nil &&
            s->cur_fn->owner_type != nil && s->cur_fn->owner_ty == nil) {
            return
        }
        Symbol *sym = nc_s_lookup(s, lhs->text)
        if (sym != nil && sym->kind == .SYM_VAR &&
            (sym->is_const || (sym->ty != nil && sym->ty->is_const))) {
            nc_diag_error_hintf(
                s->diag, loc,
                "remove 'const' from the declaration to allow mutation",
                "cannot mutate 'const' value '%s'", lhs->text)
        }
    } else if (lhs->kind == .EX_UNARY && lhs->op == .TOK_STAR) {
        if (lhs->a != nil && lhs->a->ty != nil && lhs->a->ty->kind == .TY_PTR &&
            lhs->a->ty->base != nil && lhs->a->ty->base->is_const) {
            nc_diag_error_hint(
                s->diag, loc,
                "use a pointer to a mutable type instead",
                "cannot mutate through pointer to 'const'")
        }
    } else if (lhs->kind == .EX_INDEX && lhs->a != nil && lhs->a->ty != nil) {
        AstType *bt = lhs->a->ty
        if ((bt->kind == .TY_SLICE || bt->kind == .TY_ARRAY ||
             bt->kind == .TY_PTR) && bt->base != nil && bt->base->is_const) {
            nc_diag_error_hint(s->diag, loc,
                               "use a mutable element type instead",
                               "cannot mutate 'const' element")
        } else if (bt->kind == .TY_STR) {
            nc_diag_error_hint(
                s->diag, loc,
                "use push_str/push_char or a u8[] buffer",
                "cannot mutate bytes of 'str' via index")
        } else if (bt->kind == .TY_MAP) {
            nc_s_check_const_mut(s, lhs->a, loc)
        }
    } else if (lhs->kind == .EX_MEMBER && lhs->a != nil) {
        if (lhs->is_arrow) {
            if (lhs->a->ty != nil && lhs->a->ty->kind == .TY_PTR &&
                lhs->a->ty->base != nil && lhs->a->ty->base->is_const) {
                nc_diag_error_hint(
                    s->diag, loc,
                    "use a pointer to a mutable struct instead",
                    "cannot mutate field through pointer to 'const'")
            }
        } else {
            nc_s_check_const_mut(s, lhs->a, loc)
        }
    }
}

void nc_s_bind_switch_pat(Sema *s, const AstType *st_ty,
                          const SwitchArmPat *pat) {
    AstDecl *tu = nc_s_resolve_type_decl(s, st_ty)
    if (tu != nil && tu->kind == .DK_TAGGED_UNION && pat->lo != nil &&
        pat->lo->kind == .EX_ENUM_LIT && pat->bind_count > 0) {
        for (usize k = 0; k < tu->item_count; ++k) {
            if (strcmp(tu->items[k].name, pat->lo->text) == 0) {
                if (pat->bind_count != tu->items[k].payload_count) {
                    nc_diag_errorf(
                        s->diag, pat->lo->loc,
                        "variant '.%s' expects %zu binding(s), got %zu",
                        pat->lo->text, tu->items[k].payload_count,
                        pat->bind_count)
                }
                break
            }
        }
    }
    if (pat->bind_count > 0) {
        for (usize k = 0; k < pat->bind_count; ++k) {
            nc_s_add_sym(s, s->scope, .SYM_VAR,
                         pat->bind_names[k], pat->bind_types[k], nil)
        }
    } else if (pat->bind_name != nil) {
        nc_s_add_sym(s, s->scope, .SYM_VAR,
                     pat->bind_name, pat->bind_type, nil)
    }
}

void nc_s_check_stmt(Sema *s, AstStmt *st) {
    if (st == nil) return
    switch (st->kind) {
        case .ST_EMPTY: case .ST_BREAK: case .ST_CONTINUE: case .ST_GOTO:
            break
        case .ST_BLOCK:
            nc_s_push_scope(s)
            for (usize i = 0; i < st->stmt_count; ++i) {
                nc_s_check_stmt(s, st->stmts[i])
            }
            nc_s_pop_scope(s)
            break
        case .ST_VAR:
            if (st->var_type != nil) {
                st->var_type = nc_s_resolve_type(s, st->var_type)
            }
            nc_std_mark_type(s->usage, st->var_type)
            if (st->var_type != nil && st->var_type->kind == .TY_SLICE) {
                nc_std_req_slice(s->usage, s->arena, st->var_type->base)
            }
            if (st->var_type != nil && st->var_type->kind == .TY_RESULT) {
                nc_std_req_result(s->usage, s->arena, st->var_type->base)
            }
            if (st->var_type != nil && st->var_type->kind == .TY_MAP) {
                nc_std_req_map(s->usage, s->arena, st->var_type->base,
                               st->var_type->val_ty)
                if (!st->var_type->is_const && !st->is_const) {
                    st->is_map_local = true
                }
            }
            if (st->var_type != nil && st->var_type->kind == .TY_STR) {
                if (!st->is_static) st->is_str_local = true
            }
            if (st->init_expr != nil) {
                AstType *rt = nc_s_check_expr(s, st->init_expr, st->var_type)
                if (st->var_type != nil && st->var_type->kind == .TY_MAP &&
                    rt != nil && rt->kind == .TY_MAP &&
                    st->init_expr->kind != .EX_MAP_LIT &&
                    st->init_expr->kind != .EX_COMPOUND &&
                    st->init_expr->kind != .EX_CALL) {
                    st->is_map_clone = true
                }
                if (st->var_type != nil && st->var_type->kind == .TY_STR &&
                    rt != nil && rt->kind == .TY_STR &&
                    (st->init_expr->kind == .EX_IDENT ||
                     st->init_expr->kind == .EX_MEMBER ||
                     st->init_expr->kind == .EX_INDEX ||
                     (st->init_expr->kind == .EX_UNARY &&
                      st->init_expr->op == .TOK_STAR))) {
                    st->is_str_clone = true
                }
                if (rt != nil && rt->kind == .TY_RESULT &&
                    (st->var_type == nil ||
                     st->var_type->kind != .TY_RESULT)) {
                    s->usage->rt_trap = true
                }
            }
            nc_s_add_sym(s, s->scope, .SYM_VAR, st->name, st->var_type, nil)
            break
        case .ST_EXPR:
            if (st->expr != nil) {
                AstType *et = nc_s_check_expr(s, st->expr, nil)
                if (et != nil && et->kind == .TY_RESULT &&
                    st->expr->kind != .EX_CATCH) {
                    st->is_unhandled_res = true
                    s->usage->rt_trap = true
                }
            }
            break
        case .ST_IF:
            nc_s_check_expr(s, st->expr, nil)
            nc_s_check_stmt(s, st->then_stmt)
            nc_s_check_stmt(s, st->else_stmt)
            break
        case .ST_GUARD:
            nc_s_check_expr(s, st->expr, nil)
            nc_s_check_stmt(s, st->else_stmt)
            if (!nc_s_stmt_always_exits(st->else_stmt)) {
                nc_diag_error_hint(
                    s->diag, st->loc,
                    "end with return, fail, break, continue, exit, or todo()",
                    "'guard' else block must exit enclosing scope")
            }
            break
        case .ST_DEFER:
            nc_s_check_stmt(s, st->then_stmt)
            break
        case .ST_RETURN:
            if (st->expr != nil) {
                AstType *exp = nil
                if (s->cur_fn != nil && s->cur_fn->ty != nil) {
                    if (s->cur_fn->ty->kind == .TY_RESULT) {
                        exp = s->cur_fn->ty->base
                    } else {
                        exp = s->cur_fn->ty
                    }
                }
                nc_s_check_expr(s, st->expr, exp)
            }
            break
        case .ST_FAIL:
            if (s->cur_fn == nil || s->cur_fn->ty == nil ||
                s->cur_fn->ty->kind != .TY_RESULT) {
                nc_diag_error_hint(
                    s->diag, st->loc,
                    "add '!' to the function return type",
                    "'fail' is only valid inside a T! function")
            }
            if (st->expr != nil) nc_s_check_expr(s, st->expr, nil)
            break
        case .ST_WHILE:
            nc_s_check_expr(s, st->expr, nil)
            s->loop_depth += 1
            nc_s_check_stmt(s, st->then_stmt)
            s->loop_depth -= 1
            break
        case .ST_DO_WHILE:
            s->loop_depth += 1
            nc_s_check_stmt(s, st->then_stmt)
            s->loop_depth -= 1
            nc_s_check_expr(s, st->expr, nil)
            break
        case .ST_LABEL:
            nc_s_check_stmt(s, st->then_stmt)
            break
        case .ST_FOR_C:
            nc_s_push_scope(s)
            if (st->init_stmt != nil) nc_s_check_stmt(s, st->init_stmt)
            if (st->init_expr != nil) nc_s_check_expr(s, st->init_expr, nil)
            if (st->cond_expr != nil) nc_s_check_expr(s, st->cond_expr, nil)
            if (st->step_expr != nil) nc_s_check_expr(s, st->step_expr, nil)
            s->loop_depth += 1
            nc_s_check_stmt(s, st->then_stmt)
            s->loop_depth -= 1
            nc_s_pop_scope(s)
            break
        case .ST_FOR_RANGE:
            nc_s_push_scope(s)
            nc_std_mark_type(s->usage, st->var_type)
            nc_s_check_expr(s, st->init_expr, st->var_type)
            nc_s_check_expr(s, st->cond_expr, st->var_type)
            nc_s_add_sym(s, s->scope, .SYM_VAR, st->name, st->var_type, nil)
            s->loop_depth += 1
            nc_s_check_stmt(s, st->then_stmt)
            s->loop_depth -= 1
            nc_s_pop_scope(s)
            break
        case .ST_FOR_SLICE:
            nc_s_push_scope(s)
            nc_s_check_expr(s, st->expr, nil)
            nc_std_mark_type(s->usage, st->var_type)
            nc_s_add_sym(s, s->scope, .SYM_VAR, st->name, st->var_type, nil)
            if (st->name2 != nil) {
                nc_std_mark_type(s->usage, st->var_type2)
                nc_s_add_sym(s, s->scope, .SYM_VAR, st->name2,
                             st->var_type2, nil)
            }
            s->loop_depth += 1
            nc_s_check_stmt(s, st->then_stmt)
            s->loop_depth -= 1
            nc_s_pop_scope(s)
            break
        case .ST_SWITCH_C: {
            AstType *st_ty = nc_s_check_expr(s, st->expr, nil)
            for (usize i = 0; i < st->case_count; ++i) {
                if (st->cases[i].val != nil) {
                    nc_s_check_expr(s, st->cases[i].val, st_ty)
                }
                for (usize j = 0; j < st->cases[i].stmt_count; ++j) {
                    nc_s_check_stmt(s, st->cases[i].stmts[j])
                }
            }
            break
        }
        case .ST_SWITCH_PAT: {
            AstType *st_ty = nc_s_check_expr(s, st->expr, nil)
            if (st_ty != nil && st_ty->kind == .TY_STR) {
                s->usage->rt_str = true
                s->usage->rt_str_eq = true
                s->usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
            } else if (st_ty != nil && st_ty->kind == .TY_WSTR) {
                s->usage->rt_wstr = true
                s->usage->rt_wstr_eq = true
                s->usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
            }
            for (usize i = 0; i < st->arm_count; ++i) {
                SwitchArm *arm = &st->arms[i]
                nc_s_push_scope(s)
                for (usize j = 0; j < arm->pat_count; ++j) {
                    if (arm->pats[j].lo != nil) {
                        nc_s_check_expr(s, arm->pats[j].lo, st_ty)
                    }
                    if (arm->pats[j].hi != nil) {
                        nc_s_check_expr(s, arm->pats[j].hi, st_ty)
                    }
                    nc_s_bind_switch_pat(s, st_ty, &arm->pats[j])
                }
                if (arm->guard_expr != nil) {
                    nc_s_check_expr(s, arm->guard_expr, nil)
                }
                if (arm->body_stmt != nil) {
                    nc_s_check_stmt(s, arm->body_stmt)
                }
                if (arm->body_expr != nil) {
                    nc_s_check_expr(s, arm->body_expr, nil)
                }
                nc_s_pop_scope(s)
            }
            nc_s_check_switch_dups(s, st->arms, st->arm_count, st_ty, st->loc)
            break
        }
        case .ST_STATIC_ASSERT:
            if (st->expr != nil) nc_s_check_expr(s, st->expr, nil)
            break
        case .ST_PREPROC:
            break
    }
}
