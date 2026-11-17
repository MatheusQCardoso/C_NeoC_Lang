/* NeoC self-hosted C11 expression emitter */

include "emit_types"

static const char *nc_unary_op_str(TokenKind op) {
    switch (op) {
        case .TOK_PLUS:       return "+"
        case .TOK_MINUS:      return "-"
        case .TOK_BANG:       return "!"
        case .TOK_TILDE:      return "~"
        case .TOK_STAR:       return "*"
        case .TOK_AMP:        return "&"
        case .TOK_PLUSPLUS:   return "++"
        case .TOK_MINUSMINUS: return "--"
        default:             return ""
    }
}

static const char *nc_bin_op_str(TokenKind op) {
    switch (op) {
        case .TOK_PLUS: return "+"
        case .TOK_MINUS: return "-"
        case .TOK_STAR: return "*"
        case .TOK_SLASH: return "/"
        case .TOK_PERCENT: return "%"
        case .TOK_AMP: return "&"
        case .TOK_PIPE: return "|"
        case .TOK_CARET: return "^"
        case .TOK_LSHIFT: return "<<"
        case .TOK_RSHIFT: return ">>"
        case .TOK_EQ: return "="
        case .TOK_PLUSEQ: return "+="
        case .TOK_MINUSEQ: return "-="
        case .TOK_STAREQ: return "*="
        case .TOK_SLASHEQ: return "/="
        case .TOK_PERCENTEQ: return "%="
        case .TOK_AMPEQ: return "&="
        case .TOK_PIPEEQ: return "|="
        case .TOK_CARETEQ: return "^="
        case .TOK_LSHIFTEQ: return "<<="
        case .TOK_RSHIFTEQ: return ">>="
        case .TOK_EQEQ: return "=="
        case .TOK_BANGEQ: return "!="
        case .TOK_LT: return "<"
        case .TOK_LTEQ: return "<="
        case .TOK_GT: return ">"
        case .TOK_GTEQ: return ">="
        case .TOK_AMPAMP: return "&&"
        case .TOK_PIPEPIPE: return "||"
        default: return "+"
    }
}

static void nc_emit_alloc_expr(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    const char *res_t = nc_em_tmp(e, "al")
    const AstType *rb = (ex->ty != nil) ? ex->ty->base : nil
    const char *ptr_t = nc_em_res_name(e, rb)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "%s %s;\n", ptr_t, res_t)
    if (ex->arg_count >= 1) {
        StrBuf nbuf
        nc_sb_init(&nbuf)
        nc_em_expr(e, &nbuf, ex->args[0], nil)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s_n = %s;\n", res_t, nc_sb_cstr(&nbuf))
        nc_sb_free(&nbuf)
    } else {
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s_n = 1;\n", res_t)
    }
    nc_em_indent(e, &e->pre)
    nc_em_type_plain(e, &e->pre, ex->target_type)
    nc_sb_printf(&e->pre, " *%s_p = ", res_t)
    if (ex->is_calloc && ex->arg_count < 2) {
        nc_sb_printf(&e->pre, "calloc(%s_n, sizeof(", res_t)
        nc_em_type_plain(e, &e->pre, ex->target_type)
        nc_sb_append(&e->pre, "));\n")
    } else {
        nc_sb_printf(&e->pre, "malloc(%s_n * sizeof(", res_t)
        nc_em_type_plain(e, &e->pre, ex->target_type)
        nc_sb_append(&e->pre, "));\n")
    }
    if (ex->is_calloc && ex->arg_count >= 2) {
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "if (%s_p) for (size_t __i = 0; ", res_t)
        nc_sb_printf(&e->pre, "__i < %s_n; ++__i) %s_p[__i] = ", res_t, res_t)
        nc_em_expr(e, &e->pre, ex->args[1], ex->target_type)
        nc_sb_append(&e->pre, ";\n")
    }
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "%s.err = %s_p ? NULL : &NC_ERR_OutOfMemory;\n",
                 res_t, res_t)
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "%s.val = %s_p;\n", res_t, res_t)
    nc_sb_append(sb, res_t)
}

static void nc_emit_expr_inner(Emitter *e, StrBuf *sb, const AstExpr *ex,
                               const AstType *expected)

void nc_em_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                const AstType *expected) {
    if (ex == nil) return
    if (ex->auto_unwrap && ex->ty != nil && ex->ty->kind == .TY_RESULT) {
        const char *au = nc_em_tmp(e, "au")
        StrBuf ibuf
        nc_sb_init(&ibuf)
        nc_emit_expr_inner(e, &ibuf, ex, nil)
        nc_em_indent(e, &e->pre)
        nc_em_type(e, &e->pre, ex->ty, au)
        nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&ibuf))
        nc_sb_free(&ibuf)
        nc_em_indent(e, &e->pre)
        const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""
        nc_sb_printf(&e->pre, "if (%s.err != NULL) nc_trap_err(%s.err, ",
                     au, au)
        nc_sb_printf(&e->pre, "\"%s\", %u);\n", fp, ex->loc.line)
        nc_sb_printf(sb, "%s.val", au)
        return
    }
    nc_emit_expr_inner(e, sb, ex, expected)
}

static bool nc_exp_is_cstr(const AstType *exp) {
    if (exp == nil || exp->base == nil) return false
    if (exp->kind == .TY_PTR) {
        return exp->base->kind == .TY_CHAR || exp->base->kind == .TY_VOID
    }
    return exp->kind == .TY_ARRAY && exp->base->kind == .TY_CHAR
}

static void nc_emit_expr_inner(Emitter *e, StrBuf *sb, const AstExpr *ex,
                               const AstType *expected) {
    if (ex == nil) return
    const char *fp = (e->cur_file_path != nil) ? e->cur_file_path : ""

    switch (ex->kind) {
        case .EX_INT:
            nc_em_int_lit(sb, ex->text, ex->text_len)
            break
        case .EX_FLOAT:
        case .EX_BOOL:
            nc_sb_append_n(sb, ex->text, ex->text_len)
            break
        case .EX_CHAR:
            nc_sb_printf(sb, "'%.*s'", (i32)ex->text_len, ex->text)
            break
        case .EX_WCHAR:
            nc_sb_printf(sb, "L'%.*s'", (i32)ex->text_len, ex->text)
            break
        case .EX_STRING:
            if (nc_exp_is_cstr(expected)) {
                nc_em_c_str_lit(sb, ex->text, ex->text_len, false)
            } else {
                nc_em_nc_str_lit(sb, ex->text, ex->text_len, false, false)
            }
            break
        case .EX_RAW_STRING:
            if (nc_exp_is_cstr(expected)) {
                nc_em_raw_str_lit(sb, ex->text, ex->text_len)
            } else {
                nc_em_nc_str_lit(sb, ex->text, ex->text_len, true, false)
            }
            break
        case .EX_WSTRING:
            if (expected != nil &&
                (expected->kind == .TY_PTR || expected->kind == .TY_ARRAY) &&
                expected->base != nil &&
                (expected->base->kind == .TY_WCHAR ||
                 (expected->base->kind == .TY_NAMED &&
                  expected->base->name != nil &&
                  strcmp(expected->base->name, "wchar_t") == 0))) {
                nc_em_c_str_lit(sb, ex->text, ex->text_len, true)
            } else {
                nc_sb_append(sb, "(nc_wstr){ ")
                nc_em_c_str_lit(sb, ex->text, ex->text_len, true)
                nc_sb_append(sb, ", sizeof(")
                nc_em_c_str_lit(sb, ex->text, ex->text_len, true)
                nc_sb_append(sb, ") / sizeof(wchar_t) - 1 }")
            }
            break
        case .EX_INTERP:
            nc_em_standalone_interp(e, sb, ex)
            break
        case .EX_IDENT:
            if (strcmp(ex->text, "nil") == 0) {
                nc_sb_append(sb, "NULL")
            } else if (strcmp(ex->text, "EmptyError") == 0) {
                nc_sb_append(sb, "&NC_ERR_EmptyError")
            } else if (ex->resolved_fn != nil) {
                nc_sb_append(sb, ex->resolved_fn)
            } else {
                nc_sb_append(sb, ex->text)
            }
            break
        case .EX_ENUM_LIT:
            if (ex->tagged_ctor != nil) {
                nc_sb_printf(sb, "%s()", ex->tagged_ctor)
            } else if (ex->target_type != nil &&
                       ex->target_type->kind == .TY_NAMED) {
                nc_sb_printf(sb, "%s__%s", ex->target_type->name, ex->text)
            } else {
                nc_sb_append(sb, ex->text)
            }
            break
        case .EX_TODO:
            nc_sb_printf(sb, "nc_trap(\"not yet implemented\", \"%s\", %u)",
                         fp, ex->loc.line)
            break
        case .EX_VA_ARG:
            nc_sb_append(sb, "va_arg(")
            nc_em_expr(e, sb, ex->a, nil)
            nc_sb_append(sb, ", ")
            nc_em_type_plain(e, sb, ex->target_type)
            nc_sb_append_c(sb, ')')
            break
        case .EX_EMBED:
            nc_em_embed_data(e, sb, ex)
            break
        case .EX_ALLOC:
            nc_emit_alloc_expr(e, sb, ex)
            break
        case .EX_UNARY:
            nc_sb_append_c(sb, '(')
            nc_sb_append(sb, nc_unary_op_str(ex->op))
            nc_em_expr(e, sb, ex->a, nil)
            nc_sb_append_c(sb, ')')
            break
        case .EX_POSTFIX:
            if (ex->op == .TOK_QUESTION) {
                const char *rt = nc_em_tmp(e, "try")
                StrBuf abuf
                nc_sb_init(&abuf)
                nc_em_expr(e, &abuf, ex->a, nil)
                nc_em_indent(e, &e->pre)
                nc_em_type(e, &e->pre, ex->a->ty, rt)
                nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&abuf))
                nc_sb_free(&abuf)
                nc_em_indent(e, &e->pre)
                nc_sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt)
                e->indent++
                nc_em_defers_into(e, &e->pre, false, nil)
                nc_em_indent(e, &e->pre)
                const char *rn = nc_em_res_name(e, e->cur_fn->ty->base)
                nc_sb_printf(&e->pre, "return (%s){ .err = %s.err };\n", rn, rt)
                e->indent--
                nc_em_indent(e, &e->pre)
                nc_sb_append(&e->pre, "}\n")
                if (ex->a->ty != nil && ex->a->ty->kind == .TY_RESULT &&
                    ex->a->ty->base != nil &&
                    ex->a->ty->base->kind == .TY_VOID) {
                    nc_sb_append(sb, "(void)0")
                } else {
                    nc_sb_printf(sb, "%s.val", rt)
                }
            } else {
                nc_em_expr(e, sb, ex->a, nil)
                const char *ps = (ex->op == .TOK_PLUSPLUS) ? "++" : "--"
                nc_sb_append(sb, ps)
            }
            break
        case .EX_IN_RANGE: {
            const char *iv = nc_em_tmp(e, "in")
            StrBuf abuf
            nc_sb_init(&abuf)
            nc_em_expr(e, &abuf, ex->a, nil)
            nc_em_indent(e, &e->pre)
            nc_em_type(e, &e->pre, ex->a->ty, iv)
            nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&abuf))
            nc_sb_free(&abuf)
            nc_sb_printf(sb, "(%s >= ", iv)
            nc_em_expr(e, sb, ex->b, ex->a->ty)
            const char *cmp = ex->is_inclusive ? "<=" : "<"
            nc_sb_printf(sb, " && %s %s ", iv, cmp)
            nc_em_expr(e, sb, ex->c, ex->a->ty)
            nc_sb_append_c(sb, ')')
            break
        }
        case .EX_BINARY:
            if (ex->is_discard_assign) {
                nc_sb_append(sb, "(void)(")
                nc_em_expr(e, sb, ex->b, nil)
                nc_sb_append_c(sb, ')')
            } else if (ex->is_map_set) {
                const AstType *mt = ex->a->a->ty
                const char *mname = nc_em_map_name(e, mt)
                bool ks = (e->usage->rt_str_own && mt->base->kind == .TY_STR)
                bool vs = (e->usage->rt_str_own && mt->val_ty->kind == .TY_STR)
                bool mk = (ks && nc_em_is_str_rvalue(ex->a->b))
                bool mv = (vs && nc_em_is_str_rvalue(ex->b))
                const char *sfx = (mk || mv) ? "put_mv" : "put"
                nc_sb_printf(sb, "%s_%s(&", mname, sfx)
                nc_em_expr(e, sb, ex->a->a, nil)
                nc_sb_append(sb, ", ")
                if (mk) nc_em_expr(e, sb, ex->a->b, mt->base)
                else nc_em_arg_maybe_slice(e, sb, ex->a->b, mt->base)
                nc_sb_append(sb, ", ")
                if (mv) nc_em_expr(e, sb, ex->b, mt->val_ty)
                else nc_em_arg_maybe_slice(e, sb, ex->b, mt->val_ty)
                if (mk || mv) {
                    const char *b1 = mk ? "true" : "false"
                    const char *b2 = mv ? "true" : "false"
                    nc_sb_printf(sb, ", %s, %s", b1, b2)
                }
                nc_sb_append_c(sb, ')')
            } else if (ex->op == .TOK_QQUESTION) {
                const char *qt = nc_em_tmp(e, "qq")
                StrBuf abuf
                nc_sb_init(&abuf)
                nc_em_expr(e, &abuf, ex->a, nil)
                nc_em_indent(e, &e->pre)
                nc_em_type(e, &e->pre, ex->a->ty, qt)
                nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&abuf))
                nc_sb_free(&abuf)
                nc_sb_printf(sb, "(%s != NULL ? %s : (", qt, qt)
                nc_em_expr(e, sb, ex->b, ex->a->ty)
                nc_sb_append(sb, "))")
            } else if (nc_em_str_binop(e, sb, ex)) {
                /* emitted by emit_string.nc */
            } else if ((ex->op == .TOK_EQEQ || ex->op == .TOK_BANGEQ) &&
                       ex->a->ty != nil && ex->a->ty->kind == .TY_STR) {
                if (ex->op == .TOK_BANGEQ) nc_sb_append_c(sb, '!')
                nc_sb_append(sb, "nc_str_eq(")
                nc_em_expr(e, sb, ex->a, ex->a->ty)
                nc_sb_append(sb, ", ")
                nc_em_expr(e, sb, ex->b, ex->a->ty)
                nc_sb_append_c(sb, ')')
            } else if ((ex->op == .TOK_EQEQ || ex->op == .TOK_BANGEQ) &&
                       ex->a->ty != nil && ex->a->ty->kind == .TY_WSTR) {
                if (ex->op == .TOK_BANGEQ) nc_sb_append_c(sb, '!')
                nc_sb_append(sb, "nc_wstr_eq(")
                nc_em_expr(e, sb, ex->a, ex->a->ty)
                nc_sb_append(sb, ", ")
                nc_em_expr(e, sb, ex->b, ex->a->ty)
                nc_sb_append_c(sb, ')')
            } else if (nc_em_wrap_sat_binop(e, sb, ex)) {
                /* emitted by emit_rt.nc */
            } else {
                nc_sb_append_c(sb, '(')
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_printf(sb, " %s ", nc_bin_op_str(ex->op))
                nc_em_expr(e, sb, ex->b, ex->a->ty)
                nc_sb_append_c(sb, ')')
            }
            break
        case .EX_TERNARY:
            nc_sb_append_c(sb, '(')
            nc_em_expr(e, sb, ex->a, nil)
            nc_sb_append(sb, " ? ")
            nc_em_expr(e, sb, ex->b, expected)
            nc_sb_append(sb, " : ")
            nc_em_expr(e, sb, ex->c, expected)
            nc_sb_append_c(sb, ')')
            break
        case .EX_CAST:
            nc_sb_append_c(sb, '(')
            nc_em_type_plain(e, sb, ex->target_type)
            nc_sb_append(sb, ")(")
            nc_em_expr(e, sb, ex->a, nil)
            nc_sb_append_c(sb, ')')
            break
        case .EX_BITCAST: {
            const char *bs = nc_em_tmp(e, "bs")
            const char *bt = nc_em_tmp(e, "bc")
            StrBuf abuf
            nc_sb_init(&abuf)
            nc_em_expr(e, &abuf, ex->a, nil)
            nc_em_indent(e, &e->pre)
            nc_em_type(e, &e->pre, ex->a->ty, bs)
            nc_sb_printf(&e->pre, " = %s;\n", nc_sb_cstr(&abuf))
            nc_sb_free(&abuf)
            nc_em_indent(e, &e->pre)
            nc_em_type(e, &e->pre, ex->target_type, bt)
            nc_sb_append(&e->pre, ";\n")
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "memcpy(&%s, &%s, sizeof(%s));\n", bt, bs, bt)
            nc_sb_append(sb, bt)
            break
        }
        case .EX_SIZEOF_TYPE:
            nc_sb_append(sb, "sizeof(")
            nc_em_type_plain(e, sb, ex->target_type)
            nc_sb_append_c(sb, ')')
            break
        case .EX_SIZEOF_EXPR:
            nc_sb_append(sb, "sizeof(")
            nc_em_expr(e, sb, ex->a, nil)
            nc_sb_append_c(sb, ')')
            break
        case .EX_ALIGNOF_TYPE:
            nc_sb_append(sb, "_Alignof(")
            nc_em_type_plain(e, sb, ex->target_type)
            nc_sb_append_c(sb, ')')
            break
        case .EX_MEMBER:
            if (nc_em_str_member(e, sb, ex)) break
            if (ex->is_static_ref) {
                if (ex->resolved_fn != nil) {
                    nc_sb_printf(sb, "&%s", ex->resolved_fn)
                } else {
                    Symbol *ts = nc_s_lookup_type(e->sema, ex->a->text)
                    if (ts != nil && ts->kind == .SYM_ERROR) {
                        nc_sb_printf(sb, "&NC_ERR_%s_%s", ex->a->text, ex->text)
                    } else {
                        nc_sb_printf(sb, "%s__%s", ex->a->text, ex->text)
                    }
                }
            } else if (ex->a != nil && ex->a->kind == .EX_IDENT &&
                       strcmp(ex->a->text, "self") == 0 &&
                       e->cur_fn != nil && e->cur_fn->owner_type != nil &&
                       e->cur_fn->owner_ty == nil) {
                nc_sb_printf(sb, "self->%s", ex->text)
            } else if (ex->a != nil && ex->a->ty != nil &&
                       ex->a->ty->kind == .TY_ARRAY &&
                       strcmp(ex->text, "len") == 0) {
                nc_sb_append(sb, "(sizeof(")
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_append(sb, ") / sizeof((")
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_append(sb, ")[0]))")
            } else if (ex->a != nil && ex->a->ty != nil &&
                       ex->a->ty->kind == .TY_ARRAY &&
                       strcmp(ex->text, "ptr") == 0) {
                nc_em_expr(e, sb, ex->a, nil)
            } else {
                nc_em_expr(e, sb, ex->a, nil)
                const char *sep = ex->is_arrow ? "->" : "."
                nc_sb_append(sb, sep)
                nc_sb_append(sb, ex->text)
            }
            break
        case .EX_CALL:
            if (ex->resolved_fn != nil) {
                nc_sb_append(sb, ex->resolved_fn)
                nc_sb_append_c(sb, '(')
                for (usize i = 0; i < ex->arg_count; ++i) {
                    if (i > 0) nc_sb_append(sb, ", ")
                    AstType *ep = nil
                    if (ex->resolved_decl != nil &&
                        i < ex->resolved_decl->param_count) {
                        ep = ex->resolved_decl->params[i].ty
                    }
                    nc_em_arg_maybe_slice(e, sb, ex->args[i], ep)
                }
                nc_sb_append_c(sb, ')')
            } else {
                nc_em_call_expr(e, sb, ex)
            }
            break
        case .EX_NAMEOF: {
            const char *nm = ""
            if (ex->a != nil && ex->a->text != nil) nm = ex->a->text
            usize nlen = strlen(nm)
            if (expected != nil &&
                (expected->kind == .TY_PTR || expected->kind == .TY_ARRAY) &&
                expected->base != nil && expected->base->kind == .TY_CHAR) {
                nc_em_c_str_lit(sb, nm, nlen, false)
            } else {
                nc_sb_append(sb, "(nc_str){ (const uint8_t *)")
                nc_em_c_str_lit(sb, nm, nlen, false)
                nc_sb_printf(sb, ", %zu, 0 }", nlen)
            }
            break
        }
        case .EX_TYPEINFO: {
            const char *pn = nc_s_pretty_type_name(e->sema, ex->target_type)
            nc_sb_printf(sb, "(nc_type_info){ { (const uint8_t *)\"%s\", ", pn)
            nc_sb_printf(sb, "%zu, 0 }, sizeof(", strlen(pn))
            nc_em_type_plain(e, sb, ex->target_type)
            nc_sb_append(sb, "), _Alignof(")
            nc_em_type_plain(e, sb, ex->target_type)
            nc_sb_printf(sb, "), %d }", nc_s_typeinfo_kind(ex->target_type))
            break
        }
        case .EX_COMPTIME_SWITCH:
            nc_em_expr(e, sb, ex->a, expected)
            break
        case .EX_INDEX:
            if (ex->a->ty != nil && ex->a->ty->kind == .TY_MAP) {
                const char *mname = nc_em_map_name(e, ex->a->ty)
                nc_sb_printf(sb, "%s_at(&", mname)
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_append(sb, ", ")
                nc_em_arg_maybe_slice(e, sb, ex->b, ex->a->ty->base)
                nc_sb_printf(sb, ", \"%s\", %u)", fp, ex->loc.line)
            } else if (ex->a->ty != nil && ex->a->ty->kind == .TY_STR) {
                nc_em_str_index(e, sb, ex)
            } else if (ex->a->ty != nil && (ex->a->ty->kind == .TY_SLICE ||
                       ex->a->ty->kind == .TY_WSTR)) {
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_append(sb, ".ptr[nc_bounds_check(")
                nc_em_expr(e, sb, ex->b, nil)
                nc_sb_append(sb, ", ")
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_printf(sb, ".len, \"%s\", %u)]", fp, ex->loc.line)
            } else {
                nc_em_expr(e, sb, ex->a, nil)
                nc_sb_append_c(sb, '[')
                nc_em_expr(e, sb, ex->b, nil)
                nc_sb_append_c(sb, ']')
            }
            break
        case .EX_SLICE:
            nc_em_slice_expr(e, sb, ex, expected)
            break
        case .EX_MAP_LIT:
            nc_em_map_lit(e, sb, ex)
            break
        case .EX_COMPOUND: {
            if (ex->ty != nil && ex->ty->kind == .TY_MAP &&
                ex->init_count == 0) {
                nc_sb_append(sb, "{0}")
                break
            }
            const AstType *res_ty = (ex->ty != nil) ? ex->ty : expected
            AstDecl *sd = nil
            if (res_ty != nil && res_ty->kind == .TY_NAMED) {
                sd = nc_s_resolve_type_decl(e->sema, res_ty)
            }
            bool is_arr = (res_ty != nil && res_ty->kind == .TY_ARRAY &&
                           res_ty->base != nil)
            if (ex->target_type != nil) {
                nc_sb_append_c(sb, '(')
                nc_em_type_plain(e, sb, ex->target_type)
                nc_sb_append_c(sb, ')')
            }
            nc_sb_append(sb, "{ ")
            for (usize i = 0; i < ex->init_count; ++i) {
                if (i > 0) nc_sb_append(sb, ", ")
                const InitItem *it = &ex->inits[i]
                const AstType *fexp = nil
                if (is_arr) {
                    fexp = res_ty->base
                } else if (sd != nil && sd->kind == .DK_STRUCT) {
                    if (it->is_designator_field) {
                        for (usize fi = 0; fi < sd->field_count; ++fi) {
                            if (strcmp(sd->fields[fi].name,
                                       it->field_name) == 0) {
                                fexp = sd->fields[fi].ty
                                break
                            }
                        }
                    } else if (i < sd->field_count) {
                        fexp = sd->fields[i].ty
                    }
                }
                if (it->is_designator_field) {
                    nc_sb_printf(sb, ".%s = ", it->field_name)
                } else if (it->is_designator_index) {
                    nc_sb_append_c(sb, '[')
                    nc_em_expr(e, sb, it->index_expr, nil)
                    nc_sb_append(sb, "] = ")
                }
                nc_em_expr(e, sb, it->value, fexp)
            }
            if (ex->init_count == 0) nc_sb_append_c(sb, '0')
            nc_sb_append(sb, " }")
            break
        }
        case .EX_CATCH:
            nc_em_catch_expr(e, sb, ex)
            break
        case .EX_SWITCH:
            nc_em_switch_expr(e, sb, ex, expected)
            break
    }
}
