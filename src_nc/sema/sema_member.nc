/* NeoC self-hosted member access and method resolution */

include "sema_types"

static bool nc_is_classic_c_prim(TypeKind k) {
    switch (k) {
        case .TY_INT: case .TY_UINT: case .TY_SHORT: case .TY_USHORT:
        case .TY_LONG: case .TY_ULONG: case .TY_LLONG: case .TY_ULLONG:
        case .TY_SCHAR: case .TY_UCHAR: case .TY_LDOUBLE:
            return true
        default:
            return false
    }
}

AstType *nc_s_check_member(Sema *s, AstExpr *e, bool is_callee) {
    Symbol *pre_ls = nil
    bool have_pre_ls = false
    if (e->a != nil && e->a->kind == .EX_IDENT && e->a->text != nil) {
        if (nc_s_prim_owner_kind(e->a->text) != .TY_VOID) {
            if (e->is_arrow) {
                nc_diag_errorf(s->diag, e->loc,
                               "cannot use '->' on type name '%s'",
                               e->a->text)
            }
            Symbol *pm = nc_s_lookup_method(s, e->a->text, e->text)
            if (pm != nil) {
                if (is_callee) {
                    nc_diag_error_hint(
                        s->diag, e->loc,
                        "use a plain free function instead",
                        "static Type.method() is disallowed")
                }
                e->is_static_ref = true
                e->resolved_fn = pm->c_name
                return pm->ty
            }
        }
        Symbol *ts = nc_s_lookup_type(s, e->a->text)
        Symbol *ls = nc_s_lookup(s, e->a->text)
        pre_ls = ls
        have_pre_ls = true
        if (ts != nil && (ls == nil || ls->kind == .SYM_TYPE ||
                          ls->kind == .SYM_ENUM || ls->kind == .SYM_ERROR)) {
            if (e->is_arrow) {
                nc_diag_errorf(s->diag, e->loc,
                               "cannot use '->' on type name '%s'",
                               e->a->text)
            }
            if (ts->kind == .SYM_ENUM || ts->kind == .SYM_ERROR) {
                e->is_static_ref = true
                if (ts->kind == .SYM_ERROR) {
                    s->usage->rt_error = true
                    return nc_s_make_type(s, .TY_ERROR, e->loc)
                }
                AstType *et = nc_s_make_type(s, .TY_NAMED, e->loc)
                et->name = ts->name
                return et
            }
            if (ts->decl != nil && ts->decl->kind == .DK_TAGGED_UNION) {
                e->is_static_ref = true
                StrBuf cb
                nc_sb_init(&cb)
                nc_sb_printf(&cb, "%s__%s", ts->name, e->text)
                e->tagged_ctor = nc_arena_strdup(
                    s->arena, nc_sb_cstr(&cb), cb.len)
                nc_sb_free(&cb)
                AstType *ut = nc_s_make_type(s, .TY_NAMED, e->loc)
                ut->name = ts->name
                return ut
            }
            Symbol *m = nc_s_lookup_method(s, ts->name, e->text)
            if (m != nil) {
                if (is_callee) {
                    nc_diag_error_hint(
                        s->diag, e->loc,
                        "use a plain free function instead",
                        "static Type.method() is disallowed")
                }
                e->is_static_ref = true
                e->resolved_fn = m->c_name
                return m->ty
            }
        }
    }

    AstType *bt = nil
    if (have_pre_ls && pre_ls != nil &&
        pre_ls->kind != .SYM_TYPE && pre_ls->kind != .SYM_ENUM &&
        pre_ls->kind != .SYM_ERROR &&
        e->a->text != s->id_nil && e->a->text != s->id_EmptyError) {
        e->a->resolved_fn = pre_ls->c_name
        e->a->ty = pre_ls->ty
        bt = pre_ls->ty
    } else {
        bt = nc_s_check_expr(s, e->a, nil)
    }
    if (bt == nil) return nil
    AstType *ub = nc_s_unwrap_typedef(s, bt)

    bool is_implicit_self = (s->cur_fn != nil && s->cur_fn->owner_type != nil &&
                             s->cur_fn->owner_ty == nil && e->a != nil &&
                             e->a->kind == .EX_IDENT && e->a->text != nil &&
                             strcmp(e->a->text, "self") == 0)
    if (e->is_arrow && ub->kind != .TY_PTR) {
        nc_diag_error_hint(s->diag, e->loc, "use '.' on non-pointer values",
                           "cannot use '->' on non-pointer expression")
        return nil
    }
    if (!e->is_arrow && ub->kind == .TY_PTR && !is_implicit_self) {
        nc_diag_error_hint(s->diag, e->loc, "use '->' on pointers",
                           "cannot use '.' on pointer expression")
        return nil
    }

    AstType *target = ub
    if (ub->kind == .TY_PTR) target = nc_s_unwrap_typedef(s, ub->base)
    if (target != nil && target->kind == .TY_STR && e->text == s->id_len) {
        return nc_s_prim_type(s, .TY_USIZE)
    }
    if (target != nil && target->kind == .TY_WSTR) {
        if (strcmp(e->text, "len") == 0) {
            return nc_s_make_type(s, .TY_USIZE, e->loc)
        }
        if (strcmp(e->text, "ptr") == 0) {
            AstType *wp = nc_s_make_type(s, .TY_PTR, e->loc)
            wp->base = nc_s_make_type(s, .TY_WCHAR, e->loc)
            wp->base->is_const = true
            return wp
        }
        if (strcmp(e->text, "starts_with") == 0) {
            s->usage->rt_wstr = true
            s->usage->rt_wstr_sw = true
            s->usage->headers |= NC_STD_STRING | NC_STD_STDBOOL
            return nc_s_make_type(s, .TY_BOOL, e->loc)
        }
        if (strcmp(e->text, "to_utf8") == 0) {
            s->usage->rt_utf8 = true
            AstType *rt = nc_s_make_type(s, .TY_RESULT, e->loc)
            rt->base = nc_s_make_type(s, .TY_STR, e->loc)
            nc_std_req_result(s->usage, s->arena, rt->base)
            return rt
        }
    }
    if (target != nil && target->kind == .TY_STR) {
        if (strcmp(e->text, "ptr") == 0) {
            AstType *bp = nc_s_make_type(s, .TY_PTR, e->loc)
            bp->base = nc_s_make_type(s, .TY_U8, e->loc)
            bp->base->is_const = true
            return bp
        }
        if (strcmp(e->text, "cstr") == 0) {
            s->usage->rt_str = true
            s->usage->rt_str_own = true
            AstType *cp = nc_s_make_type(s, .TY_PTR, e->loc)
            cp->base = nc_s_make_type(s, .TY_CHAR, e->loc)
            cp->base->is_const = true
            return cp
        }
        if (strcmp(e->text, "push_str") == 0 ||
            strcmp(e->text, "push_char") == 0 ||
            strcmp(e->text, "clear") == 0) {
            if (target->is_const) {
                nc_diag_error_hintf(
                    s->diag, e->loc,
                    "declare the variable as mutable 'str'",
                    "cannot call mutating method '%s' on 'const str'",
                    e->text)
            }
            s->usage->rt_str = true
            s->usage->rt_str_own = true
            s->usage->rt_trap = true
            return nc_s_make_type(s, .TY_VOID, e->loc)
        }
        if (strcmp(e->text, "free") == 0) {
            s->usage->rt_str = true
            s->usage->rt_str_own = true
            return nc_s_make_type(s, .TY_VOID, e->loc)
        }
        if (strcmp(e->text, "to_wstr") == 0) {
            s->usage->rt_utf8 = true
            AstType *rt = nc_s_make_type(s, .TY_RESULT, e->loc)
            rt->base = nc_s_make_type(s, .TY_WSTR, e->loc)
            nc_std_req_result(s->usage, s->arena, rt->base)
            return rt
        }
    }
    if (target != nil && target->kind == .TY_WCHAR) {
        if (strcmp(e->text, "is_alpha") == 0) {
            s->usage->headers |= NC_STD_WCTYPE
            return nc_s_make_type(s, .TY_BOOL, e->loc)
        }
        if (strcmp(e->text, "to_upper") == 0) {
            s->usage->headers |= NC_STD_WCTYPE
            return nc_s_make_type(s, .TY_WCHAR, e->loc)
        }
    }
    if (target != nil && (target->kind == .TY_SLICE ||
                          target->kind == .TY_ARRAY)) {
        if (strcmp(e->text, "len") == 0) {
            return nc_s_make_type(s, .TY_USIZE, e->loc)
        }
        if (strcmp(e->text, "ptr") == 0) {
            AstType *pp = nc_s_make_type(s, .TY_PTR, e->loc)
            pp->base = target->base
            return pp
        }
        if (strcmp(e->text, "sort") == 0 || strcmp(e->text, "sort_by") == 0) {
            s->usage->rt_sort = true
            s->usage->headers |= NC_STD_STDLIB
            return nc_s_make_type(s, .TY_VOID, e->loc)
        }
        if (strcmp(e->text, "binary_search") == 0) {
            s->usage->rt_bsearch = true
            s->usage->headers |= NC_STD_STDDEF
            AstType *cp = nc_s_make_type(s, .TY_PTR, e->loc)
            cp->base = (AstType *)nc_arena_alloc(s->arena, sizeof(AstType))
            *cp->base = *target->base
            cp->base->is_const = true
            return cp
        }
    }
    if (target != nil && target->kind == .TY_ERROR &&
        strcmp(e->text, "name") == 0) {
        AstType *cp = nc_s_make_type(s, .TY_PTR, e->loc)
        cp->base = nc_s_make_type(s, .TY_CHAR, e->loc)
        cp->base->is_const = true
        return cp
    }
    if (target != nil && target->kind == .TY_NAMED && target->name != nil &&
        strcmp(target->name, "nc_type_info") == 0) {
        if (strcmp(e->text, "name") == 0) {
            return nc_s_make_type(s, .TY_STR, e->loc)
        }
        if (strcmp(e->text, "size") == 0 || strcmp(e->text, "align") == 0) {
            return nc_s_make_type(s, .TY_USIZE, e->loc)
        }
        if (strcmp(e->text, "kind") == 0) {
            return nc_s_make_type(s, .TY_I32, e->loc)
        }
    }
    if (target != nil && target->kind == .TY_MAP) {
        if (strcmp(e->text, "len") == 0) {
            return nc_s_make_type(s, .TY_USIZE, e->loc)
        }
        if (strcmp(e->text, "get") == 0) {
            AstType *vp = nc_s_make_type(s, .TY_PTR, e->loc)
            vp->base = target->val_ty
            return vp
        }
        if (strcmp(e->text, "has") == 0 || strcmp(e->text, "remove") == 0) {
            s->usage->headers |= NC_STD_STDBOOL
            return nc_s_make_type(s, .TY_BOOL, e->loc)
        }
        if (strcmp(e->text, "free") == 0) {
            return nc_s_make_type(s, .TY_VOID, e->loc)
        }
    }
    if (target != nil) {
        const char *pn = nc_s_prim_type_name(target->kind)
        if (pn != nil) {
            Symbol *m = nc_s_lookup_method(s, pn, e->text)
            if (m != nil) {
                e->is_method_call = true
                e->is_value_method = true
                e->resolved_fn = m->c_name
                return m->ty
            }
        } else if (is_callee && nc_is_classic_c_prim(target->kind)) {
            nc_diag_error_hint(
                s->diag, e->loc,
                "use a NeoC primitive type (i32, f64, char, ...)",
                "primitive methods are only supported on NeoC primitive types")
        }
    }
    if (target != nil && target->kind == .TY_NAMED) {
        Symbol *m = nc_s_lookup_method(s, target->name, e->text)
        if (m != nil) {
            e->is_method_call = true
            e->resolved_fn = m->c_name
            return m->ty
        }
        AstDecl *sd = nc_s_resolve_type_decl(s, target)
        if (sd != nil && (sd->kind == .DK_STRUCT || sd->kind == .DK_UNION)) {
            for (usize i = 0; i < sd->field_count; ++i) {
                if (strcmp(sd->fields[i].name, e->text) == 0) {
                    return sd->fields[i].ty
                }
            }
        }
    }
    return nil
}
