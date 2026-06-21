#include "sema/sema.h"

#include <string.h>

static bool is_classic_c_prim(TypeKind k)
{
    switch (k) {
        case TY_INT: case TY_UINT: case TY_SHORT: case TY_USHORT:
        case TY_LONG: case TY_ULONG: case TY_LLONG: case TY_ULLONG:
        case TY_SCHAR: case TY_UCHAR: case TY_LDOUBLE:
            return true;
        default:
            return false;
    }
}

AstType *s_check_member(Sema *s, AstExpr *e, bool is_callee)
{
    /* Check Type.variant / Type.method (static ref, enum, error) */
    Symbol *pre_ls = NULL;
    bool have_pre_ls = false;
    if (e->a && e->a->kind == EX_IDENT && e->a->text) {
        if (s_prim_owner_kind(e->a->text) != TY_VOID) {
            if (e->is_arrow) {
                diag_error(s->diag, e->loc,
                           "cannot use '->' on type name '%s'", e->a->text);
            }
            Symbol *pm = s_lookup_method(s, e->a->text, e->text);
            if (pm) {
                if (is_callee) {
                    diag_error_hint(s->diag, e->loc,
                                    "use a plain free function instead",
                                    "static Type.method() is disallowed");
                }
                e->is_static_ref = true;
                e->resolved_fn = pm->c_name;
                return pm->ty;
            }
        }
        Symbol *ts = s_lookup_type(s, e->a->text);
        Symbol *ls = s_lookup(s, e->a->text);
        pre_ls = ls;
        have_pre_ls = true;
        if (ts && (!ls || ls->kind == SYM_TYPE || ls->kind == SYM_ENUM ||
                   ls->kind == SYM_ERROR)) {
            if (e->is_arrow) {
                diag_error(s->diag, e->loc,
                           "cannot use '->' on type name '%s'", e->a->text);
            }
            if (ts->kind == SYM_ENUM || ts->kind == SYM_ERROR) {
                e->is_static_ref = true;
                if (ts->kind == SYM_ERROR) {
                    s->usage->rt_error = true;
                    return s_make_type(s, TY_ERROR, e->loc);
                }
                AstType *et = s_make_type(s, TY_NAMED, e->loc);
                et->name = ts->name;
                return et;
            }
            if (ts->decl && ts->decl->kind == DK_TAGGED_UNION) {
                e->is_static_ref = true;
                StrBuf cb;
                sb_init(&cb);
                sb_printf(&cb, "%s__%s", ts->name, e->text);
                e->tagged_ctor = arena_strdup(s->arena, sb_cstr(&cb), cb.len);
                sb_free(&cb);
                AstType *ut = s_make_type(s, TY_NAMED, e->loc);
                ut->name = ts->name;
                return ut;
            }
            Symbol *m = s_lookup_method(s, ts->name, e->text);
            if (m) {
                if (is_callee) {
                    diag_error_hint(s->diag, e->loc,
                                    "use a plain free function instead",
                                    "static Type.method() is disallowed");
                }
                e->is_static_ref = true;
                e->resolved_fn = m->c_name;
                return m->ty;
            }
        }
    }

    AstType *bt = NULL;
    if (have_pre_ls && pre_ls &&
        pre_ls->kind != SYM_TYPE && pre_ls->kind != SYM_ENUM &&
        pre_ls->kind != SYM_ERROR &&
        e->a->text != s->id_nil && e->a->text != s->id_EmptyError) {
        e->a->resolved_fn = pre_ls->c_name;
        e->a->ty = pre_ls->ty;
        bt = pre_ls->ty;
    } else {
        bt = s_check_expr(s, e->a, NULL);
    }
    if (!bt) return NULL;
    AstType *ub = s_unwrap_typedef(s, bt);

    bool is_implicit_self = (s->cur_fn && s->cur_fn->owner_type &&
                             !s->cur_fn->owner_ty &&
                             e->a && e->a->kind == EX_IDENT && e->a->text &&
                             strcmp(e->a->text, "self") == 0);
    if (e->is_arrow && ub->kind != TY_PTR) {
        diag_error_hint(s->diag, e->loc, "use '.' on non-pointer values",
                        "cannot use '->' on non-pointer expression");
        return NULL;
    }
    if (!e->is_arrow && ub->kind == TY_PTR && !is_implicit_self) {
        diag_error_hint(s->diag, e->loc, "use '->' on pointers",
                        "cannot use '.' on pointer expression");
        return NULL;
    }

    AstType *target = (ub->kind == TY_PTR) ? s_unwrap_typedef(s, ub->base) : ub;
    if (target && target->kind == TY_STR && e->text == s->id_len) {
        return s_prim_type(s, TY_USIZE);
    }
    if (target && target->kind == TY_WSTR) {
        if (strcmp(e->text, "len") == 0) {
            return s_make_type(s, TY_USIZE, e->loc);
        }
        if (strcmp(e->text, "ptr") == 0) {
            AstType *wp = s_make_type(s, TY_PTR, e->loc);
            wp->base = s_make_type(s, TY_WCHAR, e->loc);
            wp->base->is_const = true;
            return wp;
        }
        if (strcmp(e->text, "starts_with") == 0) {
            s->usage->rt_wstr = true;
            s->usage->rt_wstr_sw = true;
            s->usage->headers |= STD_STRING | STD_STDBOOL;
            return s_make_type(s, TY_BOOL, e->loc);
        }
        if (strcmp(e->text, "to_utf8") == 0) {
            s->usage->rt_utf8 = true;
            AstType *rt = s_make_type(s, TY_RESULT, e->loc);
            rt->base = s_make_type(s, TY_STR, e->loc);
            std_req_result(s->usage, s->arena, rt->base);
            return rt;
        }
    }
    if (target && target->kind == TY_STR) {
        if (strcmp(e->text, "ptr") == 0) {
            AstType *bp = s_make_type(s, TY_PTR, e->loc);
            bp->base = s_make_type(s, TY_U8, e->loc);
            bp->base->is_const = true;
            return bp;
        }
        if (strcmp(e->text, "cstr") == 0) {
            s->usage->rt_str = true;
            s->usage->rt_str_own = true;
            AstType *cp = s_make_type(s, TY_PTR, e->loc);
            cp->base = s_make_type(s, TY_CHAR, e->loc);
            cp->base->is_const = true;
            return cp;
        }
        if (strcmp(e->text, "push_str") == 0 ||
            strcmp(e->text, "push_char") == 0 ||
            strcmp(e->text, "clear") == 0) {
            if (target->is_const) {
                diag_error_hint(
                    s->diag, e->loc,
                    "declare the variable as mutable 'str' instead of "
                    "'const str'",
                    "cannot call mutating method '%s' on 'const str'",
                    e->text);
            }
            s->usage->rt_str = true;
            s->usage->rt_str_own = true;
            s->usage->rt_trap = true;
            return s_make_type(s, TY_VOID, e->loc);
        }
        if (strcmp(e->text, "free") == 0) {
            s->usage->rt_str = true;
            s->usage->rt_str_own = true;
            return s_make_type(s, TY_VOID, e->loc);
        }
        if (strcmp(e->text, "to_wstr") == 0) {
            s->usage->rt_utf8 = true;
            AstType *rt = s_make_type(s, TY_RESULT, e->loc);
            rt->base = s_make_type(s, TY_WSTR, e->loc);
            std_req_result(s->usage, s->arena, rt->base);
            return rt;
        }
    }
    if (target && target->kind == TY_WCHAR) {
        if (strcmp(e->text, "is_alpha") == 0) {
            s->usage->headers |= STD_WCTYPE;
            return s_make_type(s, TY_BOOL, e->loc);
        }
        if (strcmp(e->text, "to_upper") == 0) {
            s->usage->headers |= STD_WCTYPE;
            return s_make_type(s, TY_WCHAR, e->loc);
        }
    }
    if (target && (target->kind == TY_SLICE || target->kind == TY_ARRAY)) {
        if (strcmp(e->text, "len") == 0) {
            return s_make_type(s, TY_USIZE, e->loc);
        }
        if (strcmp(e->text, "ptr") == 0) {
            AstType *pp = s_make_type(s, TY_PTR, e->loc);
            pp->base = target->base;
            return pp;
        }
        if (strcmp(e->text, "sort") == 0 || strcmp(e->text, "sort_by") == 0) {
            s->usage->rt_sort = true;
            s->usage->headers |= STD_STDLIB;
            return s_make_type(s, TY_VOID, e->loc);
        }
        if (strcmp(e->text, "binary_search") == 0) {
            s->usage->rt_bsearch = true;
            s->usage->headers |= STD_STDDEF;
            AstType *cp = s_make_type(s, TY_PTR, e->loc);
            cp->base = (AstType *)arena_alloc(s->arena, sizeof(AstType));
            *cp->base = *target->base;
            cp->base->is_const = true;
            return cp;
        }
    }
    if (target && target->kind == TY_ERROR && strcmp(e->text, "name") == 0) {
        AstType *cp = s_make_type(s, TY_PTR, e->loc);
        cp->base = s_make_type(s, TY_CHAR, e->loc);
        cp->base->is_const = true;
        return cp;
    }
    if (target && target->kind == TY_NAMED && target->name &&
        strcmp(target->name, "nc_type_info") == 0) {
        if (strcmp(e->text, "name") == 0) {
            return s_make_type(s, TY_STR, e->loc);
        }
        if (strcmp(e->text, "size") == 0 || strcmp(e->text, "align") == 0) {
            return s_make_type(s, TY_USIZE, e->loc);
        }
        if (strcmp(e->text, "kind") == 0) {
            return s_make_type(s, TY_I32, e->loc);
        }
    }

    if (target && target->kind == TY_MAP) {
        if (strcmp(e->text, "len") == 0) {
            return s_make_type(s, TY_USIZE, e->loc);
        }
        if (strcmp(e->text, "get") == 0) {
            AstType *vp = s_make_type(s, TY_PTR, e->loc);
            vp->base = target->val_ty;
            return vp;
        }
        if (strcmp(e->text, "has") == 0 || strcmp(e->text, "remove") == 0) {
            s->usage->headers |= STD_STDBOOL;
            return s_make_type(s, TY_BOOL, e->loc);
        }
        if (strcmp(e->text, "free") == 0) {
            return s_make_type(s, TY_VOID, e->loc);
        }
    }

    if (target) {
        const char *pn = s_prim_type_name(target->kind);
        if (pn) {
            Symbol *m = s_lookup_method(s, pn, e->text);
            if (m) {
                e->is_method_call = true;
                e->is_value_method = true;
                e->resolved_fn = m->c_name;
                return m->ty;
            }
        } else if (is_callee && is_classic_c_prim(target->kind)) {
            diag_error_hint(s->diag, e->loc,
                            "use a NeoC primitive type (e.g. i32, f64, "
                            "char) instead",
                            "primitive methods are only supported on "
                            "NeoC primitive types");
        }
    }

    if (target && target->kind == TY_NAMED) {
        Symbol *m = s_lookup_method(s, target->name, e->text);
        if (m) {
            e->is_method_call = true;
            e->resolved_fn = m->c_name;
            return m->ty;
        }
        AstDecl *sd = s_resolve_type_decl(s, target);
        if (sd && (sd->kind == DK_STRUCT || sd->kind == DK_UNION)) {
            for (size_t i = 0; i < sd->field_count; ++i) {
                if (strcmp(sd->fields[i].name, e->text) == 0) {
                    return sd->fields[i].ty;
                }
            }
        }
    }
    return NULL;
}
