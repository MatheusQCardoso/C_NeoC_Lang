/* NeoC self-hosted expression parser */

include "parser"

AstExpr *nc_p_alloc_expr(Parser *p, ExprKind kind, SourceLoc loc) {
    AstExpr *e = (AstExpr *)nc_arena_alloc_zero(p->arena, sizeof(AstExpr))
    e->kind = kind
    e->loc = loc
    return e
}

static void nc_push_expr(Parser *p, AstExpr ***arr, usize *cnt,
                         usize *cap, AstExpr *val) {
    if (*cnt == *cap) {
        usize nc = *cap ? *cap * 2 : 4
        AstExpr **na = (AstExpr **)nc_arena_alloc(
            p->arena, nc * sizeof(AstExpr *))
        if (*cnt > 0) {
            memcpy(na, *arr, *cnt * sizeof(AstExpr *))
        }
        *arr = na
        *cap = nc
    }
    (*arr)[*cnt] = val
    *cnt += 1
}

static AstExpr *nc_parse_primary(Parser *p) {
    const Token *t = nc_p_cur(p)
    SourceLoc loc = t->loc

    switch (t->kind) {
        case .TOK_INT: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_INT, loc)
            e->text = t->text; e->text_len = t->len; return e
        }
        case .TOK_FLOAT: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_FLOAT, loc)
            e->text = t->text; e->text_len = t->len; return e
        }
        case .TOK_STRING: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_STRING, loc)
            nc_p_concat_str_lits(p, t->kind, t, &e->text, &e->text_len)
            return e
        }
        case .TOK_RAW_STRING: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_RAW_STRING, loc)
            nc_p_concat_str_lits(p, t->kind, t, &e->text, &e->text_len)
            return e
        }
        case .TOK_WSTRING: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_WSTRING, loc)
            nc_p_concat_str_lits(p, t->kind, t, &e->text, &e->text_len)
            return e
        }
        case .TOK_CHAR: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_CHAR, loc)
            e->text = t->text; e->text_len = t->len; return e
        }
        case .TOK_WCHAR: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_WCHAR, loc)
            e->text = t->text; e->text_len = t->len; return e
        }
        case .TOK_KW_TRUE:
        case .TOK_KW_FALSE: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_BOOL, loc)
            if (t->kind == .TOK_KW_TRUE) {
                e->text = "true"; e->text_len = 4
            } else {
                e->text = "false"; e->text_len = 5
            }
            return e
        }
        case .TOK_INTERP_START:
            return nc_p_parse_interp(p, false)
        case .TOK_WINTERP_START:
            return nc_p_parse_interp(p, true)
        case .TOK_DOT: {
            nc_p_advance(p)
            const Token *v = nc_p_expect(p, .TOK_IDENT, "enum variant name")
            AstExpr *e = nc_p_alloc_expr(p, .EX_ENUM_LIT, loc)
            e->text = v->text; e->text_len = v->len; return e
        }
        case .TOK_LBRACE:
            return nc_p_parse_compound_lit(p, nil, loc)
        case .TOK_KW_SWITCH:
            nc_p_advance(p)
            return nc_p_parse_switch_expr(p, loc)
        case .TOK_KW_TODO: {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LPAREN, "'(' after todo")
            nc_p_expect(p, .TOK_RPAREN, "')'")
            return nc_p_alloc_expr(p, .EX_TODO, loc)
        }
        case .TOK_KW_NAMEOF: {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LPAREN, "'(' after nameof")
            AstExpr *e = nc_p_alloc_expr(p, .EX_NAMEOF, loc)
            e->a = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            return e
        }
        case .TOK_KW_TYPEINFO: {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LPAREN, "'(' after typeinfo")
            AstExpr *e = nc_p_alloc_expr(p, .EX_TYPEINFO, loc)
            e->target_type = nc_p_parse_type(p)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            return e
        }
        case .TOK_KW_COMPTIME:
            nc_p_advance(p)
            return nc_p_parse_comptime_switch(p, loc)
        case .TOK_KW_EMBED: {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LPAREN, "'(' after embed")
            const Token *sp = nc_p_expect(p, .TOK_STRING, "file path string")
            nc_p_expect(p, .TOK_RPAREN, "')'")
            AstExpr *e = nc_p_alloc_expr(p, .EX_EMBED, loc)
            e->text = sp->text; e->text_len = sp->len
            return e
        }
        case .TOK_KW_BITCAST: {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LT, "'<'")
            AstType *ty = nc_p_parse_type(p)
            nc_p_expect(p, .TOK_GT, "'>'")
            nc_p_expect(p, .TOK_LPAREN, "'('")
            AstExpr *op = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            AstExpr *e = nc_p_alloc_expr(p, .EX_BITCAST, loc)
            e->target_type = ty; e->a = op
            return e
        }
        case .TOK_KW_SIZEOF: {
            nc_p_advance(p)
            if (nc_p_check(p, .TOK_LPAREN) && nc_p_is_type_start(p, 1)) {
                nc_p_advance(p)
                AstType *ty = nc_p_parse_type(p)
                nc_p_expect(p, .TOK_RPAREN, "')'")
                AstExpr *e = nc_p_alloc_expr(p, .EX_SIZEOF_TYPE, loc)
                e->target_type = ty
                return e
            }
            AstExpr *e = nc_p_alloc_expr(p, .EX_SIZEOF_EXPR, loc)
            e->a = nc_p_parse_expr(p, 17)
            return e
        }
        case .TOK_KW_ALIGNOF:
        case .TOK_KW_ALIGNOF_C: {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LPAREN, "'('")
            AstType *ty = nc_p_parse_type(p)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            AstExpr *e = nc_p_alloc_expr(p, .EX_ALIGNOF_TYPE, loc)
            e->target_type = ty
            return e
        }
        case .TOK_KW_GUARD: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_IDENT, loc)
            e->text = t->text; e->text_len = t->len
            return e
        }
        case .TOK_IDENT: {
            if (strcmp(t->text, "va_arg") == 0 &&
                nc_p_peek(p, 1)->kind == .TOK_LPAREN) {
                nc_p_advance(p)
                nc_p_advance(p)
                AstExpr *e = nc_p_alloc_expr(p, .EX_VA_ARG, loc)
                e->a = nc_p_parse_assign_expr(p)
                nc_p_expect(p, .TOK_COMMA, "',' in va_arg")
                e->target_type = nc_p_parse_type(p)
                nc_p_expect(p, .TOK_RPAREN, "')'")
                return e
            }
            if ((strcmp(t->text, "malloc") == 0 ||
                 strcmp(t->text, "calloc") == 0) &&
                nc_p_peek(p, 1)->kind == .TOK_LT &&
                nc_p_is_type_start(p, 2)) {
                bool is_c = (strcmp(t->text, "calloc") == 0)
                nc_p_advance(p)
                nc_p_advance(p)
                AstType *ty = nc_p_parse_type(p)
                nc_p_expect(p, .TOK_GT, "'>'")
                nc_p_expect(p, .TOK_LPAREN, "'('")
                AstExpr *e = nc_p_alloc_expr(p, .EX_ALLOC, loc)
                e->is_calloc = is_c
                e->target_type = ty
                usize acap = 0
                if (!nc_p_check(p, .TOK_RPAREN)) {
                    for (;;) {
                        AstExpr *arg = nc_p_parse_assign_expr(p)
                        nc_push_expr(p, &e->args, &e->arg_count, &acap, arg)
                        if (!nc_p_match(p, .TOK_COMMA)) break
                    }
                }
                nc_p_expect(p, .TOK_RPAREN, "')'")
                return e
            }
            if (nc_p_is_type_name(p, t->text) && p->allow_brace_init) {
                if (nc_p_peek(p, 1)->kind == .TOK_LBRACE) {
                    AstType *ty = nc_p_alloc_type(p, .TY_NAMED, loc)
                    ty->name = nc_p_advance(p)->text
                    return nc_p_parse_compound_lit(p, ty, loc)
                }
                if (nc_p_peek(p, 1)->kind == .TOK_LT) {
                    usize save_pos = p->pos
                    const char *tname = nc_p_advance(p)->text
                    AstType **targs = nil
                    usize tcount = 0
                    if (nc_p_try_parse_type_args(p, &targs, &tcount, false) &&
                        nc_p_check(p, .TOK_LBRACE)) {
                        AstType *ty = nc_p_alloc_type(p, .TY_NAMED, loc)
                        ty->name = tname
                        ty->type_args = targs
                        ty->type_arg_count = tcount
                        return nc_p_parse_compound_lit(p, ty, loc)
                    }
                    p->pos = save_pos
                }
            }
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_IDENT, loc)
            e->text = t->text; e->text_len = t->len
            return e
        }
        case .TOK_LPAREN: {
            if (nc_p_is_type_start(p, 1)) {
                usize save = p->pos
                nc_p_advance(p)
                AstType *ty = nc_p_parse_type(p)
                if (nc_p_match(p, .TOK_RPAREN)) {
                    if (nc_p_check(p, .TOK_LBRACE)) {
                        return nc_p_parse_compound_lit(p, ty, loc)
                    }
                    AstExpr *e = nc_p_alloc_expr(p, .EX_CAST, loc)
                    e->target_type = ty
                    e->is_c_cast = true
                    e->a = nc_p_parse_expr(p, 17)
                    return e
                }
                p->pos = save
            }
            nc_p_advance(p)
            AstExpr *inner = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            return inner
        }
        case .TOK_PLUS: case .TOK_MINUS: case .TOK_BANG: case .TOK_TILDE:
        case .TOK_STAR: case .TOK_AMP: case .TOK_PLUSPLUS:
        case .TOK_MINUSMINUS: {
            nc_p_advance(p)
            AstExpr *e = nc_p_alloc_expr(p, .EX_UNARY, loc)
            e->op = t->kind
            e->a = nc_p_parse_expr(p, 17)
            return e
        }
        default: {
            AstExpr *pe = nc_p_try_prim_owner_expr(p)
            if (pe != nil) return pe
            nc_diag_error(p->diag, loc, "expected expression")
            if (!nc_p_check(p, .TOK_EOF) && !nc_p_check(p, .TOK_RBRACE) &&
                !nc_p_check(p, .TOK_RPAREN)) {
                nc_p_advance(p)
            }
            return nc_p_alloc_expr(p, .EX_INT, loc)
        }
    }
}

static i32 nc_infix_prec(TokenKind k) {
    switch (k) {
        case .TOK_EQ: case .TOK_PLUSEQ: case .TOK_MINUSEQ: case .TOK_STAREQ:
        case .TOK_SLASHEQ: case .TOK_PERCENTEQ: case .TOK_AMPEQ:
        case .TOK_PIPEEQ: case .TOK_CARETEQ: case .TOK_LSHIFTEQ:
        case .TOK_RSHIFTEQ:
            return 2
        case .TOK_KW_CATCH: return 3
        case .TOK_QUESTION: return 4
        case .TOK_QQUESTION: return 5
        case .TOK_PIPEPIPE: return 6
        case .TOK_AMPAMP: return 7
        case .TOK_PIPE: return 8
        case .TOK_CARET: return 9
        case .TOK_AMP: return 10
        case .TOK_EQEQ: case .TOK_BANGEQ: return 11
        case .TOK_LT: case .TOK_LTEQ: case .TOK_GT: case .TOK_GTEQ:
        case .TOK_KW_IN: return 12
        case .TOK_LSHIFT: case .TOK_RSHIFT: return 13
        case .TOK_PLUS: case .TOK_MINUS: case .TOK_PLUS_PCT:
        case .TOK_MINUS_PCT: case .TOK_PLUS_PIPE: case .TOK_MINUS_PIPE:
            return 14
        case .TOK_STAR: case .TOK_SLASH: case .TOK_PERCENT:
        case .TOK_STAR_PCT: case .TOK_STAR_PIPE:
            return 15
        case .TOK_KW_AS: return 16
        default: return -1
    }
}

static void nc_parse_call_args(Parser *p, AstExpr *call) {
    usize cap = 0
    const char **names = nil
    bool any_named = false
    if (!nc_p_check(p, .TOK_RPAREN)) {
        for (;;) {
            const char *aname = nil
            if (nc_p_check(p, .TOK_DOT) &&
                nc_p_peek(p, 1)->kind == .TOK_IDENT &&
                nc_p_peek(p, 2)->kind == .TOK_EQ) {
                nc_p_advance(p)
                aname = nc_p_advance(p)->text
                nc_p_advance(p)
                any_named = true
            }
            usize before = p->pos
            AstExpr *arg = nc_p_parse_assign_expr(p)
            usize prev_cap = cap
            nc_push_expr(p, &call->args, &call->arg_count, &cap, arg)
            if (p->pos == before) {
                if (!nc_p_check(p, .TOK_EOF)) nc_p_advance(p)
                break
            }
            if (any_named && (names == nil || cap != prev_cap)) {
                const char **nn = (const char **)nc_arena_alloc_zero(
                    p->arena, cap * sizeof(const char *))
                if (call->arg_count > 1 && names != nil) {
                    memcpy(nn, names,
                           (call->arg_count - 1) * sizeof(const char *))
                }
                names = nn
            }
            if (names != nil) names[call->arg_count - 1] = aname
            if (!nc_p_match(p, .TOK_COMMA)) break
        }
    }
    if (any_named) call->arg_names = names
    nc_p_expect(p, .TOK_RPAREN, "')'")
}

static AstExpr *nc_parse_postfix(Parser *p, AstExpr *lhs) {
    for (;;) {
        const Token *t = nc_p_cur(p)
        SourceLoc loc = t->loc

        if (t->kind == .TOK_LPAREN) {
            nc_p_advance(p)
            AstExpr *call = nc_p_alloc_expr(p, .EX_CALL, loc)
            call->a = lhs
            nc_parse_call_args(p, call)
            lhs = call
        } else if (t->kind == .TOK_LT &&
                   (lhs->kind == .EX_IDENT || lhs->kind == .EX_MEMBER)) {
            AstType **targs = nil
            usize tcount = 0
            if (nc_p_try_parse_type_args(p, &targs, &tcount, true)) {
                SourceLoc cloc = nc_p_advance(p)->loc
                AstExpr *call = nc_p_alloc_expr(p, .EX_CALL, cloc)
                call->a = lhs
                call->type_args = targs
                call->type_arg_count = tcount
                nc_parse_call_args(p, call)
                lhs = call
            } else {
                break
            }
        } else if (t->kind == .TOK_LBRACKET) {
            nc_p_advance(p)
            AstExpr *lo = nc_p_parse_expr(p, 0)
            if (nc_p_check(p, .TOK_DOTDOTLT) ||
                nc_p_check(p, .TOK_ELLIPSIS)) {
                bool inc = (nc_p_advance(p)->kind == .TOK_ELLIPSIS)
                AstExpr *hi = nc_p_parse_expr(p, 0)
                nc_p_expect(p, .TOK_RBRACKET, "']'")
                AstExpr *sl = nc_p_alloc_expr(p, .EX_SLICE, loc)
                sl->a = lhs; sl->b = lo; sl->c = hi
                sl->is_inclusive = inc
                lhs = sl
            } else {
                nc_p_expect(p, .TOK_RBRACKET, "']'")
                AstExpr *ix = nc_p_alloc_expr(p, .EX_INDEX, loc)
                ix->a = lhs; ix->b = lo
                lhs = ix
            }
        } else if (t->kind == .TOK_DOT || t->kind == .TOK_ARROW) {
            bool arrow = (nc_p_advance(p)->kind == .TOK_ARROW)
            const Token *m = nc_p_expect_member_name(p, "member name")
            AstExpr *mem = nc_p_alloc_expr(p, .EX_MEMBER, loc)
            mem->a = lhs; mem->is_arrow = arrow
            mem->text = m->text; mem->text_len = m->len
            lhs = mem
        } else if (t->kind == .TOK_PLUSPLUS || t->kind == .TOK_MINUSMINUS) {
            nc_p_advance(p)
            AstExpr *pf = nc_p_alloc_expr(p, .EX_POSTFIX, loc)
            pf->op = t->kind; pf->a = lhs
            lhs = pf
        } else if (t->kind == .TOK_QUESTION &&
                   (nc_p_peek(p, 1)->kind == .TOK_NEWLINE ||
                    nc_p_peek(p, 1)->kind == .TOK_SEMI ||
                    nc_p_peek(p, 1)->kind == .TOK_RPAREN ||
                    nc_p_peek(p, 1)->kind == .TOK_COMMA ||
                    nc_p_peek(p, 1)->kind == .TOK_RBRACE)) {
            nc_p_advance(p)
            AstExpr *pf = nc_p_alloc_expr(p, .EX_POSTFIX, loc)
            pf->op = .TOK_QUESTION; pf->a = lhs
            lhs = pf
        } else {
            break
        }
    }
    return lhs
}

static AstExpr *nc_parse_catch_rhs(Parser *p, AstExpr *lhs, SourceLoc loc) {
    AstExpr *e = nc_p_alloc_expr(p, .EX_CATCH, loc)
    e->a = lhs
    if (nc_p_check(p, .TOK_LBRACE) &&
        nc_p_peek(p, 1)->kind == .TOK_RBRACE) {
        nc_p_advance(p)
        nc_p_advance(p)
        e->catch_clause.is_discard = true
    } else if (nc_p_check(p, .TOK_LBRACE)) {
        e->catch_clause.handler_stmt = nc_p_parse_block(p)
    } else if (nc_p_match(p, .TOK_KW_RETURN)) {
        e->catch_clause.is_return = true
        if (!nc_p_at_term(p)) {
            e->catch_clause.fallback_expr = nc_p_parse_assign_expr(p)
        }
    } else if (nc_p_match(p, .TOK_KW_FAIL)) {
        e->catch_clause.is_fail = true
        e->catch_clause.fallback_expr = nc_p_parse_assign_expr(p)
    } else if (nc_p_check(p, .TOK_LPAREN) && nc_p_is_type_start(p, 1)) {
        nc_p_advance(p)
        e->catch_clause.err_type = nc_p_parse_type(p)
        e->catch_clause.err_name =
            nc_p_expect(p, .TOK_IDENT, "error variable name")->text
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_skip_nl(p)
        if (nc_p_check(p, .TOK_KW_SWITCH)) {
            SourceLoc sloc = nc_p_advance(p)->loc
            AstStmt *sw = nc_p_alloc_stmt(p, .ST_SWITCH_PAT, sloc)
            nc_p_expect(p, .TOK_LPAREN, "'(' after switch")
            sw->expr = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            nc_p_skip_nl(p)
            sw->arms = nc_p_parse_switch_arms(p, true, &sw->arm_count)
            e->catch_clause.handler_stmt = sw
        } else {
            e->catch_clause.handler_stmt = nc_p_parse_stmt(p)
        }
    } else {
        e->catch_clause.fallback_expr = nc_p_parse_assign_expr(p)
    }
    return e
}

AstExpr *nc_p_parse_expr(Parser *p, i32 min_prec) {
    AstExpr *lhs = nc_parse_primary(p)
    lhs = nc_parse_postfix(p, lhs)

    for (;;) {
        if (nc_p_check(p, .TOK_NEWLINE)) {
            usize k = 1
            while (nc_p_peek(p, k)->kind == .TOK_NEWLINE) k += 1
            if (nc_p_peek(p, k)->kind == .TOK_PLUS &&
                nc_infix_prec(.TOK_PLUS) >= min_prec) {
                while (nc_p_check(p, .TOK_NEWLINE)) nc_p_advance(p)
            }
        }
        TokenKind op = nc_p_cur(p)->kind
        i32 prec = nc_infix_prec(op)
        if (prec < min_prec) {
            break
        }
        SourceLoc loc = nc_p_cur(p)->loc

        if (op == .TOK_KW_AS) {
            nc_p_advance(p)
            AstExpr *cast = nc_p_alloc_expr(p, .EX_CAST, loc)
            cast->target_type = nc_p_parse_type(p)
            cast->a = lhs
            lhs = nc_parse_postfix(p, cast)
            continue
        }
        if (op == .TOK_KW_CATCH) {
            nc_p_advance(p)
            lhs = nc_parse_catch_rhs(p, lhs, loc)
            continue
        }
        if (op == .TOK_QUESTION) {
            nc_p_advance(p)
            AstExpr *then_e = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_COLON, "':' in ternary expression")
            AstExpr *else_e = nc_p_parse_expr(p, prec)
            AstExpr *tern = nc_p_alloc_expr(p, .EX_TERNARY, loc)
            tern->a = lhs; tern->b = then_e; tern->c = else_e
            lhs = tern
            continue
        }

        if (op == .TOK_KW_IN) {
            nc_p_advance(p)
            AstExpr *lo = nc_p_parse_expr(p, prec + 1)
            if (nc_p_check(p, .TOK_ELLIPSIS) ||
                nc_p_check(p, .TOK_DOTDOTLT)) {
                bool inc = (nc_p_advance(p)->kind == .TOK_ELLIPSIS)
                AstExpr *hi = nc_p_parse_expr(p, prec + 1)
                AstExpr *inr = nc_p_alloc_expr(p, .EX_IN_RANGE, loc)
                inr->a = lhs; inr->b = lo; inr->c = hi
                inr->is_inclusive = inc
                lhs = inr
                continue
            }
            AstExpr *bin = nc_p_alloc_expr(p, .EX_BINARY, loc)
            bin->op = op; bin->a = lhs; bin->b = lo
            lhs = bin
            continue
        }
        nc_p_advance(p)
        i32 next_min = (prec == 2 || prec == 5) ? prec : (prec + 1)
        AstExpr *rhs = nc_p_parse_expr(p, next_min)
        AstExpr *bin = nc_p_alloc_expr(p, .EX_BINARY, loc)
        bin->op = op; bin->a = lhs; bin->b = rhs
        lhs = bin
    }
    return lhs
}

AstExpr *nc_p_parse_assign_expr(Parser *p) {
    return nc_p_parse_expr(p, 0)
}
