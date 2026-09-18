#include "parser/parser.h"

#include <stdlib.h>
#include <string.h>

AstExpr *p_alloc_expr(Parser *p, ExprKind kind, SourceLoc loc)
{
    AstExpr *e = (AstExpr *)arena_alloc_zero(p->arena, sizeof(AstExpr));
    e->kind = kind;
    e->loc = loc;
    return e;
}

static void push_expr(Parser *p, AstExpr ***arr, size_t *cnt,
                      size_t *cap, AstExpr *val)
{
    if (*cnt == *cap) {
        size_t nc = *cap ? *cap * 2u : 4u;
        AstExpr **na = (AstExpr **)arena_alloc(
            p->arena, nc * sizeof(AstExpr *));
        if (*cnt > 0u) {
            memcpy(na, *arr, *cnt * sizeof(AstExpr *));
        }
        *arr = na;
        *cap = nc;
    }
    (*arr)[(*cnt)++] = val;
}

AstExpr *p_parse_compound_lit(Parser *p, AstType *ty, SourceLoc loc)
{
    AstExpr *e = p_alloc_expr(p, EX_COMPOUND, loc);
    e->target_type = ty;
    p_expect(p, TOK_LBRACE, "'{'");

    InitItem *items = NULL;
    size_t count = 0u, cap = 0u;
    p_skip_nl(p);
    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        InitItem it;
        memset(&it, 0, sizeof(it));
        if (p_check(p, TOK_DOT) && p_peek(p, 1u)->kind == TOK_IDENT &&
            p_peek(p, 2u)->kind == TOK_EQ) {
            p_advance(p);
            it.is_designator_field = true;
            it.field_name = p_advance(p)->text;
            p_advance(p);
            it.value = p_parse_assign_expr(p);
        } else if (p_check(p, TOK_LBRACKET)) {
            p_advance(p);
            it.is_designator_index = true;
            it.index_expr = p_parse_expr(p, 0);
            p_expect(p, TOK_RBRACKET, "']'");
            p_expect(p, TOK_EQ, "'='");
            it.value = p_parse_assign_expr(p);
        } else {
            AstExpr *first = p_parse_assign_expr(p);
            if (p_match(p, TOK_COLON)) {
                e->kind = EX_MAP_LIT;
                it.index_expr = first;
                it.value = p_parse_assign_expr(p);
            } else {
                it.value = first;
            }
        }

        if (count == cap) {
            size_t nc = cap ? cap * 2u : 8u;
            InitItem *ni = (InitItem *)arena_alloc(
                p->arena, nc * sizeof(InitItem));
            if (count > 0u) {
                memcpy(ni, items, count * sizeof(InitItem));
            }
            items = ni;
            cap = nc;
        }
        items[count++] = it;
        p_skip_nl(p);
        if (!p_match(p, TOK_COMMA)) {
            break;
        }
        p_skip_nl(p);
    }
    p_expect(p, TOK_RBRACE, "'}'");
    e->inits = items;
    e->init_count = count;
    return e;
}


AstExpr *p_parse_switch_expr(Parser *p, SourceLoc loc)
{
    AstExpr *e = p_alloc_expr(p, EX_SWITCH, loc);
    p_expect(p, TOK_LPAREN, "'(' after switch");
    e->a = p_parse_expr(p, 0);
    p_expect(p, TOK_RPAREN, "')'");
    p_skip_nl(p);
    e->arms = p_parse_switch_arms(p, true, &e->arm_count);
    return e;
}

static AstExpr *parse_primary(Parser *p)
{
    const Token *t = p_cur(p);
    SourceLoc loc = t->loc;

    switch (t->kind) {
        case TOK_INT: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_INT, loc);
            e->text = t->text; e->text_len = t->len; return e;
        }
        case TOK_FLOAT: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_FLOAT, loc);
            e->text = t->text; e->text_len = t->len; return e;
        }
        case TOK_STRING: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_STRING, loc);
            p_concat_str_lits(p, t->kind, t, &e->text, &e->text_len); return e;
        }
        case TOK_RAW_STRING: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_RAW_STRING, loc);
            p_concat_str_lits(p, t->kind, t, &e->text, &e->text_len); return e;
        }
        case TOK_WSTRING: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_WSTRING, loc);
            p_concat_str_lits(p, t->kind, t, &e->text, &e->text_len); return e;
        }
        case TOK_CHAR: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_CHAR, loc);
            e->text = t->text; e->text_len = t->len; return e;
        }
        case TOK_WCHAR: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_WCHAR, loc);
            e->text = t->text; e->text_len = t->len; return e;
        }
        case TOK_KW_TRUE:
        case TOK_KW_FALSE: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_BOOL, loc);
            e->text = (t->kind == TOK_KW_TRUE) ? "true" : "false";
            e->text_len = (t->kind == TOK_KW_TRUE) ? 4u : 5u;
            return e;
        }
        case TOK_INTERP_START:
            return p_parse_interp(p, false);
        case TOK_WINTERP_START:
            return p_parse_interp(p, true);
        case TOK_DOT:
            p_advance(p);
            {
                const Token *v = p_expect(p, TOK_IDENT, "enum variant name");
                AstExpr *e = p_alloc_expr(p, EX_ENUM_LIT, loc);
                e->text = v->text; e->text_len = v->len; return e;
            }
        case TOK_LBRACE:
            return p_parse_compound_lit(p, NULL, loc);
        case TOK_KW_SWITCH:
            p_advance(p);
            return p_parse_switch_expr(p, loc);
        case TOK_KW_TODO: {
            p_advance(p);
            p_expect(p, TOK_LPAREN, "'(' after todo");
            p_expect(p, TOK_RPAREN, "')'");
            return p_alloc_expr(p, EX_TODO, loc);
        }
        case TOK_KW_NAMEOF: {
            p_advance(p);
            p_expect(p, TOK_LPAREN, "'(' after nameof");
            AstExpr *e = p_alloc_expr(p, EX_NAMEOF, loc);
            e->a = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
            return e;
        }
        case TOK_KW_TYPEINFO: {
            p_advance(p);
            p_expect(p, TOK_LPAREN, "'(' after typeinfo");
            AstExpr *e = p_alloc_expr(p, EX_TYPEINFO, loc);
            e->target_type = p_parse_type(p);
            p_expect(p, TOK_RPAREN, "')'");
            return e;
        }
        case TOK_KW_COMPTIME:
            p_advance(p);
            return p_parse_comptime_switch(p, loc);
        case TOK_KW_EMBED: {
            p_advance(p);
            p_expect(p, TOK_LPAREN, "'(' after embed");
            const Token *sp = p_expect(p, TOK_STRING, "file path string");
            p_expect(p, TOK_RPAREN, "')'");
            AstExpr *e = p_alloc_expr(p, EX_EMBED, loc);
            e->text = sp->text; e->text_len = sp->len;
            return e;
        }
        case TOK_KW_BITCAST: {
            p_advance(p);
            p_expect(p, TOK_LT, "'<'");
            AstType *ty = p_parse_type(p);
            p_expect(p, TOK_GT, "'>'");
            p_expect(p, TOK_LPAREN, "'('");
            AstExpr *op = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
            AstExpr *e = p_alloc_expr(p, EX_BITCAST, loc);
            e->target_type = ty; e->a = op;
            return e;
        }
        case TOK_KW_SIZEOF: {
            p_advance(p);
            if (p_check(p, TOK_LPAREN) && p_is_type_start(p, 1u)) {
                p_advance(p);
                AstType *ty = p_parse_type(p);
                p_expect(p, TOK_RPAREN, "')'");
                AstExpr *e = p_alloc_expr(p, EX_SIZEOF_TYPE, loc);
                e->target_type = ty;
                return e;
            }
            AstExpr *e = p_alloc_expr(p, EX_SIZEOF_EXPR, loc);
            e->a = p_parse_expr(p, 17);
            return e;
        }
        case TOK_KW_ALIGNOF:
        case TOK_KW_ALIGNOF_C: {
            p_advance(p);
            p_expect(p, TOK_LPAREN, "'('");
            AstType *ty = p_parse_type(p);
            p_expect(p, TOK_RPAREN, "')'");
            AstExpr *e = p_alloc_expr(p, EX_ALIGNOF_TYPE, loc);
            e->target_type = ty;
            return e;
        }
        case TOK_KW_GUARD: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_IDENT, loc);
            e->text = t->text; e->text_len = t->len;
            return e;
        }
        case TOK_IDENT: {
            /* Check malloc<T>(...) / calloc<T>(...) */
            if ((strcmp(t->text, "malloc") == 0 ||
                 strcmp(t->text, "calloc") == 0) &&
                p_peek(p, 1u)->kind == TOK_LT &&
                p_is_type_start(p, 2u)) {
                bool is_c = (strcmp(t->text, "calloc") == 0);
                p_advance(p);
                p_advance(p);
                AstType *ty = p_parse_type(p);
                p_expect(p, TOK_GT, "'>'");
                p_expect(p, TOK_LPAREN, "'('");
                AstExpr *e = p_alloc_expr(p, EX_ALLOC, loc);
                e->is_calloc = is_c;
                e->target_type = ty;
                size_t acap = 0u;
                if (!p_check(p, TOK_RPAREN)) {
                    for (;;) {
                        AstExpr *arg = p_parse_assign_expr(p);
                        push_expr(p, &e->args, &e->arg_count, &acap, arg);
                        if (!p_match(p, TOK_COMMA)) {
                            break;
                        }
                    }
                }
                p_expect(p, TOK_RPAREN, "')'");
                return e;
            }
            if (p_is_type_name(p, t->text) && p->allow_brace_init) {
                if (p_peek(p, 1u)->kind == TOK_LBRACE) {
                    AstType *ty = p_alloc_type(p, TY_NAMED, loc);
                    ty->name = p_advance(p)->text;
                    return p_parse_compound_lit(p, ty, loc);
                }
                if (p_peek(p, 1u)->kind == TOK_LT) {
                    size_t save_pos = p->pos;
                    const char *tname = p_advance(p)->text;
                    AstType **targs = NULL;
                    size_t tcount = 0u;
                    if (p_try_parse_type_args(p, &targs, &tcount, false) &&
                        p_check(p, TOK_LBRACE)) {
                        AstType *ty = p_alloc_type(p, TY_NAMED, loc);
                        ty->name = tname;
                        ty->type_args = targs;
                        ty->type_arg_count = tcount;
                        return p_parse_compound_lit(p, ty, loc);
                    }
                    p->pos = save_pos;
                }
            }
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_IDENT, loc);
            e->text = t->text; e->text_len = t->len;
            return e;
        }
        case TOK_LPAREN: {
            if (p_is_type_start(p, 1u)) {
                size_t save = p->pos;
                p_advance(p);
                AstType *ty = p_parse_type(p);
                if (p_match(p, TOK_RPAREN)) {
                    if (p_check(p, TOK_LBRACE)) {
                        return p_parse_compound_lit(p, ty, loc);
                    }
                    AstExpr *e = p_alloc_expr(p, EX_CAST, loc);
                    e->target_type = ty;
                    e->is_c_cast = true;
                    e->a = p_parse_expr(p, 17);
                    return e;
                }
                p->pos = save;
            }
            p_advance(p);
            AstExpr *inner = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
            return inner;
        }
        case TOK_PLUS: case TOK_MINUS: case TOK_BANG: case TOK_TILDE:
        case TOK_STAR: case TOK_AMP: case TOK_PLUSPLUS: case TOK_MINUSMINUS: {
            p_advance(p);
            AstExpr *e = p_alloc_expr(p, EX_UNARY, loc);
            e->op = t->kind;
            e->a = p_parse_expr(p, 17);
            return e;
        }
        default: {
            AstExpr *pe = p_try_prim_owner_expr(p);
            if (pe) return pe;
            diag_error(p->diag, loc, "expected expression");
            if (!p_check(p, TOK_EOF) && !p_check(p, TOK_RBRACE) &&
                !p_check(p, TOK_RPAREN)) {
                p_advance(p);
            }
            return p_alloc_expr(p, EX_INT, loc);
        }
    }
}

static int infix_prec(TokenKind k)
{
    switch (k) {
        case TOK_EQ: case TOK_PLUSEQ: case TOK_MINUSEQ: case TOK_STAREQ:
        case TOK_SLASHEQ: case TOK_PERCENTEQ: case TOK_AMPEQ: case TOK_PIPEEQ:
        case TOK_CARETEQ: case TOK_LSHIFTEQ: case TOK_RSHIFTEQ:
            return 2;
        case TOK_KW_CATCH: return 3;
        case TOK_QUESTION: return 4;
        case TOK_QQUESTION: return 5;
        case TOK_PIPEPIPE: return 6;
        case TOK_AMPAMP: return 7;
        case TOK_PIPE: return 8;
        case TOK_CARET: return 9;
        case TOK_AMP: return 10;
        case TOK_EQEQ: case TOK_BANGEQ: return 11;
        case TOK_LT: case TOK_LTEQ: case TOK_GT: case TOK_GTEQ:
        case TOK_KW_IN: return 12;
        case TOK_LSHIFT: case TOK_RSHIFT: return 13;
        case TOK_PLUS: case TOK_MINUS: case TOK_PLUS_PCT:
        case TOK_MINUS_PCT: case TOK_PLUS_PIPE: case TOK_MINUS_PIPE:
            return 14;
        case TOK_STAR: case TOK_SLASH: case TOK_PERCENT:
        case TOK_STAR_PCT: case TOK_STAR_PIPE:
            return 15;
        case TOK_KW_AS: return 16;
        default: return -1;
    }
}

static void parse_call_args(Parser *p, AstExpr *call)
{
    size_t cap = 0u, ncap = 0u;
    const char **names = NULL;
    if (!p_check(p, TOK_RPAREN)) {
        for (;;) {
            const char *aname = NULL;
            if (p_check(p, TOK_DOT) && p_peek(p, 1u)->kind == TOK_IDENT &&
                p_peek(p, 2u)->kind == TOK_EQ) {
                p_advance(p);
                aname = p_advance(p)->text;
                p_advance(p);
            }
            AstExpr *arg = p_parse_assign_expr(p);
            push_expr(p, &call->args, &call->arg_count, &cap, arg);
            if (aname || names) {
                if (cap != ncap) {
                    const char **nn = (const char **)arena_alloc_zero(
                        p->arena, cap * sizeof(const char *));
                    if (names && call->arg_count > 1u) {
                        memcpy(nn, names, (call->arg_count - 1u) *
                                          sizeof(const char *));
                    }
                    names = nn;
                    ncap = cap;
                }
                names[call->arg_count - 1u] = aname;
            }
            if (!p_match(p, TOK_COMMA)) break;
        }
    }
    call->arg_names = names;
    p_expect(p, TOK_RPAREN, "')'");
}

static AstExpr *parse_postfix(Parser *p, AstExpr *lhs)
{
    for (;;) {
        const Token *t = p_cur(p);
        SourceLoc loc = t->loc;

        if (t->kind == TOK_LPAREN) {
            p_advance(p);
            AstExpr *call = p_alloc_expr(p, EX_CALL, loc);
            call->a = lhs;
            parse_call_args(p, call);
            lhs = call;
        } else if (t->kind == TOK_LT &&
                   (lhs->kind == EX_IDENT || lhs->kind == EX_MEMBER)) {
            AstType **targs = NULL;
            size_t tcount = 0u;
            if (p_try_parse_type_args(p, &targs, &tcount, true)) {
                SourceLoc cloc = p_advance(p)->loc;
                AstExpr *call = p_alloc_expr(p, EX_CALL, cloc);
                call->a = lhs;
                call->type_args = targs;
                call->type_arg_count = tcount;
                parse_call_args(p, call);
                lhs = call;
            } else {
                break;
            }
        } else if (t->kind == TOK_LBRACKET) {
            p_advance(p);
            AstExpr *lo = p_parse_expr(p, 0);
            if (p_check(p, TOK_DOTDOTLT) || p_check(p, TOK_ELLIPSIS)) {
                bool inc = (p_advance(p)->kind == TOK_ELLIPSIS);
                AstExpr *hi = p_parse_expr(p, 0);
                p_expect(p, TOK_RBRACKET, "']'");
                AstExpr *sl = p_alloc_expr(p, EX_SLICE, loc);
                sl->a = lhs; sl->b = lo; sl->c = hi;
                sl->is_inclusive = inc;
                lhs = sl;
            } else {
                p_expect(p, TOK_RBRACKET, "']'");
                AstExpr *ix = p_alloc_expr(p, EX_INDEX, loc);
                ix->a = lhs; ix->b = lo;
                lhs = ix;
            }
        } else if (t->kind == TOK_DOT || t->kind == TOK_ARROW) {
            bool arrow = (p_advance(p)->kind == TOK_ARROW);
            const Token *m = p_expect(p, TOK_IDENT, "member name");
            AstExpr *mem = p_alloc_expr(p, EX_MEMBER, loc);
            mem->a = lhs; mem->is_arrow = arrow;
            mem->text = m->text; mem->text_len = m->len;
            lhs = mem;
        } else if (t->kind == TOK_PLUSPLUS || t->kind == TOK_MINUSMINUS) {
            p_advance(p);
            AstExpr *pf = p_alloc_expr(p, EX_POSTFIX, loc);
            pf->op = t->kind; pf->a = lhs;
            lhs = pf;
        } else if (t->kind == TOK_QUESTION &&
                   (p_peek(p, 1u)->kind == TOK_NEWLINE ||
                    p_peek(p, 1u)->kind == TOK_SEMI ||
                    p_peek(p, 1u)->kind == TOK_RPAREN ||
                    p_peek(p, 1u)->kind == TOK_COMMA ||
                    p_peek(p, 1u)->kind == TOK_RBRACE)) {
            p_advance(p);
            AstExpr *pf = p_alloc_expr(p, EX_POSTFIX, loc);
            pf->op = TOK_QUESTION; pf->a = lhs;
            lhs = pf;
        } else {
            break;
        }
    }
    return lhs;
}

static AstExpr *parse_catch_rhs(Parser *p, AstExpr *lhs, SourceLoc loc)
{
    AstExpr *e = p_alloc_expr(p, EX_CATCH, loc);
    e->a = lhs;
    if (p_check(p, TOK_LBRACE) && p_peek(p, 1u)->kind == TOK_RBRACE) {
        p_advance(p); p_advance(p);
        e->catch_clause.is_discard = true;
    } else if (p_check(p, TOK_LBRACE)) {
        e->catch_clause.handler_stmt = p_parse_block(p);
    } else if (p_match(p, TOK_KW_RETURN)) {
        e->catch_clause.is_return = true;
        if (!p_at_term(p)) {
            e->catch_clause.fallback_expr = p_parse_assign_expr(p);
        }
    } else if (p_match(p, TOK_KW_FAIL)) {
        e->catch_clause.is_fail = true;
        e->catch_clause.fallback_expr = p_parse_assign_expr(p);
    } else if (p_check(p, TOK_LPAREN) && p_is_type_start(p, 1u)) {
        p_advance(p);
        e->catch_clause.err_type = p_parse_type(p);
        e->catch_clause.err_name =
            p_expect(p, TOK_IDENT, "error variable name")->text;
        p_expect(p, TOK_RPAREN, "')'");
        p_skip_nl(p);
        if (p_check(p, TOK_KW_SWITCH)) {
            SourceLoc sloc = p_advance(p)->loc;
            AstStmt *sw = p_alloc_stmt(p, ST_SWITCH_PAT, sloc);
            p_expect(p, TOK_LPAREN, "'(' after switch");
            sw->expr = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
            p_skip_nl(p);
            sw->arms = p_parse_switch_arms(p, true, &sw->arm_count);
            e->catch_clause.handler_stmt = sw;
        } else {
            e->catch_clause.handler_stmt = p_parse_stmt(p);
        }
    } else {
        e->catch_clause.fallback_expr = p_parse_assign_expr(p);
    }
    return e;
}

AstExpr *p_parse_expr(Parser *p, int min_prec)
{
    AstExpr *lhs = parse_primary(p);
    lhs = parse_postfix(p, lhs);

    for (;;) {
        if (p_check(p, TOK_NEWLINE)) {
            size_t k = 1u;
            while (p_peek(p, k)->kind == TOK_NEWLINE) k++;
            if (p_peek(p, k)->kind == TOK_PLUS &&
                infix_prec(TOK_PLUS) >= min_prec) {
                while (p_check(p, TOK_NEWLINE)) p_advance(p);
            }
        }
        TokenKind op = p_cur(p)->kind;
        int prec = infix_prec(op);
        if (prec < min_prec) {
            break;
        }
        SourceLoc loc = p_cur(p)->loc;

        if (op == TOK_KW_AS) {
            p_advance(p);
            AstExpr *cast = p_alloc_expr(p, EX_CAST, loc);
            cast->target_type = p_parse_type(p);
            cast->a = lhs;
            lhs = parse_postfix(p, cast);
            continue;
        }
        if (op == TOK_KW_CATCH) {
            p_advance(p);
            lhs = parse_catch_rhs(p, lhs, loc);
            continue;
        }
        if (op == TOK_QUESTION) {
            p_advance(p);
            AstExpr *then_e = p_parse_expr(p, 0);
            p_expect(p, TOK_COLON, "':' in ternary expression");
            AstExpr *else_e = p_parse_expr(p, prec);
            AstExpr *tern = p_alloc_expr(p, EX_TERNARY, loc);
            tern->a = lhs; tern->b = then_e; tern->c = else_e;
            lhs = tern;
            continue;
        }

        if (op == TOK_KW_IN) {
            p_advance(p);
            AstExpr *lo = p_parse_expr(p, prec + 1);
            if (p_check(p, TOK_ELLIPSIS) || p_check(p, TOK_DOTDOTLT)) {
                bool inc = (p_advance(p)->kind == TOK_ELLIPSIS);
                AstExpr *hi = p_parse_expr(p, prec + 1);
                AstExpr *inr = p_alloc_expr(p, EX_IN_RANGE, loc);
                inr->a = lhs;
                inr->b = lo;
                inr->c = hi;
                inr->is_inclusive = inc;
                lhs = inr;
                continue;
            }
            AstExpr *bin = p_alloc_expr(p, EX_BINARY, loc);
            bin->op = op; bin->a = lhs; bin->b = lo;
            lhs = bin;
            continue;
        }
        p_advance(p);
        int next_min = (prec == 2 || prec == 5) ? prec : (prec + 1);
        AstExpr *rhs = p_parse_expr(p, next_min);
        AstExpr *bin = p_alloc_expr(p, EX_BINARY, loc);
        bin->op = op; bin->a = lhs; bin->b = rhs;
        lhs = bin;
    }
    return lhs;
}

AstExpr *p_parse_assign_expr(Parser *p)
{
    return p_parse_expr(p, 0);
}
