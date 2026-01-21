#include "sema/sema.h"

#include <string.h>

static bool is_interp_host(const AstExpr *callee)
{
    if (!callee || callee->kind != EX_IDENT || !callee->text) return false;
    return strcmp(callee->text, "println") == 0 ||
           strcmp(callee->text, "eprintln") == 0 ||
           strcmp(callee->text, "wprintln") == 0 ||
           strcmp(callee->text, "fmt_buf") == 0 ||
           strcmp(callee->text, "wfmt_buf") == 0;
}

static bool expr_touches_self_root(const AstExpr *e)
{
    while (e) {
        if (e->kind == EX_IDENT && e->text && strcmp(e->text, "self") == 0) {
            return true;
        }
        if (e->kind == EX_MEMBER || e->kind == EX_INDEX) {
            e = e->a;
            continue;
        }
        return false;
    }
    return false;
}

static bool is_assign_op(TokenKind op)
{
    switch (op) {
        case TOK_EQ: case TOK_PLUSEQ: case TOK_MINUSEQ: case TOK_STAREQ:
        case TOK_SLASHEQ: case TOK_PERCENTEQ: case TOK_AMPEQ: case TOK_PIPEEQ:
        case TOK_CARETEQ: case TOK_LSHIFTEQ: case TOK_RSHIFTEQ:
            return true;
        default:
            return false;
    }
}

void s_check_interp(Sema *s, AstExpr *e)
{
    if (!s->in_interp_call) {
        diag_error_hint(s->diag, e->loc,
                        "use fmt_buf(buf, \"...\") or println(\"...\")",
                        "standalone interpolated strings are disallowed "
                        "(no hidden heap allocation)");
    }
    for (size_t i = 0; i < e->part_count; ++i) {
        if (e->parts[i].expr) {
            s_check_expr(s, e->parts[i].expr, NULL);
        }
    }
    if (e->is_wide) {
        s->usage->headers |= STD_WCHAR;
        s->usage->rt_wstr = true;
    } else {
        s->usage->headers |= STD_STDIO;
        s->usage->rt_str = true;
    }
}

static AstType *check_member(Sema *s, AstExpr *e, bool is_callee)
{
    /* Check Type.variant / Type.method (static ref, enum, error) */
    if (e->a && e->a->kind == EX_IDENT && e->a->text) {
        Symbol *ts = s_lookup_type(s, e->a->text);
        Symbol *ls = s_lookup(s, e->a->text);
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

    AstType *bt = s_check_expr(s, e->a, NULL);
    if (!bt) return NULL;
    AstType *ub = s_unwrap_typedef(s, bt);

    bool is_implicit_self = (s->cur_fn && s->cur_fn->owner_type &&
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
    if (target && target->kind == TY_STR && e->text &&
        strcmp(e->text, "len") == 0) {
        return s_make_type(s, TY_USIZE, e->loc);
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
    }
    if (target && target->kind == TY_ERROR && strcmp(e->text, "name") == 0) {
        AstType *cp = s_make_type(s, TY_PTR, e->loc);
        cp->base = s_make_type(s, TY_CHAR, e->loc);
        cp->base->is_const = true;
        return cp;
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

AstType *s_check_expr(Sema *s, AstExpr *e, AstType *expected)
{
    if (!e) return NULL;
    AstType *res = NULL;

    switch (e->kind) {
        case EX_INT:
            res = s_make_type(s, TY_I32, e->loc);
            break;
        case EX_FLOAT:
            res = s_make_type(s, TY_F64, e->loc);
            break;
        case EX_BOOL:
            s->usage->headers |= STD_STDBOOL;
            res = s_make_type(s, TY_BOOL, e->loc);
            break;
        case EX_CHAR:
            res = s_make_type(s, TY_CHAR, e->loc);
            break;
        case EX_WCHAR:
            s->usage->headers |= STD_WCHAR;
            res = s_make_type(s, TY_WCHAR, e->loc);
            break;
        case EX_STRING:
        case EX_RAW_STRING:
            if (expected && expected->kind == TY_PTR && expected->base &&
                expected->base->kind == TY_CHAR) {
                res = expected;
            } else {
                s->usage->headers |= STD_STDINT | STD_STDDEF;
                s->usage->rt_str = true;
                res = s_make_type(s, TY_STR, e->loc);
            }
            break;
        case EX_WSTRING:
            s->usage->headers |= STD_WCHAR | STD_STDDEF;
            if (expected && expected->kind == TY_PTR && expected->base &&
                expected->base->kind == TY_WCHAR) {
                res = expected;
            } else {
                s->usage->rt_wstr = true;
                res = s_make_type(s, TY_WSTR, e->loc);
            }
            break;
        case EX_INTERP:
            s_check_interp(s, e);
            res = s_make_type(s, e->is_wide ? TY_WSTR : TY_STR, e->loc);
            break;
        case EX_ENUM_LIT: {
            AstDecl *ed = s_resolve_type_decl(s, expected);
            if (!ed || (ed->kind != DK_ENUM && ed->kind != DK_ERROR)) {
                diag_error_hint(s->diag, e->loc,
                                "qualify explicitly as EnumType.Variant",
                                "cannot infer enum type for '.%s'", e->text);
            } else {
                e->target_type = expected;
                res = expected;
            }
            break;
        }
        case EX_IDENT: {
            if (strcmp(e->text, "nil") == 0) {
                s->usage->headers |= STD_STDDEF;
                res = s_make_type(s, TY_PTR, e->loc);
                res->base = s_make_type(s, TY_VOID, e->loc);
                break;
            }
            if (strcmp(e->text, "EmptyError") == 0) {
                std_req_error(s->usage, s->arena,
                              "NC_ERR_EmptyError", "EmptyError");
                s->usage->rt_empty_err = true;
                res = s_make_type(s, TY_ERROR, e->loc);
                break;
            }
            Symbol *sym = s_lookup(s, e->text);
            if (sym) {
                e->resolved_fn = sym->c_name;
                res = sym->ty;
            } else if (std_mark_symbol(s->usage, e->text)) {
                res = NULL;
            }
            break;
        }
        case EX_MEMBER:
            res = check_member(s, e, false);
            break;
        case EX_CALL: {
            bool host = is_interp_host(e->a);
            if (host) {
                const char *fn = e->a->text;
                if (strcmp(fn, "println") == 0 ||
                    strcmp(fn, "eprintln") == 0) {
                    s->usage->headers |= STD_STDIO;
                    s->usage->rt_str = true;
                } else if (strcmp(fn, "fmt_buf") == 0) {
                    s->usage->headers |= STD_STDIO | STD_STRING;
                    s->usage->rt_str = true;
                    s->usage->rt_fmt = true;
                    res = s_make_type(s, TY_STR, e->loc);
                } else if (strcmp(fn, "wprintln") == 0) {
                    s->usage->headers |= STD_WCHAR;
                    s->usage->rt_wstr = true;
                } else if (strcmp(fn, "wfmt_buf") == 0) {
                    s->usage->headers |= STD_WCHAR;
                    s->usage->rt_wstr = true;
                    s->usage->rt_wfmt = true;
                    res = s_make_type(s, TY_WSTR, e->loc);
                }
            }
            AstType *ct = NULL;
            if (e->a && e->a->kind == EX_MEMBER) {
                ct = check_member(s, e->a, true);
            } else if (!host) {
                ct = s_check_expr(s, e->a, NULL);
            }
            if (!res) res = ct;
            if (e->a && e->a->kind == EX_IDENT && e->a->text &&
                strcmp(e->a->text, "exit") == 0) {
                s->usage->headers |= STD_STDLIB;
            }
            bool prev_ic = s->in_interp_call;
            if (host) s->in_interp_call = true;
            AstDecl *fdecl = NULL;
            if (e->a && e->a->kind == EX_IDENT) {
                Symbol *fs = s_lookup(s, e->a->text);
                if (fs && fs->kind == SYM_FUNC) fdecl = fs->decl;
            }
            for (size_t i = 0; i < e->arg_count; ++i) {
                AstType *ep = (fdecl && i < fdecl->param_count)
                                  ? fdecl->params[i].ty
                                  : NULL;
                s_check_expr(s, e->args[i], ep);
            }
            s->in_interp_call = prev_ic;
            break;
        }
        case EX_ALLOC: {
            s->usage->headers |= STD_STDLIB;
            s->usage->rt_oom_err = true;
            std_req_error(s->usage, s->arena,
                          "NC_ERR_OutOfMemory", "OutOfMemory");
            std_mark_type(s->usage, e->target_type);
            for (size_t i = 0; i < e->arg_count; ++i) {
                s_check_expr(s, e->args[i], NULL);
            }
            AstType *pt = s_make_type(s, TY_PTR, e->loc);
            pt->base = e->target_type;
            AstType *rt = s_make_type(s, TY_RESULT, e->loc);
            rt->base = pt;
            std_req_result(s->usage, s->arena, pt);
            res = rt;
            break;
        }
        case EX_EMBED: {
            s->usage->headers |= STD_STDINT | STD_STDDEF;
            AstType *u8t = s_make_type(s, TY_U8, e->loc);
            u8t->is_const = true;
            std_req_slice(s->usage, s->arena, u8t);
            res = s_make_type(s, TY_SLICE, e->loc);
            res->base = u8t;
            break;
        }
        case EX_TODO:
            s->usage->rt_trap = true;
            res = s_make_type(s, TY_VOID, e->loc);
            break;
        case EX_BINARY: {
            AstType *lt = s_check_expr(s, e->a, NULL);
            AstType *rt = s_check_expr(s, e->b, lt);
            if (is_assign_op(e->op) && expr_touches_self_root(e->a)) {
                s->saw_self_mut = true;
            }
            if ((e->op == TOK_EQEQ || e->op == TOK_BANGEQ) &&
                lt && (lt->kind == TY_STR || lt->kind == TY_WSTR)) {
                s->usage->headers |= STD_STRING;
                res = s_make_type(s, TY_BOOL, e->loc);
            } else if (e->op == TOK_QQUESTION) {
                res = lt ? lt : rt;
            } else if (e->op == TOK_PLUS_PIPE || e->op == TOK_MINUS_PIPE ||
                       e->op == TOK_STAR_PIPE) {
                s->usage->rt_sat = true;
                s->usage->headers |= STD_STDINT;
                res = lt;
            } else if (e->op == TOK_EQEQ || e->op == TOK_BANGEQ ||
                       e->op == TOK_LT || e->op == TOK_LTEQ ||
                       e->op == TOK_GT || e->op == TOK_GTEQ ||
                       e->op == TOK_AMPAMP || e->op == TOK_PIPEPIPE ||
                       e->op == TOK_KW_IN) {
                s->usage->headers |= STD_STDBOOL;
                res = s_make_type(s, TY_BOOL, e->loc);
            } else {
                res = lt ? lt : rt;
            }
            break;
        }
        case EX_UNARY:
            res = s_check_expr(s, e->a, NULL);
            if ((e->op == TOK_PLUSPLUS || e->op == TOK_MINUSMINUS) &&
                expr_touches_self_root(e->a)) {
                s->saw_self_mut = true;
            }
            break;
        case EX_POSTFIX: {
            AstType *bt = s_check_expr(s, e->a, NULL);
            if ((e->op == TOK_PLUSPLUS || e->op == TOK_MINUSMINUS) &&
                expr_touches_self_root(e->a)) {
                s->saw_self_mut = true;
            }
            if (e->op == TOK_QUESTION && bt && bt->kind == TY_RESULT) {
                if (!s->cur_fn || !s->cur_fn->ty ||
                    s->cur_fn->ty->kind != TY_RESULT) {
                    diag_error_hint(s->diag, e->loc,
                                    "handle with 'catch' or change return "
                                    "type to T!",
                                    "'?' requires enclosing T! function");
                }
                res = bt->base;
            } else {
                res = bt;
            }
            break;
        }
        case EX_TERNARY:
            s_check_expr(s, e->a, NULL);
            res = s_check_expr(s, e->b, expected);
            s_check_expr(s, e->c, res ? res : expected);
            break;
        case EX_CAST:
        case EX_BITCAST:
            std_mark_type(s->usage, e->target_type);
            s_check_expr(s, e->a, NULL);
            if (e->kind == EX_BITCAST) s->usage->headers |= STD_STRING;
            res = e->target_type;
            break;
        case EX_SIZEOF_TYPE:
        case EX_ALIGNOF_TYPE:
            std_mark_type(s->usage, e->target_type);
            res = s_make_type(s, TY_USIZE, e->loc);
            break;
        case EX_SIZEOF_EXPR:
            s_check_expr(s, e->a, NULL);
            res = s_make_type(s, TY_USIZE, e->loc);
            break;
        case EX_INDEX: {
            AstType *bt = s_check_expr(s, e->a, NULL);
            s_check_expr(s, e->b, NULL);
            if (bt && bt->kind == TY_SLICE) {
                s->usage->rt_bounds = true;
                res = bt->base;
            } else if (bt && (bt->kind == TY_ARRAY || bt->kind == TY_PTR)) {
                res = bt->base;
            } else if (bt && bt->kind == TY_STR) {
                s->usage->rt_bounds = true;
                res = s_make_type(s, TY_U8, e->loc);
            } else if (bt && bt->kind == TY_WSTR) {
                s->usage->rt_bounds = true;
                res = s_make_type(s, TY_WCHAR, e->loc);
            }
            break;
        }
        case EX_SLICE: {
            AstType *bt = s_check_expr(s, e->a, NULL);
            s_check_expr(s, e->b, NULL);
            s_check_expr(s, e->c, NULL);
            s->usage->rt_bounds = true;
            if (bt && bt->base) {
                std_req_slice(s->usage, s->arena, bt->base);
                res = s_make_type(s, TY_SLICE, e->loc);
                res->base = bt->base;
            }
            break;
        }
        case EX_COMPOUND:
            if (e->target_type) std_mark_type(s->usage, e->target_type);
            for (size_t i = 0; i < e->init_count; ++i) {
                s_check_expr(s, e->inits[i].value, NULL);
            }
            res = e->target_type ? e->target_type : expected;
            break;
        case EX_CATCH: {
            AstType *bt = s_check_expr(s, e->a, NULL);
            AstType *ok_ty = (bt && bt->kind == TY_RESULT) ? bt->base : bt;
            if (e->catch_clause.fallback_expr) {
                s_check_expr(s, e->catch_clause.fallback_expr, ok_ty);
            }
            if (e->catch_clause.handler_stmt) {
                s_push_scope(s);
                if (e->catch_clause.err_name) {
                    AstType *et = s_make_type(s, TY_ERROR, e->loc);
                    s_add_sym(s, s->scope, SYM_VAR,
                              e->catch_clause.err_name, et, NULL);
                }
                s_check_stmt(s, e->catch_clause.handler_stmt);
                s_pop_scope(s);
            }
            res = ok_ty;
            break;
        }
        case EX_SWITCH: {
            AstType *st_ty = s_check_expr(s, e->a, NULL);
            bool has_def = false;
            for (size_t i = 0; i < e->arm_count; ++i) {
                SwitchArm *arm = &e->arms[i];
                if (arm->is_default) has_def = true;
                for (size_t j = 0; j < arm->pat_count; ++j) {
                    if (arm->pats[j].lo) {
                        s_check_expr(s, arm->pats[j].lo, st_ty);
                    }
                    if (arm->pats[j].hi) {
                        s_check_expr(s, arm->pats[j].hi, st_ty);
                    }
                }
                if (arm->guard) s_check_expr(s, arm->guard, NULL);
                AstType *bt = arm->body_expr
                                  ? s_check_expr(s, arm->body_expr, expected)
                                  : NULL;
                if (!res && bt) res = bt;
                if (arm->body_stmt) s_check_stmt(s, arm->body_stmt);
            }
            if (!has_def) {
                s->usage->rt_trap = true;
            }
            if (!res) res = expected;
            break;
        }
    }

    e->ty = res;
    return res;
}
