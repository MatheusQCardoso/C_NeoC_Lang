/* NeoC self-hosted AST cloning and type substitution */

include "sema_types"

AstType *nc_s_subst_type(Sema *s, const AstType *ty,
                         const char *const *tparams,
                         AstType *const *targs, usize n) {
    if (ty == nil) return nil
    if (ty->kind == .TY_NAMED && ty->name != nil && ty->type_arg_count == 0) {
        for (usize i = 0; i < n; ++i) {
            if (strcmp(ty->name, tparams[i]) == 0) {
                AstType *cp = (AstType *)nc_arena_alloc(
                    s->arena, sizeof(AstType))
                *cp = *targs[i]
                if (ty->is_const) cp->is_const = true
                if (ty->is_volatile) cp->is_volatile = true
                return cp
            }
        }
    }
    AstType *out = (AstType *)nc_arena_alloc(s->arena, sizeof(AstType))
    *out = *ty
    if (ty->base != nil) {
        out->base = nc_s_subst_type(s, ty->base, tparams, targs, n)
    }
    if (ty->kind == .TY_MAP && ty->val_ty != nil) {
        out->val_ty = nc_s_subst_type(s, ty->val_ty, tparams, targs, n)
    } else if (ty->kind == .TY_FN && ty->param_count > 0) {
        out->params = (AstType **)nc_arena_alloc(
            s->arena, ty->param_count * sizeof(AstType *))
        for (usize i = 0; i < ty->param_count; ++i) {
            out->params[i] = nc_s_subst_type(
                s, ty->params[i], tparams, targs, n)
        }
    } else if (ty->kind == .TY_NAMED && ty->type_arg_count > 0) {
        out->type_args = (AstType **)nc_arena_alloc(
            s->arena, ty->type_arg_count * sizeof(AstType *))
        for (usize i = 0; i < ty->type_arg_count; ++i) {
            out->type_args[i] = nc_s_subst_type(
                s, ty->type_args[i], tparams, targs, n)
        }
        nc_s_resolve_type(s, out)
    }
    return out
}

static SwitchArm *nc_clone_arms(Sema *s, const SwitchArm *src, usize cnt,
                                const char *const *tp, AstType *const *ta,
                                usize n) {
    SwitchArm *dst = (SwitchArm *)nc_arena_alloc(
        s->arena, cnt * sizeof(SwitchArm))
    for (usize i = 0; i < cnt; ++i) {
        dst[i] = src[i]
        if (src[i].pat_count > 0) {
            usize pc = src[i].pat_count
            dst[i].pats = (SwitchArmPat *)nc_arena_alloc(
                s->arena, pc * sizeof(SwitchArmPat))
            for (usize j = 0; j < pc; ++j) {
                dst[i].pats[j] = src[i].pats[j]
                dst[i].pats[j].lo = nc_s_clone_expr(
                    s, src[i].pats[j].lo, tp, ta, n)
                dst[i].pats[j].hi = nc_s_clone_expr(
                    s, src[i].pats[j].hi, tp, ta, n)
                dst[i].pats[j].pat_type = nc_s_subst_type(
                    s, src[i].pats[j].pat_type, tp, ta, n)
                dst[i].pats[j].bind_type = nc_s_subst_type(
                    s, src[i].pats[j].bind_type, tp, ta, n)
            }
        }
        dst[i].guard_expr = nc_s_clone_expr(
            s, src[i].guard_expr, tp, ta, n)
        dst[i].body_expr = nc_s_clone_expr(s, src[i].body_expr, tp, ta, n)
        dst[i].body_stmt = nc_s_clone_stmt(s, src[i].body_stmt, tp, ta, n)
    }
    return dst
}

AstExpr *nc_s_clone_expr(Sema *s, const AstExpr *ex,
                         const char *const *tp, AstType *const *ta, usize n) {
    if (ex == nil) return nil
    AstExpr *out = (AstExpr *)nc_arena_alloc(s->arena, sizeof(AstExpr))
    *out = *ex
    out->ty = nil
    out->resolved_fn = nil
    out->resolved_decl = nil
    if (ex->target_type != nil) {
        out->target_type = nc_s_subst_type(s, ex->target_type, tp, ta, n)
    }
    out->a = nc_s_clone_expr(s, ex->a, tp, ta, n)
    switch (ex->kind) {
        case .EX_BINARY:
        case .EX_TERNARY:
        case .EX_SLICE:
        case .EX_INDEX:
        case .EX_IN_RANGE:
            out->b = nc_s_clone_expr(s, ex->b, tp, ta, n)
            out->c = nc_s_clone_expr(s, ex->c, tp, ta, n)
            break
        case .EX_CALL:
        case .EX_ALLOC:
            if (ex->arg_count > 0) {
                out->args = (AstExpr **)nc_arena_alloc(
                    s->arena, ex->arg_count * sizeof(AstExpr *))
                for (usize i = 0; i < ex->arg_count; ++i) {
                    out->args[i] = nc_s_clone_expr(s, ex->args[i], tp, ta, n)
                }
            }
            if (ex->type_arg_count > 0) {
                out->type_args = (AstType **)nc_arena_alloc(
                    s->arena, ex->type_arg_count * sizeof(AstType *))
                for (usize i = 0; i < ex->type_arg_count; ++i) {
                    out->type_args[i] = nc_s_subst_type(
                        s, ex->type_args[i], tp, ta, n)
                }
            }
            break
        case .EX_COMPOUND:
        case .EX_MAP_LIT:
            if (ex->init_count > 0) {
                out->inits = (InitItem *)nc_arena_alloc(
                    s->arena, ex->init_count * sizeof(InitItem))
                for (usize i = 0; i < ex->init_count; ++i) {
                    out->inits[i] = ex->inits[i]
                    out->inits[i].index_expr = nc_s_clone_expr(
                        s, ex->inits[i].index_expr, tp, ta, n)
                    out->inits[i].value = nc_s_clone_expr(
                        s, ex->inits[i].value, tp, ta, n)
                }
            }
            break
        case .EX_INTERP:
            if (ex->part_count > 0) {
                out->parts = (InterpPart *)nc_arena_alloc(
                    s->arena, ex->part_count * sizeof(InterpPart))
                for (usize i = 0; i < ex->part_count; ++i) {
                    out->parts[i] = ex->parts[i]
                    out->parts[i].expr = nc_s_clone_expr(
                        s, ex->parts[i].expr, tp, ta, n)
                }
            }
            break
        case .EX_SWITCH:
        case .EX_COMPTIME_SWITCH:
            if (ex->arm_count > 0) {
                out->arms = nc_clone_arms(s, ex->arms, ex->arm_count,
                                          tp, ta, n)
            }
            break
        case .EX_CATCH:
            out->catch_clause.err_type = nc_s_subst_type(
                s, ex->catch_clause.err_type, tp, ta, n)
            out->catch_clause.fallback_expr = nc_s_clone_expr(
                s, ex->catch_clause.fallback_expr, tp, ta, n)
            out->catch_clause.handler_stmt = nc_s_clone_stmt(
                s, ex->catch_clause.handler_stmt, tp, ta, n)
            break
        default:
            break
    }
    return out
}

AstStmt *nc_s_clone_stmt(Sema *s, const AstStmt *st,
                         const char *const *tp, AstType *const *ta, usize n) {
    if (st == nil) return nil
    AstStmt *out = (AstStmt *)nc_arena_alloc(s->arena, sizeof(AstStmt))
    *out = *st
    out->var_type = nc_s_subst_type(s, st->var_type, tp, ta, n)
    out->expr = nc_s_clone_expr(s, st->expr, tp, ta, n)
    out->then_stmt = nc_s_clone_stmt(s, st->then_stmt, tp, ta, n)
    switch (st->kind) {
        case .ST_BLOCK:
            if (st->stmt_count > 0) {
                out->stmts = (AstStmt **)nc_arena_alloc(
                    s->arena, st->stmt_count * sizeof(AstStmt *))
                for (usize i = 0; i < st->stmt_count; ++i) {
                    out->stmts[i] = nc_s_clone_stmt(
                        s, st->stmts[i], tp, ta, n)
                }
            }
            break
        case .ST_IF:
        case .ST_GUARD:
            out->else_stmt = nc_s_clone_stmt(s, st->else_stmt, tp, ta, n)
            break
        case .ST_FOR_SLICE:
            out->var_type2 = nc_s_subst_type(s, st->var_type2, tp, ta, n)
            break
        case .ST_VAR:
        case .ST_FOR_C:
        case .ST_FOR_RANGE:
            out->init_expr = nc_s_clone_expr(s, st->init_expr, tp, ta, n)
            out->cond_expr = nc_s_clone_expr(s, st->cond_expr, tp, ta, n)
            out->step_expr = nc_s_clone_expr(s, st->step_expr, tp, ta, n)
            out->init_stmt = nc_s_clone_stmt(s, st->init_stmt, tp, ta, n)
            break
        case .ST_SWITCH_PAT:
            if (st->arm_count > 0) {
                out->arms = nc_clone_arms(s, st->arms, st->arm_count,
                                          tp, ta, n)
            }
            break
        case .ST_SWITCH_C:
            if (st->case_count > 0) {
                out->cases = (CaseItem *)nc_arena_alloc(
                    s->arena, st->case_count * sizeof(CaseItem))
                for (usize i = 0; i < st->case_count; ++i) {
                    out->cases[i] = st->cases[i]
                    out->cases[i].val = nc_s_clone_expr(
                        s, st->cases[i].val, tp, ta, n)
                    if (st->cases[i].stmt_count > 0) {
                        usize sc = st->cases[i].stmt_count
                        out->cases[i].stmts = (AstStmt **)nc_arena_alloc(
                            s->arena, sc * sizeof(AstStmt *))
                        for (usize j = 0; j < sc; ++j) {
                            out->cases[i].stmts[j] = nc_s_clone_stmt(
                                s, st->cases[i].stmts[j], tp, ta, n)
                        }
                    }
                }
            }
            break
        default:
            break
    }
    return out
}
