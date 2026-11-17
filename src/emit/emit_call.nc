/* NeoC self-hosted C11 call expression emitter */

include "emit_types"

static bool nc_is_c_str_api(const char *name) {
    static const char *const APIS[30] = {
        "_popen", "fopen", "fprintf", "fputs", "getenv", "memchr", "memcmp",
        "memcpy", "memmove", "mkdir", "opendir", "popen", "printf",
        "puts", "remove", "snprintf", "sprintf", "stat", "strcat",
        "strchr", "strcmp", "strcpy", "strlen", "strncat", "strncmp",
        "strncpy", "strrchr", "strstr", "vfprintf", "vsnprintf"
    }
    if (name == nil) return false
    usize lo = 0
    usize hi = 30
    while (lo < hi) {
        usize mid = lo + (hi - lo) / 2
        i32 c = strcmp(APIS[mid], name)
        if (c == 0) return true
        if (c < 0) lo = mid + 1
        else hi = mid
    }
    return false
}

static bool nc_is_c_wstr_api(const char *name) {
    if (name == nil) return false
    return strcmp(name, "wcslen") == 0 || strcmp(name, "wcscmp") == 0 ||
           strcmp(name, "wprintf") == 0 || strcmp(name, "swprintf") == 0
}

void nc_em_call_expr(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    if (ex->a != nil && ex->a->kind == .EX_IDENT &&
        (strcmp(ex->a->text, "println") == 0 ||
         strcmp(ex->a->text, "eprintln") == 0 ||
         strcmp(ex->a->text, "wprintln") == 0 ||
         strcmp(ex->a->text, "fmt_buf") == 0 ||
         strcmp(ex->a->text, "wfmt_buf") == 0)) {
        nc_em_interp_call(e, sb, ex)
        return
    }
    if (ex->tagged_ctor != nil) {
        nc_sb_append(sb, ex->tagged_ctor)
        nc_sb_append_c(sb, '(')
        for (usize i = 0; i < ex->arg_count; ++i) {
            if (i > 0) nc_sb_append(sb, ", ")
            nc_em_expr(e, sb, ex->args[i], nil)
        }
        nc_sb_append_c(sb, ')')
        return
    }
    if (nc_em_map_call(e, sb, ex)) {
        return
    }
    if (nc_em_str_call(e, sb, ex)) {
        return
    }
    if (ex->a != nil && ex->a->kind == .EX_IDENT &&
        strcmp(ex->a->text, "to_cstr") == 0 && ex->arg_count >= 2) {
        AstType u8t = {0}
        u8t.kind = .TY_U8
        nc_sb_append(sb, "nc_to_cstr(")
        nc_em_slice_or_arr(e, sb, ex->args[0], &u8t)
        nc_sb_append(sb, ", ")
        nc_em_expr(e, sb, ex->args[1], nil)
        nc_sb_append_c(sb, ')')
        return
    }
    if (nc_em_sort_call(e, sb, ex)) {
        return
    }
    if (nc_em_bsearch_call(e, sb, ex)) {
        return
    }
    if (ex->a != nil && ex->a->kind == .EX_MEMBER && !ex->a->is_static_ref) {
        const char *mn = ex->a->text
        const AstExpr *recv = ex->a->a
        if (ex->a->is_method_call && ex->a->resolved_fn != nil) {
            if (ex->a->is_value_method) {
                const char *pf = ex->a->is_arrow ? "*(" : ""
                nc_sb_printf(sb, "%s(%s", ex->a->resolved_fn, pf)
                if (!ex->a->is_arrow && e->usage->rt_str_own &&
                    recv->ty != nil && recv->ty->kind == .TY_STR) {
                    nc_em_str_temp(e, sb, recv)
                } else {
                    nc_em_expr(e, sb, recv, nil)
                }
                if (ex->a->is_arrow) nc_sb_append_c(sb, ')')
            } else {
                const char *pf = ex->a->is_arrow ? "" : "&"
                nc_sb_printf(sb, "%s(%s", ex->a->resolved_fn, pf)
                nc_em_expr(e, sb, recv, nil)
            }
            for (usize i = 0; i < ex->arg_count; ++i) {
                nc_sb_append(sb, ", ")
                AstType *ep = nil
                if (ex->resolved_decl != nil &&
                    i < ex->resolved_decl->param_count) {
                    ep = ex->resolved_decl->params[i].ty
                }
                nc_em_arg_maybe_slice(e, sb, ex->args[i], ep)
            }
            nc_sb_append_c(sb, ')')
            return
        }
        if (strcmp(mn, "is_alpha") == 0) {
            nc_sb_append(sb, "(iswalpha(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ") != 0)")
            return
        }
        if (strcmp(mn, "to_upper") == 0) {
            nc_sb_append(sb, "(wchar_t)towupper(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append_c(sb, ')')
            return
        }
        if (strcmp(mn, "starts_with") == 0) {
            nc_sb_append(sb, "nc_wstr_starts_with(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ", ")
            nc_em_expr(e, sb, ex->args[0], nil)
            nc_sb_append_c(sb, ')')
            return
        }
        if (strcmp(mn, "to_utf8") == 0) {
            AstType u8t = {0}
            u8t.kind = .TY_U8
            nc_sb_append(sb, "nc_wstr_to_utf8(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ", ")
            nc_em_slice_or_arr(e, sb, ex->args[0], &u8t)
            nc_sb_append_c(sb, ')')
            return
        }
        if (strcmp(mn, "to_wstr") == 0) {
            AstType wct = {0}
            wct.kind = .TY_WCHAR
            nc_sb_append(sb, "nc_str_to_wstr(")
            nc_em_expr(e, sb, recv, nil)
            nc_sb_append(sb, ", ")
            nc_em_slice_or_arr(e, sb, ex->args[0], &wct)
            nc_sb_append_c(sb, ')')
            return
        }
    }
    nc_em_expr(e, sb, ex->a, nil)
    nc_sb_append_c(sb, '(')
    AstDecl *fdecl = nil
    const char *cname = nil
    if (ex->a != nil && ex->a->kind == .EX_IDENT) {
        cname = ex->a->text
        Symbol *fs = nc_s_lookup(e->sema, cname)
        if (fs != nil && fs->kind == .SYM_FUNC) fdecl = fs->decl
    }
    if (ex->has_variadic_pack) {
        for (usize i = 0; i < ex->variadic_start; ++i) {
            if (i > 0) nc_sb_append(sb, ", ")
            AstType *ep = nil
            if (fdecl != nil && i < fdecl->param_count) ep = fdecl->params[i].ty
            nc_em_arg_maybe_slice(e, sb, ex->args[i], ep)
        }
        if (ex->variadic_start > 0) nc_sb_append(sb, ", ")
        usize vc = ex->arg_count - ex->variadic_start
        const char *sl = nc_em_slice_name(e, ex->variadic_elem)
        if (vc == 0) {
            nc_sb_printf(sb, "(%s){ NULL, 0 }", sl)
        } else {
            nc_sb_printf(sb, "(%s){ (", sl)
            nc_em_type_plain(e, sb, ex->variadic_elem)
            nc_sb_append(sb, "[]){ ")
            for (usize i = ex->variadic_start; i < ex->arg_count; ++i) {
                if (i > ex->variadic_start) nc_sb_append(sb, ", ")
                nc_em_expr(e, sb, ex->args[i], ex->variadic_elem)
            }
            nc_sb_printf(sb, " }, %zu }", vc)
        }
        nc_sb_append_c(sb, ')')
        return
    }
    AstType cstr_ty = {0}
    AstType ch_ty = {0}
    AstType cwstr_ty = {0}
    AstType wch_ty = {0}
    ch_ty.kind = .TY_CHAR
    ch_ty.is_const = true
    cstr_ty.kind = .TY_PTR
    cstr_ty.base = &ch_ty
    wch_ty.kind = .TY_WCHAR
    wch_ty.is_const = true
    cwstr_ty.kind = .TY_PTR
    cwstr_ty.base = &wch_ty
    bool c_str_api = (fdecl == nil && nc_is_c_str_api(cname))
    bool c_wstr_api = (fdecl == nil && !c_str_api && nc_is_c_wstr_api(cname))
    for (usize i = 0; i < ex->arg_count; ++i) {
        if (i > 0) nc_sb_append(sb, ", ")
        AstType *ep = nil
        if (fdecl != nil && i < fdecl->param_count) ep = fdecl->params[i].ty
        if (ep == nil &&
            (c_str_api || (fdecl != nil && fdecl->is_c_varargs))) {
            ep = &cstr_ty
        }
        if (ep == nil && c_wstr_api) ep = &cwstr_ty
        nc_em_arg_maybe_slice(e, sb, ex->args[i], ep)
    }
    nc_sb_append_c(sb, ')')
}
