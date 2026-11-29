/* NeoC self-hosted extended expression type checking */

include "sema_types"

AstType *nc_s_check_compound(Sema *s, AstExpr *e, AstType *expected) {
    if (e->target_type != nil) {
        e->target_type = nc_s_resolve_type(s, e->target_type)
        nc_std_mark_type(s->usage, e->target_type)
    }
    AstType *res = (e->target_type != nil) ? e->target_type : expected
    AstDecl *sd = nil
    if (res != nil && res->kind == .TY_NAMED) {
        sd = nc_s_resolve_type_decl(s, res)
    }
    bool is_arr = (res != nil && res->kind == .TY_ARRAY && res->base != nil)
    for (usize i = 0; i < e->init_count; ++i) {
        AstType *fexp = nil
        if (is_arr) {
            fexp = res->base
        } else if (sd != nil && sd->kind == .DK_STRUCT) {
            if (e->inits[i].is_designator_field) {
                for (usize fi = 0; fi < sd->field_count; ++fi) {
                    if (strcmp(sd->fields[fi].name,
                               e->inits[i].field_name) == 0) {
                        fexp = sd->fields[fi].ty
                        break
                    }
                }
            } else if (i < sd->field_count) {
                fexp = sd->fields[i].ty
            }
        }
        nc_s_check_expr(s, e->inits[i].value, fexp)
    }
    if (sd != nil && sd->kind == .DK_STRUCT &&
        (e->init_count == 0 || e->inits[0].is_designator_field)) {
        usize add = 0
        for (usize fi = 0; fi < sd->field_count; ++fi) {
            if (sd->fields[fi].def_val == nil) continue
            bool present = false
            for (usize i = 0; i < e->init_count; ++i) {
                if (e->inits[i].is_designator_field &&
                    strcmp(e->inits[i].field_name,
                           sd->fields[fi].name) == 0) {
                    present = true
                    break
                }
            }
            if (!present) add += 1
        }
        if (add > 0) {
            usize orig = e->init_count
            usize nc = orig + add
            InitItem *ni = (InitItem *)nc_arena_alloc(
                s->arena, nc * sizeof(InitItem))
            if (orig > 0) memcpy(ni, e->inits, orig * sizeof(InitItem))
            usize wi = orig
            for (usize fi = 0; fi < sd->field_count; ++fi) {
                if (sd->fields[fi].def_val == nil) continue
                bool present = false
                for (usize i = 0; i < orig; ++i) {
                    if (e->inits[i].is_designator_field &&
                        strcmp(e->inits[i].field_name,
                               sd->fields[fi].name) == 0) {
                        present = true
                        break
                    }
                }
                if (!present) {
                    memset(&ni[wi], 0, sizeof(InitItem))
                    ni[wi].is_designator_field = true
                    ni[wi].field_name = sd->fields[fi].name
                    ni[wi].value = sd->fields[fi].def_val
                    wi += 1
                }
            }
            e->inits = ni
            e->init_count = nc
        }
    }
    return res
}

AstType *nc_s_check_map_lit(Sema *s, AstExpr *e, AstType *expected) {
    if (expected != nil && expected->kind == .TY_MAP) {
        nc_std_req_map(s->usage, s->arena, expected->base, expected->val_ty)
        for (usize i = 0; i < e->init_count; ++i) {
            AstType *kt = nc_s_check_expr(s, e->inits[i].index_expr,
                                          expected->base)
            if (kt != nil && !nc_s_type_eq(s, kt, expected->base)) {
                nc_diag_error_hint(s->diag, e->inits[i].index_expr->loc,
                                   "pass a key of exact map key type",
                                   "map key type mismatch")
            }
            nc_s_check_expr(s, e->inits[i].value, expected->val_ty)
        }
        e->target_type = expected
        return expected
    }
    nc_diag_error(s->diag, e->loc, "cannot infer map type for map literal")
    return nil
}

AstType *nc_s_check_catch(Sema *s, AstExpr *e) {
    AstType *bt = nc_s_check_expr(s, e->a, nil)
    AstType *ok_ty = bt
    if (bt != nil && bt->kind == .TY_RESULT) ok_ty = bt->base
    if (e->catch_clause.fallback_expr != nil) {
        nc_s_check_expr(s, e->catch_clause.fallback_expr, ok_ty)
    }
    if (e->catch_clause.handler_stmt != nil) {
        nc_s_push_scope(s)
        if (e->catch_clause.err_name != nil) {
            AstType *et = nc_s_make_type(s, .TY_ERROR, e->loc)
            nc_s_add_sym(s, s->scope, .SYM_VAR,
                         e->catch_clause.err_name, et, nil)
        }
        nc_s_check_stmt(s, e->catch_clause.handler_stmt)
        nc_s_pop_scope(s)
    }
    return ok_ty
}

AstType *nc_s_check_switch_expr(Sema *s, AstExpr *e, AstType *expected) {
    AstType *res = nil
    AstType *st_ty = nc_s_check_expr(s, e->a, nil)
    if (st_ty != nil && st_ty->kind == .TY_STR) {
        s->usage->rt_str = true
        s->usage->rt_str_eq = true
        s->usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
    } else if (st_ty != nil && st_ty->kind == .TY_WSTR) {
        s->usage->rt_wstr = true
        s->usage->rt_wstr_eq = true
        s->usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
    }
    bool has_def = false
    for (usize i = 0; i < e->arm_count; ++i) {
        SwitchArm *arm = &e->arms[i]
        if (arm->is_default) has_def = true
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
        AstType *bt = nil
        if (arm->body_expr != nil) {
            bt = nc_s_check_expr(s, arm->body_expr, expected)
        }
        if (bt != nil && bt->kind == .TY_RESULT && expected != nil &&
            expected->kind != .TY_RESULT &&
            arm->body_expr->kind != .EX_CATCH) {
            arm->body_expr->auto_unwrap = true
            s->usage->rt_trap = true
            bt = bt->base
        }
        if (res == nil && bt != nil) res = bt
        if (arm->body_stmt != nil) nc_s_check_stmt(s, arm->body_stmt)
        nc_s_pop_scope(s)
    }
    nc_s_check_switch_dups(s, e->arms, e->arm_count, st_ty, e->loc)
    if (!has_def) s->usage->rt_trap = true
    if (res == nil) res = expected
    return res
}
