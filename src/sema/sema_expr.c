#include "sema/sema.h"

#include <string.h>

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

AstType *s_check_interp(Sema *s, AstExpr *e, AstType *expected)
{
    for (size_t i = 0; i < e->part_count; ++i) {
        if (e->parts[i].expr) {
            s_check_expr(s, e->parts[i].expr, NULL);
        }
    }
    if (s->in_interp_call) {
        if (e->is_wide) {
            s->usage->headers |= STD_WCHAR;
            s->usage->rt_wstr = true;
            return s_make_type(s, TY_WSTR, e->loc);
        }
        s->usage->headers |= STD_STDIO;
        s->usage->rt_str = true;
        return s_make_type(s, TY_STR, e->loc);
    }
    if (e->is_wide) {
        diag_error_hint(s->diag, e->loc,
                        "use wfmt_buf(wbuf, L\"...\") or wprintln(L\"...\")",
                        "standalone wide interpolated strings are disallowed");
        s->usage->headers |= STD_WCHAR;
        s->usage->rt_wstr = true;
        return s_make_type(s, TY_WSTR, e->loc);
    }
    s->usage->rt_string = true;
    s->usage->rt_string_fmt = true;
    s->usage->rt_str = true;
    s->usage->rt_trap = true;
    s->usage->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                         STD_STRING | STD_STDBOOL | STD_STDARG;
    if (expected && expected->kind == TY_STR) {
        diag_error_hint(s->diag, e->loc,
                        "change the type to 'String' (owned, auto-freed) "
                        "or use fmt_buf(buf, \"...\")",
                        "interpolated string produces an owned 'String', "
                        "not a borrowed 'str'");
    }
    return s_make_type(s, TY_STRING, e->loc);
}

AstType *s_check_expr(Sema *s, AstExpr *e, AstType *expected)
{
    if (!e) return NULL;
    AstType *res = NULL;

    switch (e->kind) {
        case EX_INT:
            res = s_make_type(s, TY_I32, e->loc);
            break;
        case EX_FLOAT: {
            bool is_f32 = (e->text_len > 0u &&
                           (e->text[e->text_len - 1u] == 'f' ||
                            e->text[e->text_len - 1u] == 'F'));
            res = s_make_type(s, is_f32 ? TY_F32 : TY_F64, e->loc);
            break;
        }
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
                (expected->base->kind == TY_CHAR ||
                 expected->base->kind == TY_VOID)) {
                res = expected;
            } else if (expected && expected->kind == TY_STRING) {
                std_mark_type(s->usage, expected);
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
            res = s_check_interp(s, e, expected);
            break;
        case EX_ENUM_LIT: {
            AstDecl *ed = s_resolve_type_decl(s, expected);
            if (!ed || (ed->kind != DK_ENUM && ed->kind != DK_ERROR &&
                        ed->kind != DK_TAGGED_UNION)) {
                diag_error_hint(s->diag, e->loc,
                                "qualify explicitly as EnumType.Variant",
                                "cannot infer enum type for '.%s'", e->text);
            } else {
                e->target_type = expected;
                if (ed->kind == DK_TAGGED_UNION) {
                    StrBuf cb;
                    sb_init(&cb);
                    sb_printf(&cb, "%s__%s", ed->name, e->text);
                    e->tagged_ctor = arena_strdup(s->arena,
                                                  sb_cstr(&cb), cb.len);
                    sb_free(&cb);
                }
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
            } else if (e->text && e->text[0] == '_' && e->text[1] == '\0') {
                diag_error_hint(s->diag, e->loc,
                                "give the variable or parameter a name "
                                "to read it",
                                "'_' is a discard placeholder and "
                                "cannot be read");
            } else if (std_mark_symbol(s->usage, e->text)) {
                res = NULL;
            }
            break;
        }
        case EX_MEMBER:
            res = s_check_member(s, e, false);
            break;
        case EX_CALL:
            res = s_check_call(s, e, expected);
            break;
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
        case EX_NAMEOF:
            s->usage->headers |= STD_STDINT | STD_STDDEF;
            s->usage->rt_str = true;
            res = s_make_type(s, TY_STR, e->loc);
            break;
        case EX_TYPEINFO:
            e->target_type = s_resolve_type(s, e->target_type);
            std_mark_type(s->usage, e->target_type);
            s->usage->rt_typeinfo = true;
            s->usage->rt_str = true;
            res = s_make_type(s, TY_NAMED, e->loc);
            res->name = intern_cstr(s->intern, "nc_type_info");
            break;
        case EX_COMPTIME_SWITCH: {
            AstType *scrut = s_resolve_type(s, e->target_type);
            AstExpr *chosen = NULL;
            AstExpr *def_ex = NULL;
            for (size_t i = 0; i < e->arm_count; ++i) {
                SwitchArm *arm = &e->arms[i];
                if (arm->is_default) {
                    def_ex = arm->body_expr;
                    continue;
                }
                for (size_t j = 0; j < arm->pat_count; ++j) {
                    AstType *pt = s_resolve_type(s, arm->pats[j].pat_type);
                    if (s_type_eq(s, scrut, pt)) {
                        chosen = arm->body_expr;
                        break;
                    }
                }
                if (chosen) break;
            }
            if (!chosen) chosen = def_ex;
            if (!chosen) {
                diag_error(s->diag, e->loc,
                           "no matching arm in comptime switch");
                break;
            }
            e->a = chosen;
            res = s_check_expr(s, chosen, expected);
            break;
        }
        case EX_IN_RANGE:
            s_check_expr(s, e->a, NULL);
            s_check_expr(s, e->b, e->a->ty);
            s_check_expr(s, e->c, e->a->ty);
            s->usage->headers |= STD_STDBOOL;
            res = s_make_type(s, TY_BOOL, e->loc);
            break;
        case EX_BINARY: {
            if (e->op == TOK_EQ && e->a && e->a->kind == EX_IDENT &&
                e->a->text && e->a->text[0] == '_' && e->a->text[1] == '\0' &&
                !s_lookup(s, "_")) {
                AstType *rt = s_check_expr(s, e->b, NULL);
                if (rt && rt->kind == TY_RESULT && e->b->kind != EX_CATCH &&
                    !(e->b->kind == EX_POSTFIX && e->b->op == TOK_QUESTION)) {
                    e->b->auto_unwrap = true;
                    s->usage->rt_trap = true;
                    rt = rt->base;
                }
                e->is_discard_assign = true;
                res = rt ? rt : s_make_type(s, TY_VOID, e->loc);
                break;
            }
            AstType *lt = s_check_expr(s, e->a, NULL);
            if (lt && lt->kind == TY_RESULT && e->a->kind != EX_CATCH &&
                !(e->a->kind == EX_POSTFIX && e->a->op == TOK_QUESTION)) {
                e->a->auto_unwrap = true;
                s->usage->rt_trap = true;
                lt = lt->base;
            }
            AstType *rt = s_check_expr(s, e->b, lt);
            if (rt && rt->kind == TY_RESULT && e->b->kind != EX_CATCH &&
                !(e->b->kind == EX_POSTFIX && e->b->op == TOK_QUESTION)) {
                e->b->auto_unwrap = true;
                s->usage->rt_trap = true;
                rt = rt->base;
            }
            if (is_assign_op(e->op) && expr_touches_self_root(e->a)) {
                s->saw_self_mut = true;
            }
            if (e->op == TOK_EQ && e->a && e->a->kind == EX_INDEX &&
                e->a->a && e->a->a->ty && e->a->a->ty->kind == TY_MAP) {
                AstType *mt = e->a->a->ty;
                AstType *kt = e->a->b->ty;
                if (kt && !s_type_eq(s, kt, mt->base)) {
                    diag_error_hint(s->diag, e->a->b->loc,
                                    "pass a key of exact map key type",
                                    "map key type mismatch");
                }
                e->is_map_set = true;
                res = mt->val_ty;
                break;
            }
            if ((e->op == TOK_EQEQ || e->op == TOK_BANGEQ) &&
                ((lt && lt->kind == TY_STRING) ||
                 (rt && rt->kind == TY_STRING))) {
                s->usage->rt_string = true;
                s->usage->headers |= STD_STRING | STD_STDBOOL;
                res = s_make_type(s, TY_BOOL, e->loc);
            } else if ((e->op == TOK_EQEQ || e->op == TOK_BANGEQ) &&
                       lt && (lt->kind == TY_STR || lt->kind == TY_WSTR)) {
                s->usage->headers |= STD_STRING | STD_STDBOOL;
                if (lt->kind == TY_STR) s->usage->rt_str_eq = true;
                else s->usage->rt_wstr_eq = true;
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
        case EX_UNARY: {
            AstType *ot = s_check_expr(s, e->a, NULL);
            if ((e->op == TOK_PLUSPLUS || e->op == TOK_MINUSMINUS) &&
                expr_touches_self_root(e->a)) {
                s->saw_self_mut = true;
            }
            if (e->op == TOK_AMP && ot) {
                if (expr_touches_self_root(e->a)) {
                    s->saw_self_mut = true;
                }
                AstType *pt = s_make_type(s, TY_PTR, e->loc);
                pt->base = ot;
                res = pt;
            } else if (e->op == TOK_STAR && ot && ot->kind == TY_PTR) {
                res = ot->base;
            } else {
                res = ot;
            }
            break;
        }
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
            } else if (bt && bt->kind == TY_MAP) {
                AstType *kt = e->b->ty;
                if (kt && !s_type_eq(s, kt, bt->base)) {
                    diag_error_hint(s->diag, e->b->loc,
                                    "pass a key of exact map key type",
                                    "map key type mismatch");
                }
                s->usage->rt_trap = true;
                res = bt->val_ty;
            } else if (bt && (bt->kind == TY_ARRAY || bt->kind == TY_PTR)) {
                res = bt->base;
            } else if (bt && bt->kind == TY_STR) {
                s->usage->rt_bounds = true;
                res = s_make_type(s, TY_U8, e->loc);
            } else if (bt && bt->kind == TY_STRING) {
                s->usage->rt_bounds = true;
                s->usage->rt_string = true;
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
        case EX_MAP_LIT:
            if (expected && expected->kind == TY_MAP) {
                std_req_map(s->usage, s->arena, expected->base,
                            expected->val_ty);
                for (size_t i = 0; i < e->init_count; ++i) {
                    AstType *kt = s_check_expr(s, e->inits[i].index_expr,
                                               expected->base);
                    if (kt && !s_type_eq(s, kt, expected->base)) {
                        diag_error_hint(s->diag, e->inits[i].index_expr->loc,
                                        "pass a key of exact map key type",
                                        "map key type mismatch");
                    }
                    s_check_expr(s, e->inits[i].value, expected->val_ty);
                }
                e->target_type = expected;
                res = expected;
            } else {
                diag_error(s->diag, e->loc,
                           "cannot infer map type for map literal");
            }
            break;
        case EX_COMPOUND:
            if (e->target_type) {
                e->target_type = s_resolve_type(s, e->target_type);
                std_mark_type(s->usage, e->target_type);
            }
            res = e->target_type ? e->target_type : expected;
            {
                AstDecl *sd = (res && res->kind == TY_NAMED)
                                  ? s_resolve_type_decl(s, res) : NULL;
                bool is_arr = (res && res->kind == TY_ARRAY && res->base);
                for (size_t i = 0; i < e->init_count; ++i) {
                    AstType *fexp = NULL;
                    if (is_arr) {
                        fexp = res->base;
                    } else if (sd && sd->kind == DK_STRUCT) {
                        if (e->inits[i].is_designator_field) {
                            for (size_t fi = 0; fi < sd->field_count; ++fi) {
                                if (strcmp(sd->fields[fi].name,
                                           e->inits[i].field_name) == 0) {
                                    fexp = sd->fields[fi].ty;
                                    break;
                                }
                            }
                        } else if (i < sd->field_count) {
                            fexp = sd->fields[i].ty;
                        }
                    }
                    s_check_expr(s, e->inits[i].value, fexp);
                }
            }
            if (res && res->kind == TY_NAMED) {
                AstDecl *sd = s_resolve_type_decl(s, res);
                if (sd && sd->kind == DK_STRUCT &&
                    (e->init_count == 0u ||
                     e->inits[0].is_designator_field)) {
                    for (size_t fi = 0; fi < sd->field_count; ++fi) {
                        if (!sd->fields[fi].def_val) continue;
                        bool present = false;
                        for (size_t i = 0; i < e->init_count; ++i) {
                            if (e->inits[i].is_designator_field &&
                                strcmp(e->inits[i].field_name,
                                       sd->fields[fi].name) == 0) {
                                present = true;
                                break;
                            }
                        }
                        if (!present) {
                            size_t nc = e->init_count + 1u;
                            InitItem *ni = (InitItem *)arena_alloc(
                                s->arena, nc * sizeof(InitItem));
                            memcpy(ni, e->inits,
                                   e->init_count * sizeof(InitItem));
                            memset(&ni[e->init_count], 0, sizeof(InitItem));
                            ni[e->init_count].is_designator_field = true;
                            ni[e->init_count].field_name = sd->fields[fi].name;
                            ni[e->init_count].value = sd->fields[fi].def_val;
                            e->inits = ni;
                            e->init_count = nc;
                        }
                    }
                }
            }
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
                s_push_scope(s);
                for (size_t j = 0; j < arm->pat_count; ++j) {
                    if (arm->pats[j].lo) {
                        s_check_expr(s, arm->pats[j].lo, st_ty);
                    }
                    if (arm->pats[j].hi) {
                        s_check_expr(s, arm->pats[j].hi, st_ty);
                    }
                    if (arm->pats[j].bind_name) {
                        s_add_sym(s, s->scope, SYM_VAR,
                                  arm->pats[j].bind_name,
                                  arm->pats[j].bind_type, NULL);
                    }
                }
                if (arm->guard) s_check_expr(s, arm->guard, NULL);
                AstType *bt = arm->body_expr
                                  ? s_check_expr(s, arm->body_expr, expected)
                                  : NULL;
                if (bt && bt->kind == TY_RESULT &&
                    expected && expected->kind != TY_RESULT &&
                    arm->body_expr->kind != EX_CATCH) {
                    arm->body_expr->auto_unwrap = true;
                    s->usage->rt_trap = true;
                    bt = bt->base;
                }
                if (!res && bt) res = bt;
                if (arm->body_stmt) s_check_stmt(s, arm->body_stmt);
                s_pop_scope(s);
            }
            s_check_switch_dups(s, e->arms, e->arm_count, st_ty, e->loc);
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
