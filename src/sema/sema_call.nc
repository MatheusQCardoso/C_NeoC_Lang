/* NeoC self-hosted call expression checking */

include "sema_types"

static bool nc_is_c_str_lit_expr(const AstExpr *a) {
    if (a == nil) return false
    if (a->kind == .EX_STRING || a->kind == .EX_RAW_STRING ||
        a->kind == .EX_NAMEOF) {
        return true
    }
    if (a->kind == .EX_TERNARY) {
        return nc_is_c_str_lit_expr(a->b) && nc_is_c_str_lit_expr(a->c)
    }
    return false
}

static bool nc_is_c_printf_api(const char *name) {
    if (name == nil) return false
    return strcmp(name, "printf") == 0 || strcmp(name, "fprintf") == 0 ||
           strcmp(name, "sprintf") == 0 || strcmp(name, "snprintf") == 0
}

static bool nc_is_interp_host(const Sema *s, const AstExpr *callee) {
    if (callee == nil || callee->kind != .EX_IDENT || callee->text == nil) {
        return false
    }
    const char *t = callee->text
    return t == s->id_println || t == s->id_eprintln || t == s->id_wprintln ||
           t == s->id_fmt_buf || t == s->id_wfmt_buf
}

AstType *nc_s_check_call(Sema *s, AstExpr *e, AstType *expected) {
    AstType *res = nil
    bool host = nc_is_interp_host(s, e->a)
    if (host) {
        const char *hname = e->a->text
        if (hname == s->id_println || hname == s->id_eprintln) {
            s->usage->headers |= NC_STD_STDIO
            s->usage->rt_str = true
        } else if (hname == s->id_fmt_buf) {
            s->usage->headers |= NC_STD_STDIO | NC_STD_STRING
            s->usage->rt_str = true
            s->usage->rt_fmt = true
            res = nc_s_prim_type(s, .TY_STR)
        } else if (hname == s->id_wprintln) {
            s->usage->headers |= NC_STD_WCHAR
            s->usage->rt_wstr = true
        } else if (hname == s->id_wfmt_buf) {
            s->usage->headers |= NC_STD_WCHAR
            s->usage->rt_wstr = true
            s->usage->rt_wfmt = true
            res = nc_s_prim_type(s, .TY_WSTR)
        }
    }

    AstType *ct = nil
    if (e->a != nil && e->a->kind == .EX_ENUM_LIT) {
        AstDecl *td = nc_s_resolve_type_decl(s, expected)
        if (td != nil && td->kind == .DK_TAGGED_UNION) {
            e->a->target_type = expected
            StrBuf cb
            nc_sb_init(&cb)
            nc_sb_printf(&cb, "%s__%s", td->name, e->a->text)
            e->a->tagged_ctor = nc_arena_strdup(
                s->arena, nc_sb_cstr(&cb), cb.len)
            nc_sb_free(&cb)
            e->tagged_ctor = e->a->tagged_ctor
            for (usize k = 0; k < td->item_count; ++k) {
                const EnumItem *it = &td->items[k]
                if (strcmp(it->name, e->a->text) == 0) {
                    for (usize ai = 0; ai < e->arg_count; ++ai) {
                        AstType *pt = nil
                        if (ai < it->payload_count) pt = it->payload_tys[ai]
                        else if (ai == 0) pt = it->payload_ty
                        nc_s_check_expr(s, e->args[ai], pt)
                    }
                    break
                }
            }
            return expected
        }
    }
    if (e->a != nil && e->a->kind == .EX_IDENT && e->a->text != nil &&
        e->a->text[0] == '_' && e->a->text[1] == '\0' &&
        nc_s_lookup(s, "_") == nil) {
        for (usize i = 0; i < e->arg_count; ++i) {
            nc_s_check_expr(s, e->args[i], nil)
        }
        return nil
    }
    if (e->a != nil && e->a->kind == .EX_MEMBER) {
        ct = nc_s_check_member(s, e->a, true)
        if (e->a->tagged_ctor != nil) {
            e->tagged_ctor = e->a->tagged_ctor
            Symbol *ts = nc_s_lookup_type(s, e->a->a->text)
            if (ts != nil && ts->decl != nil &&
                ts->decl->kind == .DK_TAGGED_UNION) {
                for (usize k = 0; k < ts->decl->item_count; ++k) {
                    const EnumItem *it = &ts->decl->items[k]
                    if (strcmp(it->name, e->a->text) == 0) {
                        for (usize ai = 0; ai < e->arg_count; ++ai) {
                            AstType *pt = nil
                            if (ai < it->payload_count) {
                                pt = it->payload_tys[ai]
                            } else if (ai == 0) {
                                pt = it->payload_ty
                            }
                            nc_s_check_expr(s, e->args[ai], pt)
                        }
                        break
                    }
                }
            }
            return ct
        }
        AstType *rt = (e->a->a != nil) ? e->a->a->ty : nil
        if (rt != nil && rt->kind == .TY_PTR) rt = rt->base
        if (rt != nil && nc_s_expr_touches_self(e->a->a)) {
            const char *mn = e->a->text
            if (rt->kind == .TY_MAP &&
                (strcmp(mn, "remove") == 0 || strcmp(mn, "free") == 0 ||
                 strcmp(mn, "get") == 0)) {
                s->saw_self_mut = true
            } else if (rt->kind == .TY_STR &&
                       (strcmp(mn, "push_str") == 0 ||
                        strcmp(mn, "push_char") == 0 ||
                        strcmp(mn, "clear") == 0 ||
                        strcmp(mn, "free") == 0)) {
                s->saw_self_mut = true
            } else if ((rt->kind == .TY_SLICE || rt->kind == .TY_ARRAY) &&
                       (strcmp(mn, "sort") == 0 ||
                        strcmp(mn, "sort_by") == 0)) {
                s->saw_self_mut = true
            }
        }
        if (rt != nil && rt->kind == .TY_MAP &&
            (strcmp(e->a->text, "get") == 0 ||
             strcmp(e->a->text, "has") == 0 ||
             strcmp(e->a->text, "remove") == 0) &&
            e->arg_count >= 1) {
            AstType *kt = nc_s_check_expr(s, e->args[0], rt->base)
            if (kt != nil && !nc_s_type_eq(s, kt, rt->base)) {
                nc_diag_error_hint(s->diag, e->args[0]->loc,
                                   "pass a key of exact map key type",
                                   "map key type mismatch")
            }
            return ct
        }
    } else if (!host) {
        ct = nc_s_check_expr(s, e->a, nil)
    }

    if (res == nil) res = ct
    if (e->a != nil && e->a->kind == .EX_IDENT &&
        e->a->text == s->id_to_cstr) {
        s->usage->rt_to_cstr = true
        for (usize i = 0; i < e->arg_count; ++i) {
            nc_s_check_expr(s, e->args[i], nil)
        }
        AstType *pt = nc_s_make_type(s, .TY_PTR, e->loc)
        pt->base = nc_s_prim_const_type(s, .TY_CHAR)
        AstType *rt = nc_s_make_type(s, .TY_RESULT, e->loc)
        rt->base = pt
        nc_std_req_result(s->usage, s->arena, pt)
        return rt
    }
    if (e->a != nil && e->a->kind == .EX_IDENT && e->a->text == s->id_exit) {
        s->usage->headers |= NC_STD_STDLIB
    }

    bool prev_ic = s->in_interp_call
    if (host) s->in_interp_call = true
    AstDecl *fdecl = nil
    if (e->a != nil && e->a->kind == .EX_IDENT) {
        Symbol *fs = nc_s_lookup(s, e->a->text)
        if (fs != nil && fs->kind == .SYM_FUNC) fdecl = fs->decl
    } else if (e->a != nil && e->a->kind == .EX_MEMBER &&
               e->a->is_method_call && e->a->a != nil && e->a->a->ty != nil) {
        AstType *rt = nc_s_unwrap_typedef(s, e->a->a->ty)
        if (rt != nil && rt->kind == .TY_PTR) {
            rt = nc_s_unwrap_typedef(s, rt->base)
        }
        const char *own = nil
        if (rt != nil && rt->kind == .TY_NAMED) own = rt->name
        else if (rt != nil) own = nc_s_prim_type_name(rt->kind)
        if (own != nil) {
            Symbol *ms = nc_s_lookup_method(s, own, e->a->text)
            if (ms != nil && ms->kind == .SYM_METHOD) fdecl = ms->decl
        }
        if (fdecl != nil && fdecl->owner_type != nil &&
            !fdecl->is_method_const && nc_s_expr_touches_self(e->a->a)) {
            s->saw_self_mut = true
        }
    }
    if (fdecl != nil && fdecl->type_param_count > 0) {
        AstType **targs = e->type_args
        usize tcount = e->type_arg_count
        if (tcount > 0) {
            for (usize i = 0; i < tcount; ++i) {
                targs[i] = nc_s_resolve_type(s, targs[i])
            }
        } else {
            for (usize i = 0; i < e->arg_count; ++i) {
                AstType *ep = nil
                const char *an = (e->arg_names != nil) ? e->arg_names[i] : nil
                if (an != nil) {
                    for (usize j = 0; j < fdecl->param_count; ++j) {
                        if (fdecl->params[j].name != nil &&
                            strcmp(fdecl->params[j].name, an) == 0) {
                            ep = fdecl->params[j].ty
                            break
                        }
                    }
                } else if (i < fdecl->param_count) {
                    ep = fdecl->params[i].ty
                }
                if (ep != nil && !nc_s_type_uses_tparam(fdecl, ep)) {
                    nc_s_check_expr(s, e->args[i], ep)
                } else if (e->args[i]->kind != .EX_ENUM_LIT &&
                           e->args[i]->kind != .EX_COMPOUND &&
                           !(e->args[i]->kind == .EX_CALL &&
                             e->args[i]->a != nil &&
                             e->args[i]->a->kind == .EX_ENUM_LIT)) {
                    nc_s_check_expr(s, e->args[i], nil)
                }
            }
            if (!nc_s_infer_type_args(s, fdecl, e->args, e->arg_count,
                                      &targs)) {
                nc_diag_error_hintf(
                    s->diag, e->loc,
                    "specify explicit type arguments as fn<T>(...)",
                    "cannot infer type argument for '%s'", fdecl->name)
                s->in_interp_call = prev_ic
                return res
            }
            tcount = fdecl->type_param_count
        }
        AstDecl *inst = nc_s_instantiate_fn(s, fdecl, targs, tcount, e->loc)
        if (inst == nil) {
            s->in_interp_call = prev_ic
            return res
        }
        e->resolved_fn = inst->c_name
        res = inst->ty
        fdecl = inst
    }
    e->resolved_decl = fdecl
    if (fdecl != nil && fdecl->param_count > 0 &&
        fdecl->params[fdecl->param_count - 1].is_variadic) {
        usize vi = fdecl->param_count - 1
        for (usize i = 0; i < vi && i < e->arg_count; ++i) {
            nc_s_check_expr(s, e->args[i], fdecl->params[i].ty)
        }
        AstType *elem = fdecl->params[vi].ty->base
        for (usize i = vi; i < e->arg_count; ++i) {
            nc_s_check_expr(s, e->args[i], elem)
        }
        e->has_variadic_pack = true
        e->variadic_start = vi
        e->variadic_elem = elem
        s->in_interp_call = prev_ic
        return res
    }
    if (fdecl != nil && !fdecl->is_c_varargs &&
        (e->arg_names != nil || e->arg_count < fdecl->param_count)) {
        usize pc = fdecl->param_count
        AstExpr **reord = (AstExpr **)nc_arena_alloc_zero(
            s->arena, pc * sizeof(AstExpr *))
        usize pos = 0
        for (usize i = 0; i < e->arg_count; ++i) {
            const char *an = (e->arg_names != nil) ? e->arg_names[i] : nil
            if (an != nil) {
                bool found = false
                for (usize j = 0; j < pc; ++j) {
                    if (fdecl->params[j].name != nil &&
                        strcmp(fdecl->params[j].name, an) == 0) {
                        reord[j] = e->args[i]
                        found = true
                        break
                    }
                }
                if (!found) {
                    nc_diag_errorf(s->diag, e->loc,
                                   "unknown named argument '%s'", an)
                }
            } else if (pos < pc) {
                reord[pos] = e->args[i]
                pos += 1
            }
        }
        for (usize j = 0; j < pc; ++j) {
            if (reord[j] == nil) {
                if (fdecl->params[j].def_val != nil) {
                    reord[j] = fdecl->params[j].def_val
                } else {
                    const char *pn = "?"
                    if (fdecl->params[j].name != nil) {
                        pn = fdecl->params[j].name
                    }
                    nc_diag_errorf(s->diag, e->loc,
                                   "missing argument for parameter '%s'", pn)
                }
            }
            if (reord[j] != nil) {
                nc_s_check_expr(s, reord[j], fdecl->params[j].ty)
            }
        }
        e->args = reord
        e->arg_count = pc
        e->arg_names = nil
        s->in_interp_call = prev_ic
        return res
    }
    for (usize i = 0; i < e->arg_count; ++i) {
        AstType *ep = nil
        if (fdecl != nil && i < fdecl->param_count) ep = fdecl->params[i].ty
        AstType *at = nc_s_check_expr(s, e->args[i], ep)
        bool is_va = (fdecl != nil && fdecl->is_c_varargs &&
                      i >= fdecl->param_count) ||
                     (fdecl == nil && e->a != nil &&
                      e->a->kind == .EX_IDENT &&
                      nc_is_c_printf_api(e->a->text))
        if (is_va && at != nil && at->kind == .TY_STR &&
            !nc_is_c_str_lit_expr(e->args[i])) {
            nc_diag_error_hint(
                s->diag, e->args[i]->loc,
                "use println(\"\${s}\") or pass (i32)s.len + s.ptr as %.*s",
                "cannot pass 'str' directly to C variadic function")
        }
    }
    s->in_interp_call = prev_ic
    return res
}
