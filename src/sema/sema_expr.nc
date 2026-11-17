/* NeoC self-hosted expression type checking */

include "sema_types"

bool nc_s_expr_touches_self(const AstExpr *e) {
    while (e != nil) {
        if (e->kind == .EX_IDENT && e->text != nil &&
            strcmp(e->text, "self") == 0) return true
        if (e->kind == .EX_MEMBER || e->kind == .EX_INDEX) {
            e = e->a
            continue
        }
        return false
    }
    return false
}

static bool nc_is_assign_op(TokenKind op) {
    switch (op) {
        case .TOK_EQ: case .TOK_PLUSEQ: case .TOK_MINUSEQ: case .TOK_STAREQ:
        case .TOK_SLASHEQ: case .TOK_PERCENTEQ: case .TOK_AMPEQ:
        case .TOK_PIPEEQ: case .TOK_CARETEQ: case .TOK_LSHIFTEQ:
        case .TOK_RSHIFTEQ:
            return true
        default:
            return false
    }
}

static AstType *nc_check_compound(Sema *s, AstExpr *e, AstType *expected) {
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

AstType *nc_s_check_expr(Sema *s, AstExpr *e, AstType *expected) {
    if (e == nil) return nil
    AstType *res = nil
    switch (e->kind) {
        case .EX_INT:
            res = nc_s_prim_type(s, nc_s_int_lit_kind(e->text, e->text_len))
            break
        case .EX_FLOAT: {
            bool is_f32 = (e->text_len > 0 &&
                           (e->text[e->text_len - 1] == 'f' ||
                            e->text[e->text_len - 1] == 'F'))
            res = nc_s_prim_type(s, is_f32 ? .TY_F32 : .TY_F64)
            break
        }
        case .EX_BOOL:
            s->usage->headers |= NC_STD_STDBOOL
            res = nc_s_prim_type(s, .TY_BOOL)
            break
        case .EX_CHAR:
            res = nc_s_prim_type(s, .TY_CHAR)
            break
        case .EX_WCHAR:
            s->usage->headers |= NC_STD_WCHAR
            res = nc_s_prim_type(s, .TY_WCHAR)
            break
        case .EX_STRING:
        case .EX_RAW_STRING:
            if (expected != nil && expected->kind == .TY_PTR &&
                expected->base != nil &&
                (expected->base->kind == .TY_CHAR ||
                 expected->base->kind == .TY_VOID)) {
                res = expected
            } else {
                s->usage->headers |= NC_STD_STDINT | NC_STD_STDDEF
                s->usage->rt_str = true
                res = nc_s_prim_type(s, .TY_STR)
            }
            break
        case .EX_WSTRING:
            s->usage->headers |= NC_STD_WCHAR | NC_STD_STDDEF
            if (expected != nil && expected->kind == .TY_PTR &&
                expected->base != nil && expected->base->kind == .TY_WCHAR) {
                res = expected
            } else {
                s->usage->rt_wstr = true
                res = nc_s_prim_type(s, .TY_WSTR)
            }
            break
        case .EX_INTERP:
            res = nc_s_check_interp(s, e, expected)
            break
        case .EX_ENUM_LIT: {
            AstDecl *ed = nc_s_resolve_type_decl(s, expected)
            if (ed == nil || (ed->kind != .DK_ENUM && ed->kind != .DK_ERROR &&
                              ed->kind != .DK_TAGGED_UNION)) {
                nc_diag_error_hintf(
                    s->diag, e->loc,
                    "qualify explicitly as EnumType.Variant",
                    "cannot infer enum type for '.%s'", e->text)
            } else {
                e->target_type = expected
                if (ed->kind == .DK_TAGGED_UNION) {
                    StrBuf cb
                    nc_sb_init(&cb)
                    nc_sb_printf(&cb, "%s__%s", ed->name, e->text)
                    e->tagged_ctor = nc_arena_strdup(
                        s->arena, nc_sb_cstr(&cb), cb.len)
                    nc_sb_free(&cb)
                }
                res = expected
            }
            break
        }
        case .EX_IDENT: {
            if (e->text == s->id_nil) {
                s->usage->headers |= NC_STD_STDDEF
                res = nc_s_make_type(s, .TY_PTR, e->loc)
                res->base = nc_s_prim_type(s, .TY_VOID)
                break
            }
            if (e->text == s->id_EmptyError) {
                nc_std_req_error(s->usage, s->arena,
                                 "NC_ERR_EmptyError", "EmptyError")
                s->usage->rt_empty_err = true
                res = nc_s_prim_type(s, .TY_ERROR)
                break
            }
            Symbol *sym = nc_s_lookup(s, e->text)
            if (sym != nil) {
                e->resolved_fn = sym->c_name
                res = sym->ty
            } else if (e->text != nil && e->text[0] == '_' &&
                       e->text[1] == '\0') {
                nc_diag_error_hint(
                    s->diag, e->loc,
                    "give the variable or parameter a name to read it",
                    "'_' is a discard placeholder and cannot be read")
            } else if (nc_std_mark_symbol(s->usage, e->text)) {
                res = nil
            }
            break
        }
        case .EX_MEMBER:
            res = nc_s_check_member(s, e, false)
            break
        case .EX_CALL:
            res = nc_s_check_call(s, e, expected)
            break
        case .EX_ALLOC: {
            s->usage->headers |= NC_STD_STDLIB
            s->usage->rt_oom_err = true
            nc_std_req_error(s->usage, s->arena,
                             "NC_ERR_OutOfMemory", "OutOfMemory")
            nc_std_mark_type(s->usage, e->target_type)
            for (usize i = 0; i < e->arg_count; ++i) {
                nc_s_check_expr(s, e->args[i], nil)
            }
            AstType *pt = nc_s_make_type(s, .TY_PTR, e->loc)
            pt->base = e->target_type
            AstType *rt = nc_s_make_type(s, .TY_RESULT, e->loc)
            rt->base = pt
            nc_std_req_result(s->usage, s->arena, pt)
            res = rt
            break
        }
        case .EX_EMBED: {
            s->usage->headers |= NC_STD_STDINT | NC_STD_STDDEF
            AstType *u8t = nc_s_make_type(s, .TY_U8, e->loc)
            u8t->is_const = true
            nc_std_req_slice(s->usage, s->arena, u8t)
            res = nc_s_make_type(s, .TY_SLICE, e->loc)
            res->base = u8t
            break
        }
        case .EX_TODO:
            s->usage->rt_trap = true
            res = nc_s_make_type(s, .TY_VOID, e->loc)
            break
        case .EX_VA_ARG:
            s->usage->headers |= NC_STD_STDARG
            nc_s_check_expr(s, e->a, nil)
            e->target_type = nc_s_resolve_type(s, e->target_type)
            res = e->target_type
            break
        case .EX_NAMEOF:
            s->usage->headers |= NC_STD_STDINT | NC_STD_STDDEF
            s->usage->rt_str = true
            res = nc_s_make_type(s, .TY_STR, e->loc)
            break
        case .EX_TYPEINFO:
            e->target_type = nc_s_resolve_type(s, e->target_type)
            nc_std_mark_type(s->usage, e->target_type)
            s->usage->rt_typeinfo = true
            s->usage->rt_str = true
            res = nc_s_make_type(s, .TY_NAMED, e->loc)
            res->name = nc_intern_cstr(s->intern, "nc_type_info")
            break
        case .EX_COMPTIME_SWITCH: {
            AstType *scrut = nc_s_resolve_type(s, e->target_type)
            AstExpr *chosen = nil
            AstExpr *def_ex = nil
            for (usize i = 0; i < e->arm_count; ++i) {
                SwitchArm *arm = &e->arms[i]
                if (arm->is_default) { def_ex = arm->body_expr; continue }
                for (usize j = 0; j < arm->pat_count; ++j) {
                    AstType *pt = nc_s_resolve_type(s, arm->pats[j].pat_type)
                    if (nc_s_type_eq(s, scrut, pt)) {
                        chosen = arm->body_expr; break
                    }
                }
                if (chosen != nil) break
            }
            if (chosen == nil) chosen = def_ex
            if (chosen == nil) {
                nc_diag_error(s->diag, e->loc,
                              "no matching arm in comptime switch")
                break
            }
            e->a = chosen
            res = nc_s_check_expr(s, chosen, expected)
            break
        }
        case .EX_IN_RANGE:
            nc_s_check_expr(s, e->a, nil)
            nc_s_check_expr(s, e->b, e->a->ty)
            nc_s_check_expr(s, e->c, e->a->ty)
            s->usage->headers |= NC_STD_STDBOOL
            res = nc_s_make_type(s, .TY_BOOL, e->loc)
            break
        case .EX_BINARY: {
            if (e->op == .TOK_EQ && e->a != nil && e->a->kind == .EX_IDENT &&
                e->a->text != nil && e->a->text[0] == '_' &&
                e->a->text[1] == '\0' && nc_s_lookup(s, "_") == nil) {
                AstType *rt = nc_s_check_expr(s, e->b, nil)
                if (rt != nil && rt->kind == .TY_RESULT &&
                    e->b->kind != .EX_CATCH &&
                    !(e->b->kind == .EX_POSTFIX && e->b->op == .TOK_QUESTION)) {
                    e->b->auto_unwrap = true
                    s->usage->rt_trap = true
                    rt = rt->base
                }
                e->is_discard_assign = true
                res = (rt != nil) ? rt : nc_s_make_type(s, .TY_VOID, e->loc)
                break
            }
            AstType *lt = nc_s_check_expr(s, e->a, nil)
            if (lt != nil && lt->kind == .TY_RESULT &&
                e->a->kind != .EX_CATCH &&
                !(e->a->kind == .EX_POSTFIX && e->a->op == .TOK_QUESTION)) {
                e->a->auto_unwrap = true
                s->usage->rt_trap = true
                lt = lt->base
            }
            AstType *rt = nc_s_check_expr(s, e->b, lt)
            if (rt != nil && rt->kind == .TY_RESULT &&
                e->b->kind != .EX_CATCH &&
                !(e->b->kind == .EX_POSTFIX && e->b->op == .TOK_QUESTION)) {
                e->b->auto_unwrap = true
                s->usage->rt_trap = true
                rt = rt->base
            }
            if (nc_is_assign_op(e->op)) {
                nc_s_check_const_mut(s, e->a, e->loc)
                if (nc_s_expr_touches_self(e->a)) s->saw_self_mut = true
            }
            if (e->op == .TOK_EQ && e->a != nil && e->a->kind == .EX_INDEX &&
                e->a->a != nil && e->a->a->ty != nil &&
                e->a->a->ty->kind == .TY_MAP) {
                AstType *mt = e->a->a->ty
                AstType *kt = e->a->b->ty
                if (kt != nil && !nc_s_type_eq(s, kt, mt->base)) {
                    nc_diag_error_hint(s->diag, e->a->b->loc,
                                       "pass a key of exact map key type",
                                       "map key type mismatch")
                }
                e->is_map_set = true
                res = mt->val_ty
                break
            }
            if (e->op == .TOK_PLUSEQ && lt != nil && lt->kind == .TY_STR) {
                if (lt->is_const) {
                    nc_diag_error_hint(
                        s->diag, e->loc,
                        "declare the variable as mutable 'str'",
                        "cannot append with '+=' to 'const str'")
                }
                s->usage->rt_str = true
                s->usage->rt_str_own = true
                s->usage->rt_trap = true
                res = lt
                break
            }
            if ((e->op == .TOK_EQEQ || e->op == .TOK_BANGEQ) && lt != nil &&
                (lt->kind == .TY_STR || lt->kind == .TY_WSTR)) {
                s->usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
                if (lt->kind == .TY_STR) s->usage->rt_str_eq = true
                else s->usage->rt_wstr_eq = true
                res = nc_s_make_type(s, .TY_BOOL, e->loc)
            } else if (e->op == .TOK_QQUESTION) {
                res = (lt != nil) ? lt : rt
            } else if (e->op == .TOK_PLUS_PIPE || e->op == .TOK_MINUS_PIPE ||
                       e->op == .TOK_STAR_PIPE) {
                TypeKind tk = (lt != nil) ? lt->kind : .TY_I32
                s->usage->rt_sat_mask |= nc_s_sat_bit(tk)
                s->usage->headers |= NC_STD_STDINT | NC_STD_STDDEF |
                                     NC_STD_LIMITS
                res = lt
            } else if (e->op == .TOK_EQEQ || e->op == .TOK_BANGEQ ||
                       e->op == .TOK_LT || e->op == .TOK_LTEQ ||
                       e->op == .TOK_GT || e->op == .TOK_GTEQ ||
                       e->op == .TOK_AMPAMP || e->op == .TOK_PIPEPIPE ||
                       e->op == .TOK_KW_IN) {
                s->usage->headers |= NC_STD_STDBOOL
                res = nc_s_make_type(s, .TY_BOOL, e->loc)
            } else {
                res = (lt != nil) ? lt : rt
            }
            break
        }
        case .EX_UNARY: {
            AstType *ot = nc_s_check_expr(s, e->a, nil)
            if (e->op == .TOK_PLUSPLUS || e->op == .TOK_MINUSMINUS) {
                nc_s_check_const_mut(s, e->a, e->loc)
                if (nc_s_expr_touches_self(e->a)) s->saw_self_mut = true
            }
            if (e->op == .TOK_AMP && ot != nil) {
                if (nc_s_expr_touches_self(e->a)) s->saw_self_mut = true
                AstType *pt = nc_s_make_type(s, .TY_PTR, e->loc)
                pt->base = ot
                res = pt
            } else if (e->op == .TOK_STAR && ot != nil &&
                       ot->kind == .TY_PTR) {
                res = ot->base
            } else {
                res = ot
            }
            break
        }
        case .EX_POSTFIX: {
            AstType *bt = nc_s_check_expr(s, e->a, nil)
            if (e->op == .TOK_PLUSPLUS || e->op == .TOK_MINUSMINUS) {
                nc_s_check_const_mut(s, e->a, e->loc)
                if (nc_s_expr_touches_self(e->a)) s->saw_self_mut = true
            }
            if (e->op == .TOK_QUESTION && bt != nil && bt->kind == .TY_RESULT) {
                if (s->cur_fn == nil || s->cur_fn->ty == nil ||
                    s->cur_fn->ty->kind != .TY_RESULT) {
                    nc_diag_error_hint(
                        s->diag, e->loc,
                        "handle with 'catch' or change return type to T!",
                        "'?' requires enclosing T! function")
                }
                res = bt->base
            } else {
                res = bt
            }
            break
        }
        case .EX_TERNARY:
            nc_s_check_expr(s, e->a, nil)
            res = nc_s_check_expr(s, e->b, expected)
            nc_s_check_expr(s, e->c, (res != nil) ? res : expected)
            break
        case .EX_CAST:
        case .EX_BITCAST:
            nc_std_mark_type(s->usage, e->target_type)
            nc_s_check_expr(s, e->a, nil)
            if (e->kind == .EX_BITCAST) s->usage->headers |= NC_STD_STRING
            res = e->target_type
            break
        case .EX_SIZEOF_TYPE:
        case .EX_ALIGNOF_TYPE:
            nc_std_mark_type(s->usage, e->target_type)
            res = nc_s_make_type(s, .TY_USIZE, e->loc)
            break
        case .EX_SIZEOF_EXPR:
            nc_s_check_expr(s, e->a, nil)
            res = nc_s_make_type(s, .TY_USIZE, e->loc)
            break
        case .EX_INDEX: {
            AstType *bt = nc_s_check_expr(s, e->a, nil)
            nc_s_check_expr(s, e->b, nil)
            if (bt != nil && bt->kind == .TY_SLICE) {
                s->usage->rt_bounds = true
                res = bt->base
            } else if (bt != nil && bt->kind == .TY_MAP) {
                AstType *kt = e->b->ty
                if (kt != nil && !nc_s_type_eq(s, kt, bt->base)) {
                    nc_diag_error_hint(s->diag, e->b->loc,
                                       "pass a key of exact map key type",
                                       "map key type mismatch")
                }
                s->usage->rt_trap = true
                res = bt->val_ty
            } else if (bt != nil && (bt->kind == .TY_ARRAY ||
                                     bt->kind == .TY_PTR)) {
                res = bt->base
            } else if (bt != nil && bt->kind == .TY_STR) {
                s->usage->rt_bounds = true
                res = nc_s_make_type(s, .TY_U8, e->loc)
            } else if (bt != nil && bt->kind == .TY_WSTR) {
                s->usage->rt_bounds = true
                res = nc_s_make_type(s, .TY_WCHAR, e->loc)
            }
            break
        }
        case .EX_SLICE: {
            AstType *bt = nc_s_check_expr(s, e->a, nil)
            nc_s_check_expr(s, e->b, nil)
            nc_s_check_expr(s, e->c, nil)
            s->usage->rt_bounds = true
            if (bt != nil && bt->kind == .TY_STR) {
                s->usage->rt_str = true
                res = nc_s_make_type(s, .TY_STR, e->loc)
            } else if (bt != nil && bt->kind == .TY_WSTR) {
                s->usage->rt_wstr = true
                res = nc_s_make_type(s, .TY_WSTR, e->loc)
            } else if (bt != nil && bt->base != nil) {
                nc_std_req_slice(s->usage, s->arena, bt->base)
                res = nc_s_make_type(s, .TY_SLICE, e->loc)
                res->base = bt->base
            }
            break
        }
        case .EX_MAP_LIT:
            if (expected != nil && expected->kind == .TY_MAP) {
                nc_std_req_map(s->usage, s->arena, expected->base,
                               expected->val_ty)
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
                res = expected
            } else {
                nc_diag_error(s->diag, e->loc,
                              "cannot infer map type for map literal")
            }
            break
        case .EX_COMPOUND:
            res = nc_check_compound(s, e, expected)
            break
        case .EX_CATCH: {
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
            res = ok_ty
            break
        }
        case .EX_SWITCH: {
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
            break
        }
    }
    e->ty = res
    return res
}
