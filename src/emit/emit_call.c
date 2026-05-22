#include "emit/emit.h"

#include <string.h>

static bool is_c_str_api(const char *name)
{
    if (!name) return false;
    return strcmp(name, "strcmp") == 0 || strcmp(name, "strncmp") == 0 ||
           strcmp(name, "strlen") == 0 || strcmp(name, "strcpy") == 0 ||
           strcmp(name, "strncpy") == 0 || strcmp(name, "strcat") == 0 ||
           strcmp(name, "strncat") == 0 || strcmp(name, "strstr") == 0 ||
           strcmp(name, "puts") == 0 || strcmp(name, "fputs") == 0 ||
           strcmp(name, "printf") == 0 || strcmp(name, "fprintf") == 0 ||
           strcmp(name, "sprintf") == 0 || strcmp(name, "snprintf") == 0 ||
           strcmp(name, "vsnprintf") == 0 || strcmp(name, "vfprintf") == 0 ||
           strcmp(name, "strchr") == 0 || strcmp(name, "strrchr") == 0 ||
           strcmp(name, "remove") == 0 || strcmp(name, "popen") == 0 ||
           strcmp(name, "_popen") == 0 || strcmp(name, "mkdir") == 0 ||
           strcmp(name, "opendir") == 0 || strcmp(name, "stat") == 0 ||
           strcmp(name, "memcmp") == 0 || strcmp(name, "memcpy") == 0 ||
           strcmp(name, "memmove") == 0 || strcmp(name, "memchr") == 0 ||
           strcmp(name, "fopen") == 0;
}

static bool is_c_wstr_api(const char *name)
{
    if (!name) return false;
    return strcmp(name, "wcslen") == 0 || strcmp(name, "wcscmp") == 0 ||
           strcmp(name, "wprintf") == 0 || strcmp(name, "swprintf") == 0;
}

void em_call_expr(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (ex->a && ex->a->kind == EX_IDENT &&
        (strcmp(ex->a->text, "println") == 0 ||
         strcmp(ex->a->text, "eprintln") == 0 ||
         strcmp(ex->a->text, "wprintln") == 0 ||
         strcmp(ex->a->text, "fmt_buf") == 0 ||
         strcmp(ex->a->text, "wfmt_buf") == 0)) {
        em_interp_call(e, sb, ex);
        return;
    }
    if (ex->tagged_ctor) {
        sb_append(sb, ex->tagged_ctor);
        sb_append_c(sb, '(');
        for (size_t i = 0; i < ex->arg_count; ++i) {
            if (i > 0u) sb_append(sb, ", ");
            em_expr(e, sb, ex->args[i], NULL);
        }
        sb_append_c(sb, ')');
        return;
    }
    if (em_map_call(e, sb, ex)) {
        return;
    }
    if (em_str_call(e, sb, ex)) {
        return;
    }
    if (ex->a && ex->a->kind == EX_IDENT &&
        strcmp(ex->a->text, "to_cstr") == 0 && ex->arg_count >= 2u) {
        AstType u8t;
        memset(&u8t, 0, sizeof(u8t));
        u8t.kind = TY_U8;
        sb_append(sb, "nc_to_cstr(");
        em_slice_or_arr(e, sb, ex->args[0], &u8t);
        sb_append(sb, ", ");
        em_expr(e, sb, ex->args[1], NULL);
        sb_append_c(sb, ')');
        return;
    }
    if (em_sort_call(e, sb, ex)) {
        return;
    }
    if (em_bsearch_call(e, sb, ex)) {
        return;
    }
    if (ex->a && ex->a->kind == EX_MEMBER && !ex->a->is_static_ref) {
        const char *mn = ex->a->text;
        const AstExpr *recv = ex->a->a;
        if (ex->a->is_method_call && ex->a->resolved_fn) {
            if (ex->a->is_value_method) {
                sb_printf(sb, "%s(%s", ex->a->resolved_fn,
                          ex->a->is_arrow ? "*(" : "");
                if (!ex->a->is_arrow && e->usage->rt_str_own &&
                    recv->ty && recv->ty->kind == TY_STR) {
                    em_str_temp(e, sb, recv);
                } else {
                    em_expr(e, sb, recv, NULL);
                }
                if (ex->a->is_arrow) sb_append_c(sb, ')');
            } else {
                sb_printf(sb, "%s(%s", ex->a->resolved_fn,
                          ex->a->is_arrow ? "" : "&");
                em_expr(e, sb, recv, NULL);
            }
            for (size_t i = 0; i < ex->arg_count; ++i) {
                sb_append(sb, ", ");
                em_expr(e, sb, ex->args[i], NULL);
            }
            sb_append_c(sb, ')');
            return;
        }
        if (strcmp(mn, "is_alpha") == 0) {
            sb_append(sb, "(iswalpha(");
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ") != 0)");
            return;
        }
        if (strcmp(mn, "to_upper") == 0) {
            sb_append(sb, "(wchar_t)towupper(");
            em_expr(e, sb, recv, NULL);
            sb_append_c(sb, ')');
            return;
        }
        if (strcmp(mn, "starts_with") == 0) {
            sb_append(sb, "nc_wstr_starts_with(");
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ", ");
            em_expr(e, sb, ex->args[0], NULL);
            sb_append_c(sb, ')');
            return;
        }
        if (strcmp(mn, "to_utf8") == 0) {
            AstType u8t;
            memset(&u8t, 0, sizeof(u8t));
            u8t.kind = TY_U8;
            sb_append(sb, "nc_wstr_to_utf8(");
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ", ");
            em_slice_or_arr(e, sb, ex->args[0], &u8t);
            sb_append_c(sb, ')');
            return;
        }
        if (strcmp(mn, "to_wstr") == 0) {
            AstType wct;
            memset(&wct, 0, sizeof(wct));
            wct.kind = TY_WCHAR;
            sb_append(sb, "nc_str_to_wstr(");
            em_expr(e, sb, recv, NULL);
            sb_append(sb, ", ");
            em_slice_or_arr(e, sb, ex->args[0], &wct);
            sb_append_c(sb, ')');
            return;
        }
    }
    em_expr(e, sb, ex->a, NULL);
    sb_append_c(sb, '(');
    AstDecl *fdecl = NULL;
    const char *cname = NULL;
    if (ex->a && ex->a->kind == EX_IDENT) {
        cname = ex->a->text;
        Symbol *fs = s_lookup(e->sema, cname);
        if (fs && fs->kind == SYM_FUNC) fdecl = fs->decl;
    }
    if (ex->has_variadic_pack) {
        for (size_t i = 0; i < ex->variadic_start; ++i) {
            if (i > 0u) sb_append(sb, ", ");
            AstType *ep = (fdecl && i < fdecl->param_count)
                              ? fdecl->params[i].ty : NULL;
            em_arg_maybe_slice(e, sb, ex->args[i], ep);
        }
        if (ex->variadic_start > 0u) sb_append(sb, ", ");
        size_t vc = ex->arg_count - ex->variadic_start;
        const char *sl = em_slice_name(e, ex->variadic_elem);
        if (vc == 0u) {
            sb_printf(sb, "(%s){ NULL, 0 }", sl);
        } else {
            sb_printf(sb, "(%s){ (", sl);
            em_type_plain(e, sb, ex->variadic_elem);
            sb_append(sb, "[]){ ");
            for (size_t i = ex->variadic_start; i < ex->arg_count; ++i) {
                if (i > ex->variadic_start) sb_append(sb, ", ");
                em_expr(e, sb, ex->args[i], ex->variadic_elem);
            }
            sb_printf(sb, " }, %zu }", vc);
        }
        sb_append_c(sb, ')');
        return;
    }
    AstType cstr_ty, ch_ty, cwstr_ty, wch_ty;
    memset(&cstr_ty, 0, sizeof(cstr_ty));
    memset(&ch_ty, 0, sizeof(ch_ty));
    memset(&cwstr_ty, 0, sizeof(cwstr_ty));
    memset(&wch_ty, 0, sizeof(wch_ty));
    ch_ty.kind = TY_CHAR; ch_ty.is_const = true;
    cstr_ty.kind = TY_PTR; cstr_ty.base = &ch_ty;
    wch_ty.kind = TY_WCHAR; wch_ty.is_const = true;
    cwstr_ty.kind = TY_PTR; cwstr_ty.base = &wch_ty;
    bool c_str_api = is_c_str_api(cname);
    bool c_wstr_api = is_c_wstr_api(cname);
    for (size_t i = 0; i < ex->arg_count; ++i) {
        if (i > 0u) sb_append(sb, ", ");
        AstType *ep = (fdecl && i < fdecl->param_count)
                          ? fdecl->params[i].ty
                          : NULL;
        if (!ep && c_str_api) ep = &cstr_ty;
        if (!ep && c_wstr_api) ep = &cwstr_ty;
        em_arg_maybe_slice(e, sb, ex->args[i], ep);
    }
    sb_append_c(sb, ')');
}
