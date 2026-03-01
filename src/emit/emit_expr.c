#include "emit/emit.h"

#include <string.h>

static const char *unary_op_str(TokenKind op)
{
    switch (op) {
        case TOK_PLUS:       return "+";
        case TOK_MINUS:      return "-";
        case TOK_BANG:       return "!";
        case TOK_TILDE:      return "~";
        case TOK_STAR:       return "*";
        case TOK_AMP:        return "&";
        case TOK_PLUSPLUS:   return "++";
        case TOK_MINUSMINUS: return "--";
        default:             return "";
    }
}

static const char *bin_op_str(TokenKind op)
{
    switch (op) {
        case TOK_PLUS: return "+"; case TOK_MINUS: return "-";
        case TOK_STAR: return "*"; case TOK_SLASH: return "/";
        case TOK_PERCENT: return "%"; case TOK_AMP: return "&";
        case TOK_PIPE: return "|"; case TOK_CARET: return "^";
        case TOK_LSHIFT: return "<<"; case TOK_RSHIFT: return ">>";
        case TOK_EQ: return "="; case TOK_PLUSEQ: return "+=";
        case TOK_MINUSEQ: return "-="; case TOK_STAREQ: return "*=";
        case TOK_SLASHEQ: return "/="; case TOK_PERCENTEQ: return "%=";
        case TOK_AMPEQ: return "&="; case TOK_PIPEEQ: return "|=";
        case TOK_CARETEQ: return "^="; case TOK_LSHIFTEQ: return "<<=";
        case TOK_RSHIFTEQ: return ">>="; case TOK_EQEQ: return "==";
        case TOK_BANGEQ: return "!="; case TOK_LT: return "<";
        case TOK_LTEQ: return "<="; case TOK_GT: return ">";
        case TOK_GTEQ: return ">="; case TOK_AMPAMP: return "&&";
        case TOK_PIPEPIPE: return "||";
        default: return "+";
    }
}

static void emit_alloc_expr(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    const char *res_t = em_tmp(e, "al");
    const char *ptr_t = em_res_name(e, ex->ty ? ex->ty->base : NULL);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "%s %s;\n", ptr_t, res_t);
    if (ex->arg_count >= 1u) {
        StrBuf nbuf;
        sb_init(&nbuf);
        em_expr(e, &nbuf, ex->args[0], NULL);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s_n = %s;\n", res_t, sb_cstr(&nbuf));
        sb_free(&nbuf);
    } else {
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "size_t %s_n = 1;\n", res_t);
    }
    em_indent(e, &e->pre);
    em_type_plain(e, &e->pre, ex->target_type);
    sb_printf(&e->pre, " *%s_p = ", res_t);
    if (ex->is_calloc && ex->arg_count < 2u) {
        sb_printf(&e->pre, "calloc(%s_n, sizeof(", res_t);
        em_type_plain(e, &e->pre, ex->target_type);
        sb_append(&e->pre, "));\n");
    } else {
        sb_printf(&e->pre, "malloc(%s_n * sizeof(", res_t);
        em_type_plain(e, &e->pre, ex->target_type);
        sb_append(&e->pre, "));\n");
    }
    if (ex->is_calloc && ex->arg_count >= 2u) {
        em_indent(e, &e->pre);
        sb_printf(&e->pre,
                  "if (%s_p) for (size_t __i = 0; __i < %s_n; ++__i) "
                  "%s_p[__i] = ", res_t, res_t, res_t);
        em_expr(e, &e->pre, ex->args[1], ex->target_type);
        sb_append(&e->pre, ";\n");
    }
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "%s.err = %s_p ? NULL : &NC_ERR_OutOfMemory;\n",
              res_t, res_t);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "%s.val = %s_p;\n", res_t, res_t);
    sb_append(sb, res_t);
}

static void emit_call_expr(Emitter *e, StrBuf *sb, const AstExpr *ex)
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
    if (em_sort_call(e, sb, ex)) {
        return;
    }
    if (ex->a && ex->a->kind == EX_MEMBER && !ex->a->is_static_ref) {
        const char *mn = ex->a->text;
        const AstExpr *recv = ex->a->a;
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
        if (ex->a->is_method_call && ex->a->resolved_fn) {
            sb_printf(sb, "%s(%s", ex->a->resolved_fn,
                      ex->a->is_arrow ? "" : "&");
            em_expr(e, sb, recv, NULL);
            for (size_t i = 0; i < ex->arg_count; ++i) {
                sb_append(sb, ", ");
                em_expr(e, sb, ex->args[i], NULL);
            }
            sb_append_c(sb, ')');
            return;
        }
    }
    em_expr(e, sb, ex->a, NULL);
    sb_append_c(sb, '(');
    AstDecl *fdecl = NULL;
    if (ex->a && ex->a->kind == EX_IDENT) {
        Symbol *fs = s_lookup(e->sema, ex->a->text);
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
    for (size_t i = 0; i < ex->arg_count; ++i) {
        if (i > 0u) sb_append(sb, ", ");
        AstType *ep = (fdecl && i < fdecl->param_count)
                          ? fdecl->params[i].ty
                          : NULL;
        em_arg_maybe_slice(e, sb, ex->args[i], ep);
    }
    sb_append_c(sb, ')');
}

void em_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
             const AstType *expected)
{
    if (!ex) return;

    switch (ex->kind) {
        case EX_INT:
            em_int_lit(sb, ex->text, ex->text_len);
            break;
        case EX_FLOAT:
        case EX_BOOL:
            sb_append_n(sb, ex->text, ex->text_len);
            break;
        case EX_CHAR:
            sb_printf(sb, "'%.*s'", (int)ex->text_len, ex->text);
            break;
        case EX_WCHAR:
            sb_printf(sb, "L'%.*s'", (int)ex->text_len, ex->text);
            break;
        case EX_STRING:
            if (expected && expected->kind == TY_PTR && expected->base &&
                expected->base->kind == TY_CHAR) {
                em_c_str_lit(sb, ex->text, ex->text_len, false);
            } else {
                sb_append(sb, "(nc_str){ (const uint8_t *)");
                em_c_str_lit(sb, ex->text, ex->text_len, false);
                sb_printf(sb, ", %zu }", ex->text_len);
            }
            break;
        case EX_RAW_STRING:
            if (expected && expected->kind == TY_PTR && expected->base &&
                expected->base->kind == TY_CHAR) {
                em_raw_str_lit(sb, ex->text, ex->text_len);
            } else {
                sb_append(sb, "(nc_str){ (const uint8_t *)");
                em_raw_str_lit(sb, ex->text, ex->text_len);
                sb_printf(sb, ", %zu }", ex->text_len);
            }
            break;
        case EX_WSTRING:
            if (expected && expected->kind == TY_PTR && expected->base &&
                expected->base->kind == TY_WCHAR) {
                em_c_str_lit(sb, ex->text, ex->text_len, true);
            } else {
                sb_append(sb, "(nc_wstr){ ");
                em_c_str_lit(sb, ex->text, ex->text_len, true);
                sb_printf(sb, ", %zu }", ex->text_len);
            }
            break;
        case EX_INTERP:
            sb_append(sb, "\"\"");
            break;
        case EX_IDENT:
            if (strcmp(ex->text, "nil") == 0) {
                sb_append(sb, "NULL");
            } else if (strcmp(ex->text, "EmptyError") == 0) {
                sb_append(sb, "&NC_ERR_EmptyError");
            } else if (ex->resolved_fn) {
                sb_append(sb, ex->resolved_fn);
            } else {
                sb_append(sb, ex->text);
            }
            break;
        case EX_ENUM_LIT:
            if (ex->tagged_ctor) {
                sb_printf(sb, "%s()", ex->tagged_ctor);
            } else if (ex->target_type && ex->target_type->kind == TY_NAMED) {
                sb_printf(sb, "%s__%s", ex->target_type->name, ex->text);
            } else {
                sb_append(sb, ex->text);
            }
            break;
        case EX_TODO:
            sb_printf(sb, "nc_trap(\"not yet implemented\", \"%s\", %u)",
                      e->cur_file_path ? e->cur_file_path : "", ex->loc.line);
            break;
        case EX_EMBED:
            em_embed_data(e, sb, ex);
            break;
        case EX_ALLOC:
            emit_alloc_expr(e, sb, ex);
            break;
        case EX_UNARY:
            sb_append_c(sb, '(');
            sb_append(sb, unary_op_str(ex->op));
            em_expr(e, sb, ex->a, NULL);
            sb_append_c(sb, ')');
            break;
        case EX_POSTFIX:
            if (ex->op == TOK_QUESTION) {
                const char *rt = em_tmp(e, "try");
                StrBuf abuf;
                sb_init(&abuf);
                em_expr(e, &abuf, ex->a, NULL);
                em_indent(e, &e->pre);
                em_type(e, &e->pre, ex->a->ty, rt);
                sb_printf(&e->pre, " = %s;\n", sb_cstr(&abuf));
                sb_free(&abuf);
                em_indent(e, &e->pre);
                sb_printf(&e->pre, "if (%s.err != NULL) {\n", rt);
                e->indent++;
                em_defers_into(e, &e->pre, false, NULL);
                em_indent(e, &e->pre);
                sb_printf(&e->pre, "return (%s){ .err = %s.err };\n",
                          em_res_name(e, e->cur_fn->ty->base), rt);
                e->indent--;
                em_indent(e, &e->pre);
                sb_append(&e->pre, "}\n");
                sb_printf(sb, "%s.val", rt);
            } else {
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ex->op == TOK_PLUSPLUS ? "++" : "--");
            }
            break;
        case EX_BINARY:
            if (ex->is_map_set) {
                const AstType *mt = ex->a->a->ty;
                const char *mname = em_map_name(e, mt);
                sb_printf(sb, "%s_put(&", mname);
                em_expr(e, sb, ex->a->a, NULL);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->a->b, mt->base);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->b, mt->val_ty);
                sb_append_c(sb, ')');
            } else if (ex->op == TOK_QQUESTION) {
                const char *qt = em_tmp(e, "qq");
                StrBuf abuf;
                sb_init(&abuf);
                em_expr(e, &abuf, ex->a, NULL);
                em_indent(e, &e->pre);
                em_type(e, &e->pre, ex->a->ty, qt);
                sb_printf(&e->pre, " = %s;\n", sb_cstr(&abuf));
                sb_free(&abuf);
                sb_printf(sb, "(%s != NULL ? %s : (", qt, qt);
                em_expr(e, sb, ex->b, ex->a->ty);
                sb_append(sb, "))");
            } else if ((ex->op == TOK_EQEQ || ex->op == TOK_BANGEQ) &&
                       ex->a->ty && ex->a->ty->kind == TY_STR) {
                if (ex->op == TOK_BANGEQ) sb_append_c(sb, '!');
                sb_append(sb, "nc_str_eq(");
                em_expr(e, sb, ex->a, ex->a->ty);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->b, ex->a->ty);
                sb_append_c(sb, ')');
            } else if ((ex->op == TOK_EQEQ || ex->op == TOK_BANGEQ) &&
                       ex->a->ty && ex->a->ty->kind == TY_WSTR) {
                if (ex->op == TOK_BANGEQ) sb_append_c(sb, '!');
                sb_append(sb, "nc_wstr_eq(");
                em_expr(e, sb, ex->a, ex->a->ty);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->b, ex->a->ty);
                sb_append_c(sb, ')');
            } else if (ex->op == TOK_PLUS_PCT || ex->op == TOK_MINUS_PCT ||
                       ex->op == TOK_STAR_PCT) {
                const char *op = (ex->op == TOK_PLUS_PCT) ? "+" :
                                 (ex->op == TOK_MINUS_PCT ? "-" : "*");
                sb_append(sb, "(int32_t)((uint32_t)(");
                em_expr(e, sb, ex->a, NULL);
                sb_printf(sb, ") %s (uint32_t)(", op);
                em_expr(e, sb, ex->b, NULL);
                sb_append(sb, "))");
            } else if (ex->op == TOK_PLUS_PIPE || ex->op == TOK_MINUS_PIPE ||
                       ex->op == TOK_STAR_PIPE) {
                const char *fn = (ex->op == TOK_PLUS_PIPE)
                                     ? "nc_sat_add_i32"
                                     : (ex->op == TOK_MINUS_PIPE
                                            ? "nc_sat_sub_i32"
                                            : "nc_sat_mul_i32");
                sb_printf(sb, "%s(", fn);
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->b, NULL);
                sb_append_c(sb, ')');
            } else {
                sb_append_c(sb, '(');
                em_expr(e, sb, ex->a, NULL);
                sb_printf(sb, " %s ", bin_op_str(ex->op));
                em_expr(e, sb, ex->b, ex->a->ty);
                sb_append_c(sb, ')');
            }
            break;
        case EX_TERNARY:
            sb_append_c(sb, '(');
            em_expr(e, sb, ex->a, NULL);
            sb_append(sb, " ? ");
            em_expr(e, sb, ex->b, expected);
            sb_append(sb, " : ");
            em_expr(e, sb, ex->c, expected);
            sb_append_c(sb, ')');
            break;
        case EX_CAST:
            sb_append_c(sb, '(');
            em_type_plain(e, sb, ex->target_type);
            sb_append(sb, ")(");
            em_expr(e, sb, ex->a, NULL);
            sb_append_c(sb, ')');
            break;
        case EX_BITCAST: {
            const char *bt = em_tmp(e, "bc");
            em_indent(e, &e->pre);
            em_type(e, &e->pre, ex->target_type, bt);
            sb_append(&e->pre, ";\n");
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "memcpy(&%s, &(", bt);
            em_expr(e, &e->pre, ex->a, NULL);
            sb_printf(&e->pre, "), sizeof(%s));\n", bt);
            sb_append(sb, bt);
            break;
        }
        case EX_SIZEOF_TYPE:
            sb_append(sb, "sizeof(");
            em_type_plain(e, sb, ex->target_type);
            sb_append_c(sb, ')');
            break;
        case EX_SIZEOF_EXPR:
            sb_append(sb, "sizeof(");
            em_expr(e, sb, ex->a, NULL);
            sb_append_c(sb, ')');
            break;
        case EX_ALIGNOF_TYPE:
            sb_append(sb, "_Alignof(");
            em_type_plain(e, sb, ex->target_type);
            sb_append_c(sb, ')');
            break;
        case EX_MEMBER:
            if (ex->is_static_ref) {
                if (ex->resolved_fn) {
                    sb_printf(sb, "&%s", ex->resolved_fn);
                } else {
                    Symbol *ts = s_lookup_type(e->sema, ex->a->text);
                    if (ts && ts->kind == SYM_ERROR) {
                        sb_printf(sb, "&NC_ERR_%s_%s", ex->a->text, ex->text);
                    } else {
                        sb_printf(sb, "%s__%s", ex->a->text, ex->text);
                    }
                }
            } else if (ex->a && ex->a->kind == EX_IDENT &&
                       strcmp(ex->a->text, "self") == 0 &&
                       e->cur_fn && e->cur_fn->owner_type) {
                sb_printf(sb, "self->%s", ex->text);
            } else if (ex->a && ex->a->ty && ex->a->ty->kind == TY_ARRAY &&
                       strcmp(ex->text, "len") == 0) {
                sb_append(sb, "(sizeof(");
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ") / sizeof((");
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ")[0]))");
            } else if (ex->a && ex->a->ty && ex->a->ty->kind == TY_ARRAY &&
                       strcmp(ex->text, "ptr") == 0) {
                em_expr(e, sb, ex->a, NULL);
            } else {
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ex->is_arrow ? "->" : ".");
                sb_append(sb, ex->text);
            }
            break;
        case EX_CALL:
            if (ex->resolved_fn) {
                sb_append(sb, ex->resolved_fn);
                sb_append_c(sb, '(');
                for (size_t i = 0; i < ex->arg_count; ++i) {
                    if (i > 0u) sb_append(sb, ", ");
                    em_expr(e, sb, ex->args[i], NULL);
                }
                sb_append_c(sb, ')');
            } else {
                emit_call_expr(e, sb, ex);
            }
            break;
        case EX_NAMEOF: {
            const char *nm = (ex->a && ex->a->text) ? ex->a->text : "";
            size_t nlen = strlen(nm);
            if (expected && expected->kind == TY_PTR && expected->base &&
                expected->base->kind == TY_CHAR) {
                em_c_str_lit(sb, nm, nlen, false);
            } else {
                sb_append(sb, "(nc_str){ (const uint8_t *)");
                em_c_str_lit(sb, nm, nlen, false);
                sb_printf(sb, ", %zu }", nlen);
            }
            break;
        }
        case EX_TYPEINFO: {
            const char *pn = s_pretty_type_name(e->sema, ex->target_type);
            sb_printf(sb,
                      "(nc_type_info){ { (const uint8_t *)\"%s\", %zu }, "
                      "sizeof(", pn, strlen(pn));
            em_type_plain(e, sb, ex->target_type);
            sb_append(sb, "), _Alignof(");
            em_type_plain(e, sb, ex->target_type);
            sb_printf(sb, "), %d }", s_typeinfo_kind(ex->target_type));
            break;
        }
        case EX_COMPTIME_SWITCH:
            em_expr(e, sb, ex->a, expected);
            break;
        case EX_INDEX:
            if (ex->a->ty && ex->a->ty->kind == TY_MAP) {
                const char *mname = em_map_name(e, ex->a->ty);
                sb_printf(sb, "%s_at(&", mname);
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->b, ex->a->ty->base);
                sb_printf(sb, ", \"%s\", %u)",
                          e->cur_file_path ? e->cur_file_path : "",
                          ex->loc.line);
            } else if (ex->a->ty && (ex->a->ty->kind == TY_SLICE ||
                              ex->a->ty->kind == TY_STR ||
                              ex->a->ty->kind == TY_WSTR)) {
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ".ptr[nc_bounds_check(");
                em_expr(e, sb, ex->b, NULL);
                sb_append(sb, ", ");
                em_expr(e, sb, ex->a, NULL);
                sb_printf(sb, ".len, \"%s\", %u)]",
                          e->cur_file_path ? e->cur_file_path : "",
                          ex->loc.line);
            } else {
                em_expr(e, sb, ex->a, NULL);
                sb_append_c(sb, '[');
                em_expr(e, sb, ex->b, NULL);
                sb_append_c(sb, ']');
            }
            break;
        case EX_SLICE: {
            const char *sl_n = em_slice_name(e, ex->a->ty->base);
            sb_printf(sb, "(%s){ ", sl_n);
            if (ex->a->ty->kind == TY_SLICE) {
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, ".ptr + (");
            } else {
                em_expr(e, sb, ex->a, NULL);
                sb_append(sb, " + (");
            }
            em_expr(e, sb, ex->b, NULL);
            sb_append(sb, "), (");
            em_expr(e, sb, ex->c, NULL);
            sb_append(sb, " - ");
            em_expr(e, sb, ex->b, NULL);
            sb_append(sb, ex->is_inclusive ? " + 1) }" : ") }");
            break;
        }
        case EX_MAP_LIT:
            em_map_lit(e, sb, ex);
            break;
        case EX_COMPOUND:
            if (ex->ty && ex->ty->kind == TY_MAP && ex->init_count == 0u) {
                sb_append(sb, "{0}");
                break;
            }
            if (ex->target_type) {
                sb_append_c(sb, '(');
                em_type_plain(e, sb, ex->target_type);
                sb_append_c(sb, ')');
            }
            sb_append(sb, "{ ");
            for (size_t i = 0; i < ex->init_count; ++i) {
                if (i > 0u) sb_append(sb, ", ");
                const InitItem *it = &ex->inits[i];
                if (it->is_designator_field) {
                    sb_printf(sb, ".%s = ", it->field_name);
                } else if (it->is_designator_index) {
                    sb_append_c(sb, '[');
                    em_expr(e, sb, it->index_expr, NULL);
                    sb_append(sb, "] = ");
                }
                em_expr(e, sb, it->value, NULL);
            }
            if (ex->init_count == 0u) sb_append_c(sb, '0');
            sb_append(sb, " }");
            break;
        case EX_CATCH:
            em_catch_expr(e, sb, ex);
            break;
        case EX_SWITCH:
            em_switch_expr(e, sb, ex, expected);
            break;
    }
}
