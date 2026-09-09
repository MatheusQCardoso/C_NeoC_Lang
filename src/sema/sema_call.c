#include "sema/sema.h"

#include <string.h>

static bool is_c_str_lit_expr(const AstExpr *a)
{
    if (!a) return false;
    if (a->kind == EX_STRING || a->kind == EX_RAW_STRING ||
        a->kind == EX_NAMEOF) {
        return true;
    }
    if (a->kind == EX_TERNARY) {
        return is_c_str_lit_expr(a->b) && is_c_str_lit_expr(a->c);
    }
    return false;
}

static bool is_c_printf_api(const char *name)
{
    if (!name) return false;
    return strcmp(name, "printf") == 0 || strcmp(name, "fprintf") == 0 ||
           strcmp(name, "sprintf") == 0 || strcmp(name, "snprintf") == 0;
}

static bool is_interp_host(const Sema *s, const AstExpr *callee)
{
    if (!callee || callee->kind != EX_IDENT || !callee->text) return false;
    const char *t = callee->text;
    return t == s->id_println || t == s->id_eprintln || t == s->id_wprintln ||
           t == s->id_fmt_buf || t == s->id_wfmt_buf;
}

AstType *s_check_call(Sema *s, AstExpr *e, AstType *expected)
{
    AstType *res = NULL;
    bool host = is_interp_host(s, e->a);
    if (host) {
        const char *fn = e->a->text;
        if (fn == s->id_println || fn == s->id_eprintln) {
            s->usage->headers |= STD_STDIO;
            s->usage->rt_str = true;
        } else if (fn == s->id_fmt_buf) {
            s->usage->headers |= STD_STDIO | STD_STRING;
            s->usage->rt_str = true;
            s->usage->rt_fmt = true;
            res = s_prim_type(s, TY_STR);
        } else if (fn == s->id_wprintln) {
            s->usage->headers |= STD_WCHAR;
            s->usage->rt_wstr = true;
        } else if (fn == s->id_wfmt_buf) {
            s->usage->headers |= STD_WCHAR;
            s->usage->rt_wstr = true;
            s->usage->rt_wfmt = true;
            res = s_prim_type(s, TY_WSTR);
        }
    }

    AstType *ct = NULL;
    if (e->a && e->a->kind == EX_ENUM_LIT) {
        AstDecl *td = s_resolve_type_decl(s, expected);
        if (td && td->kind == DK_TAGGED_UNION) {
            e->a->target_type = expected;
            StrBuf cb;
            sb_init(&cb);
            sb_printf(&cb, "%s__%s", td->name, e->a->text);
            e->a->tagged_ctor = arena_strdup(s->arena, sb_cstr(&cb), cb.len);
            sb_free(&cb);
            e->tagged_ctor = e->a->tagged_ctor;
            for (size_t k = 0; k < td->item_count; ++k) {
                const EnumItem *it = &td->items[k];
                if (strcmp(it->name, e->a->text) == 0) {
                    for (size_t ai = 0; ai < e->arg_count; ++ai) {
                        AstType *pt = (ai < it->payload_count)
                                          ? it->payload_tys[ai]
                                          : (ai == 0u ? it->payload_ty : NULL);
                        s_check_expr(s, e->args[ai], pt);
                    }
                    break;
                }
            }
            return expected;
        }
    }
    if (e->a && e->a->kind == EX_IDENT && e->a->text &&
        e->a->text[0] == '_' && e->a->text[1] == '\0' && !s_lookup(s, "_")) {
        for (size_t i = 0; i < e->arg_count; ++i) {
            s_check_expr(s, e->args[i], NULL);
        }
        return NULL;
    }
    if (e->a && e->a->kind == EX_MEMBER) {
        ct = s_check_member(s, e->a, true);
        if (e->a->tagged_ctor) {
            e->tagged_ctor = e->a->tagged_ctor;
            Symbol *ts = s_lookup_type(s, e->a->a->text);
            if (ts && ts->decl && ts->decl->kind == DK_TAGGED_UNION) {
                for (size_t k = 0; k < ts->decl->item_count; ++k) {
                    const EnumItem *it = &ts->decl->items[k];
                    if (strcmp(it->name, e->a->text) == 0) {
                        for (size_t ai = 0; ai < e->arg_count; ++ai) {
                            AstType *pt = (ai < it->payload_count)
                                              ? it->payload_tys[ai]
                                              : (ai == 0u ? it->payload_ty
                                                          : NULL);
                            s_check_expr(s, e->args[ai], pt);
                        }
                        break;
                    }
                }
            }
            return ct;
        }
        AstType *rt = e->a->a ? e->a->a->ty : NULL;
        if (rt && rt->kind == TY_PTR) rt = rt->base;
        if (rt && rt->kind == TY_MAP &&
            (strcmp(e->a->text, "get") == 0 ||
             strcmp(e->a->text, "has") == 0 ||
             strcmp(e->a->text, "remove") == 0) &&
            e->arg_count >= 1u) {
            AstType *kt = s_check_expr(s, e->args[0], rt->base);
            if (kt && !s_type_eq(s, kt, rt->base)) {
                diag_error_hint(s->diag, e->args[0]->loc,
                                "pass a key of exact map key type",
                                "map key type mismatch");
            }
            return ct;
        }
    } else if (!host) {
        ct = s_check_expr(s, e->a, NULL);
    }

    if (!res) res = ct;
    if (e->a && e->a->kind == EX_IDENT && e->a->text == s->id_to_cstr) {
        s->usage->rt_to_cstr = true;
        for (size_t i = 0; i < e->arg_count; ++i) {
            s_check_expr(s, e->args[i], NULL);
        }
        AstType *pt = s_make_type(s, TY_PTR, e->loc);
        pt->base = s_prim_const_type(s, TY_CHAR);
        AstType *rt = s_make_type(s, TY_RESULT, e->loc);
        rt->base = pt;
        std_req_result(s->usage, s->arena, pt);
        return rt;
    }
    if (e->a && e->a->kind == EX_IDENT && e->a->text == s->id_exit) {
        s->usage->headers |= STD_STDLIB;
    }

    bool prev_ic = s->in_interp_call;
    if (host) s->in_interp_call = true;
    AstDecl *fdecl = NULL;
    if (e->a && e->a->kind == EX_IDENT) {
        Symbol *fs = s_lookup(s, e->a->text);
        if (fs && fs->kind == SYM_FUNC) fdecl = fs->decl;
    } else if (e->a && e->a->kind == EX_MEMBER && e->a->is_method_call &&
               e->a->a && e->a->a->ty) {
        AstType *rt = s_unwrap_typedef(s, e->a->a->ty);
        if (rt && rt->kind == TY_PTR) rt = s_unwrap_typedef(s, rt->base);
        const char *own = NULL;
        if (rt && rt->kind == TY_NAMED) own = rt->name;
        else if (rt) own = s_prim_type_name(rt->kind);
        if (own) {
            Symbol *ms = s_lookup_method(s, own, e->a->text);
            if (ms && ms->kind == SYM_METHOD) fdecl = ms->decl;
        }
    }
    if (fdecl && fdecl->type_param_count > 0u) {
        AstType **targs = e->type_args;
        size_t tcount = e->type_arg_count;
        for (size_t i = 0; i < e->arg_count; ++i) {
            s_check_expr(s, e->args[i], NULL);
        }
        if (tcount > 0u) {
            for (size_t i = 0; i < tcount; ++i) {
                targs[i] = s_resolve_type(s, targs[i]);
            }
        } else {
            if (!s_infer_type_args(s, fdecl, e->args, e->arg_count,
                                   &targs)) {
                diag_error_hint(s->diag, e->loc,
                                "specify explicit type arguments as fn<T>(...)",
                                "cannot infer type argument for '%s'",
                                fdecl->name);
                s->in_interp_call = prev_ic;
                return res;
            }
            tcount = fdecl->type_param_count;
        }
        AstDecl *inst = s_instantiate_fn(s, fdecl, targs, tcount, e->loc);
        if (!inst) {
            s->in_interp_call = prev_ic;
            return res;
        }
        e->resolved_fn = inst->c_name;
        res = inst->ty;
        fdecl = inst;
    }
    if (fdecl && fdecl->param_count > 0u &&
        fdecl->params[fdecl->param_count - 1u].is_variadic) {
        size_t vi = fdecl->param_count - 1u;
        for (size_t i = 0; i < vi && i < e->arg_count; ++i) {
            s_check_expr(s, e->args[i], fdecl->params[i].ty);
        }
        AstType *elem = fdecl->params[vi].ty->base;
        for (size_t i = vi; i < e->arg_count; ++i) {
            s_check_expr(s, e->args[i], elem);
        }
        e->has_variadic_pack = true;
        e->variadic_start = vi;
        e->variadic_elem = elem;
        s->in_interp_call = prev_ic;
        return res;
    }
    if (fdecl && !fdecl->is_c_varargs &&
        (e->arg_names || e->arg_count < fdecl->param_count)) {
        size_t pc = fdecl->param_count;
        AstExpr **reord = (AstExpr **)arena_alloc_zero(
            s->arena, pc * sizeof(AstExpr *));
        size_t pos = 0u;
        for (size_t i = 0; i < e->arg_count; ++i) {
            const char *an = e->arg_names ? e->arg_names[i] : NULL;
            if (an) {
                bool found = false;
                for (size_t j = 0; j < pc; ++j) {
                    if (fdecl->params[j].name &&
                        strcmp(fdecl->params[j].name, an) == 0) {
                        reord[j] = e->args[i];
                        found = true;
                        break;
                    }
                }
                if (!found) {
                    diag_error(s->diag, e->loc,
                               "unknown named argument '%s'", an);
                }
            } else if (pos < pc) {
                reord[pos++] = e->args[i];
            }
        }
        for (size_t j = 0; j < pc; ++j) {
            if (!reord[j]) {
                if (fdecl->params[j].def_val) {
                    reord[j] = fdecl->params[j].def_val;
                } else {
                    diag_error(s->diag, e->loc,
                               "missing argument for parameter '%s'",
                               fdecl->params[j].name
                                   ? fdecl->params[j].name : "?");
                }
            }
            if (reord[j]) {
                s_check_expr(s, reord[j], fdecl->params[j].ty);
            }
        }
        e->args = reord;
        e->arg_count = pc;
        e->arg_names = NULL;
        s->in_interp_call = prev_ic;
        return res;
    }
    for (size_t i = 0; i < e->arg_count; ++i) {
        AstType *ep = (fdecl && i < fdecl->param_count)
                          ? fdecl->params[i].ty
                          : NULL;
        AstType *at = s_check_expr(s, e->args[i], ep);
        bool is_c_va = (fdecl && fdecl->is_c_varargs &&
                        i >= fdecl->param_count) ||
                       (!fdecl && e->a && e->a->kind == EX_IDENT &&
                        is_c_printf_api(e->a->text));
        if (is_c_va && at && at->kind == TY_STR &&
            !is_c_str_lit_expr(e->args[i])) {
            diag_error_hint(
                s->diag, e->args[i]->loc,
                "use println(\"${s}\") or pass (i32)s.len, "
                "(const char *)s.ptr with '%.*s'",
                "cannot pass 'str' directly to C variadic function");
        }
    }
    s->in_interp_call = prev_ic;
    return res;
}
