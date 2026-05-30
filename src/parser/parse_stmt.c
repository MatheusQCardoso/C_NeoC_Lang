#include "parser/parser.h"

#include <string.h>

AstStmt *p_alloc_stmt(Parser *p, StmtKind kind, SourceLoc loc)
{
    AstStmt *s = (AstStmt *)arena_alloc_zero(p->arena, sizeof(AstStmt));
    s->kind = kind;
    s->loc = loc;
    return s;
}

static void push_stmt(Parser *p, AstStmt ***arr, size_t *cnt,
                      size_t *cap, AstStmt *val)
{
    if (*cnt == *cap) {
        size_t nc = *cap ? *cap * 2u : 8u;
        AstStmt **na = (AstStmt **)arena_alloc(
            p->arena, nc * sizeof(AstStmt *));
        if (*cnt > 0u) {
            memcpy(na, *arr, *cnt * sizeof(AstStmt *));
        }
        *arr = na;
        *cap = nc;
    }
    (*arr)[(*cnt)++] = val;
}

SwitchArm *p_parse_switch_arms(Parser *p, bool is_expr, size_t *out_count)
{
    p_expect(p, TOK_LBRACE, "'{' in switch");
    SwitchArm *arms = NULL;
    size_t count = 0u, cap = 0u;
    p_skip_nl(p);

    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        SwitchArm arm;
        memset(&arm, 0, sizeof(arm));
        if (p_match(p, TOK_KW_DEFAULT)) {
            arm.is_default = true;
        } else {
            SwitchArmPat *pats = NULL;
            size_t pc = 0u, pcap = 0u;
            for (;;) {
                SwitchArmPat pat;
                memset(&pat, 0, sizeof(pat));
                if (p_check(p, TOK_DOTDOTLT)) {
                    p_advance(p);
                    pat.is_range = true;
                    pat.is_open_low = true;
                    pat.hi = p_parse_expr(p, 12);
                } else if (p_is_type_start(p, 0u) &&
                           p_peek(p, 1u)->kind == TOK_IDENT &&
                           p_peek(p, 2u)->kind == TOK_KW_IF) {
                    pat.bind_type = p_parse_type(p);
                    pat.bind_name = p_advance(p)->text;
                    arm.pats = NULL;
                } else if (p_check(p, TOK_DOT) &&
                           p_peek(p, 1u)->kind == TOK_IDENT &&
                           p_peek(p, 2u)->kind == TOK_LPAREN &&
                           p_is_type_start(p, 3u)) {
                    SourceLoc vloc = p_advance(p)->loc;
                    const Token *vn = p_advance(p);
                    AstExpr *ve = p_alloc_expr(p, EX_ENUM_LIT, vloc);
                    ve->text = vn->text;
                    ve->text_len = vn->len;
                    pat.lo = ve;
                    p_advance(p); /* '(' */
                    size_t bcap = 0u;
                    while (!p_check(p, TOK_RPAREN) && !p_check(p, TOK_EOF)) {
                        AstType *bt = p_parse_type(p);
                        const char *bn = p_expect(
                            p, TOK_IDENT, "binding variable name")->text;
                        if (pat.bind_count == bcap) {
                            size_t nc = bcap ? bcap * 2u : 4u;
                            AstType **nt = (AstType **)arena_alloc(
                                p->arena, nc * sizeof(AstType *));
                            const char **nn = (const char **)arena_alloc(
                                p->arena, nc * sizeof(const char *));
                            if (pat.bind_count > 0u) {
                                memcpy(nt, pat.bind_types,
                                       pat.bind_count * sizeof(AstType *));
                                memcpy(nn, pat.bind_names,
                                       pat.bind_count * sizeof(const char *));
                            }
                            pat.bind_types = nt;
                            pat.bind_names = nn;
                            bcap = nc;
                        }
                        pat.bind_types[pat.bind_count] = bt;
                        pat.bind_names[pat.bind_count] = bn;
                        pat.bind_count++;
                        if (!p_match(p, TOK_COMMA)) break;
                    }
                    if (pat.bind_count > 0u) {
                        pat.bind_type = pat.bind_types[0];
                        pat.bind_name = pat.bind_names[0];
                    }
                    p_expect(p, TOK_RPAREN, "')'");
                } else {
                    AstExpr *lo = p_parse_expr(p, 12);
                    if (p_check(p, TOK_DOTDOTLT) || p_check(p, TOK_ELLIPSIS)) {
                        pat.is_range = true;
                        pat.is_inclusive = (p_advance(p)->kind == TOK_ELLIPSIS);
                        pat.lo = lo;
                        pat.hi = p_parse_expr(p, 12);
                    } else {
                        pat.lo = lo;
                    }
                }
                if (pc == pcap) {
                    size_t nc = pcap ? pcap * 2u : 4u;
                    SwitchArmPat *np = (SwitchArmPat *)arena_alloc(
                        p->arena, nc * sizeof(SwitchArmPat));
                    if (pc > 0u) memcpy(np, pats, pc * sizeof(SwitchArmPat));
                    pats = np;
                    pcap = nc;
                }
                pats[pc++] = pat;
                if (!p_match(p, TOK_PIPE)) {
                    break;
                }
            }
            arm.pats = pats;
            arm.pat_count = pc;
            if (p_match(p, TOK_KW_IF)) {
                arm.guard = p_parse_expr(p, 0);
            }
        }

        p_expect(p, TOK_FATARROW, "'=>' in switch arm");
        p_skip_nl(p);
        if (is_expr && !p_check(p, TOK_LBRACE) &&
            !p_check(p, TOK_KW_RETURN) && !p_check(p, TOK_KW_FAIL) &&
            !p_check(p, TOK_KW_BREAK) && !p_check(p, TOK_KW_CONTINUE)) {
            arm.body_expr = p_parse_assign_expr(p);
        } else {
            arm.body_stmt = p_parse_stmt(p);
        }

        if (count == cap) {
            size_t nc = cap ? cap * 2u : 8u;
            SwitchArm *na = (SwitchArm *)arena_alloc(
                p->arena, nc * sizeof(SwitchArm));
            if (count > 0u) memcpy(na, arms, count * sizeof(SwitchArm));
            arms = na;
            cap = nc;
        }
        arms[count++] = arm;
        p_match(p, TOK_COMMA);
        p_skip_nl(p);
    }

    p_expect(p, TOK_RBRACE, "'}'");
    *out_count = count;
    return arms;
}

static bool is_pattern_switch(const Parser *p)
{
    size_t i = 0u;
    int depth = 0;
    while (p_peek(p, i)->kind != TOK_EOF) {
        TokenKind k = p_peek(p, i)->kind;
        if (k == TOK_LBRACE) depth++;
        else if (k == TOK_RBRACE) {
            depth--;
            if (depth == 0) return false;
        } else if (depth == 1) {
            if (k == TOK_KW_CASE) return false;
            if (k == TOK_FATARROW) return true;
        }
        i++;
    }
    return false;
}

static AstStmt *parse_switch_stmt(Parser *p, SourceLoc loc)
{
    p_expect(p, TOK_LPAREN, "'(' after switch");
    AstExpr *scrut = p_parse_expr(p, 0);
    p_expect(p, TOK_RPAREN, "')'");
    p_skip_nl(p);

    if (is_pattern_switch(p)) {
        AstStmt *s = p_alloc_stmt(p, ST_SWITCH_PAT, loc);
        s->expr = scrut;
        s->arms = p_parse_switch_arms(p, false, &s->arm_count);
        return s;
    }

    AstStmt *s = p_alloc_stmt(p, ST_SWITCH_C, loc);
    s->expr = scrut;
    p_expect(p, TOK_LBRACE, "'{'");
    CaseItem *cases = NULL;
    size_t cc = 0u, ccap = 0u;
    p_skip_nl(p);

    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        CaseItem ci;
        memset(&ci, 0, sizeof(ci));
        if (p_match(p, TOK_KW_DEFAULT)) {
            ci.is_default = true;
            p_expect(p, TOK_COLON, "':'");
        } else {
            p_expect(p, TOK_KW_CASE, "'case' or 'default'");
            ci.val = p_parse_expr(p, 0);
            p_expect(p, TOK_COLON, "':'");
        }
        size_t scap = 0u;
        p_skip_nl(p);
        while (!p_check(p, TOK_KW_CASE) && !p_check(p, TOK_KW_DEFAULT) &&
               !p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
            AstStmt *st = p_parse_stmt(p);
            push_stmt(p, &ci.stmts, &ci.stmt_count, &scap, st);
            p_skip_nl(p);
        }
        if (cc == ccap) {
            size_t nc = ccap ? ccap * 2u : 8u;
            CaseItem *ncases = (CaseItem *)arena_alloc(
                p->arena, nc * sizeof(CaseItem));
            if (cc > 0u) memcpy(ncases, cases, cc * sizeof(CaseItem));
            cases = ncases;
            ccap = nc;
        }
        cases[cc++] = ci;
    }
    p_expect(p, TOK_RBRACE, "'}'");
    s->cases = cases;
    s->case_count = cc;
    return s;
}

AstStmt *p_parse_var_stmt(Parser *p, bool is_static, bool is_const_hint)
{
    SourceLoc loc = p_cur(p)->loc;
    AstType *ty = p_parse_type(p);
    if (is_const_hint) {
        ty->is_const = true;
    }
    const Token *nm = p_expect_name(p, "variable name");
    const char *vname = nm->text;
    ty = p_parse_type_suffixes(p, ty, &vname);

    AstStmt *s = p_alloc_stmt(p, ST_VAR, loc);
    s->var_type = ty;
    s->name = vname;
    s->is_static = is_static;
    s->is_const = ty->is_const;

    if (p_match(p, TOK_EQ)) {
        if (p_match(p, TOK_KW_UNINIT)) {
            s->is_uninit = true;
        } else {
            s->init_expr = p_parse_assign_expr(p);
        }
    }
    p_expect_term(p);
    return s;
}

static bool is_for_in(const Parser *p)
{
    size_t i = 0u;
    int depth = 0;
    while (p_peek(p, i)->kind != TOK_EOF) {
        TokenKind k = p_peek(p, i)->kind;
        if (k == TOK_LPAREN) depth++;
        else if (k == TOK_RPAREN) {
            if (depth == 0) return false;
            depth--;
        } else if (depth == 0) {
            if (k == TOK_SEMI) return false;
            if (k == TOK_KW_IN) return true;
        }
        i++;
    }
    return false;
}

static AstStmt *parse_for_stmt(Parser *p, SourceLoc loc, const char *label)
{
    p_expect(p, TOK_LPAREN, "'(' after for");
    bool prev_bi = p->allow_brace_init;
    p->allow_brace_init = false;

    if (is_for_in(p)) {
        AstType *t1 = p_parse_type(p);
        const char *n1 = p_expect(p, TOK_IDENT, "loop variable")->text;
        AstType *t2 = NULL;
        const char *n2 = NULL;
        if (p_match(p, TOK_COMMA)) {
            t2 = p_parse_type(p);
            n2 = p_expect(p, TOK_IDENT, "loop value variable")->text;
        }
        p_expect(p, TOK_KW_IN, "'in'");
        AstExpr *first = p_parse_expr(p, 0);
        if (!t2 && (p_check(p, TOK_DOTDOTLT) || p_check(p, TOK_ELLIPSIS))) {
            bool inc = (p_advance(p)->kind == TOK_ELLIPSIS);
            AstExpr *hi = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
            p->allow_brace_init = prev_bi;
            p_skip_nl(p);
            AstStmt *s = p_alloc_stmt(p, ST_FOR_RANGE, loc);
            s->var_type = t1; s->name = n1;
            s->init_expr = first; s->cond_expr = hi;
            s->is_inclusive = inc; s->msg = label;
            s->then_stmt = p_parse_stmt(p);
            return s;
        }
        p_expect(p, TOK_RPAREN, "')'");
        p->allow_brace_init = prev_bi;
        p_skip_nl(p);
        AstStmt *s = p_alloc_stmt(p, ST_FOR_SLICE, loc);
        s->var_type = t1; s->name = n1;
        s->var_type2 = t2; s->name2 = n2;
        s->expr = first; s->msg = label;
        s->then_stmt = p_parse_stmt(p);
        return s;
    }

    AstStmt *s = p_alloc_stmt(p, ST_FOR_C, loc);
    s->msg = label;
    if (!p_check(p, TOK_SEMI)) {
        if (p_is_type_start(p, 0u)) {
            s->init_stmt = p_parse_var_stmt(p, false, false);
        } else {
            s->init_expr = p_parse_expr(p, 0);
            p_expect(p, TOK_SEMI, "';'");
        }
    } else {
        p_advance(p);
    }
    if (!p_check(p, TOK_SEMI)) {
        s->cond_expr = p_parse_expr(p, 0);
    }
    p_expect(p, TOK_SEMI, "';'");
    if (!p_check(p, TOK_RPAREN)) {
        s->step_expr = p_parse_expr(p, 0);
    }
    p_expect(p, TOK_RPAREN, "')'");
    p->allow_brace_init = prev_bi;
    p_skip_nl(p);
    s->then_stmt = p_parse_stmt(p);
    return s;
}

AstStmt *p_parse_block(Parser *p)
{
    SourceLoc loc = p_expect(p, TOK_LBRACE, "'{'")->loc;
    AstStmt *b = p_alloc_stmt(p, ST_BLOCK, loc);
    size_t cap = 0u;
    p_skip_nl(p);
    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        AstStmt *st = p_parse_stmt(p);
        push_stmt(p, &b->stmts, &b->stmt_count, &cap, st);
        p_skip_nl(p);
    }
    p_expect(p, TOK_RBRACE, "'}'");
    return b;
}

AstStmt *p_parse_stmt(Parser *p)
{
    p_skip_nl(p);
    const Token *t = p_cur(p);
    SourceLoc loc = t->loc;

    if (p_match(p, TOK_SEMI)) {
        return p_alloc_stmt(p, ST_EMPTY, loc);
    }
    if (t->kind == TOK_PREPROC) {
        p_advance(p);
        AstStmt *s = p_alloc_stmt(p, ST_PREPROC, loc);
        s->msg = t->text;
        return s;
    }
    if (t->kind == TOK_LBRACE) {
        return p_parse_block(p);
    }
    if (t->kind == TOK_IDENT && p_peek(p, 1u)->kind == TOK_COLON) {
        const char *lbl = p_advance(p)->text;
        p_advance(p);
        p_skip_nl(p);
        if (p_match(p, TOK_KW_FOR)) {
            return parse_for_stmt(p, loc, lbl);
        }
        AstStmt *s = p_alloc_stmt(p, ST_LABEL, loc);
        s->name = lbl;
        s->then_stmt = p_parse_stmt(p);
        return s;
    }
    if (p_match(p, TOK_KW_IF)) {
        AstStmt *s = p_alloc_stmt(p, ST_IF, loc);
        p_expect(p, TOK_LPAREN, "'('");
        bool prev_bi = p->allow_brace_init;
        p->allow_brace_init = false;
        s->expr = p_parse_expr(p, 0);
        p->allow_brace_init = prev_bi;
        p_expect(p, TOK_RPAREN, "')'");
        p_skip_nl(p);
        s->then_stmt = p_parse_stmt(p);
        p_skip_nl(p);
        if (p_match(p, TOK_KW_ELSE)) {
            p_skip_nl(p);
            s->else_stmt = p_parse_stmt(p);
        }
        return s;
    }
    if (p_check(p, TOK_KW_GUARD) && p_peek(p, 1u)->kind == TOK_LPAREN) {
        p_advance(p);
        AstStmt *s = p_alloc_stmt(p, ST_GUARD, loc);
        p_expect(p, TOK_LPAREN, "'('");
        bool prev_bi = p->allow_brace_init;
        p->allow_brace_init = false;
        s->expr = p_parse_expr(p, 0);
        p->allow_brace_init = prev_bi;
        p_expect(p, TOK_RPAREN, "')'");
        p_skip_nl(p);
        p_expect(p, TOK_KW_ELSE, "'else' after guard");
        p_skip_nl(p);
        s->else_stmt = p_parse_block(p);
        return s;
    }
    if (p_match(p, TOK_KW_DEFER)) {
        AstStmt *s = p_alloc_stmt(p, ST_DEFER, loc);
        p_skip_nl(p);
        s->then_stmt = p_parse_stmt(p);
        return s;
    }
    if (p_match(p, TOK_KW_WHILE)) {
        AstStmt *s = p_alloc_stmt(p, ST_WHILE, loc);
        p_expect(p, TOK_LPAREN, "'('");
        bool prev_bi = p->allow_brace_init;
        p->allow_brace_init = false;
        s->expr = p_parse_expr(p, 0);
        p->allow_brace_init = prev_bi;
        p_expect(p, TOK_RPAREN, "')'");
        p_skip_nl(p);
        s->then_stmt = p_parse_stmt(p);
        return s;
    }
    if (p_match(p, TOK_KW_DO)) {
        AstStmt *s = p_alloc_stmt(p, ST_DO_WHILE, loc);
        p_skip_nl(p);
        s->then_stmt = p_parse_stmt(p);
        p_skip_nl(p);
        p_expect(p, TOK_KW_WHILE, "'while'");
        p_expect(p, TOK_LPAREN, "'('");
        s->expr = p_parse_expr(p, 0);
        p_expect(p, TOK_RPAREN, "')'");
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_FOR)) {
        return parse_for_stmt(p, loc, NULL);
    }
    if (p_match(p, TOK_KW_SWITCH)) {
        return parse_switch_stmt(p, loc);
    }
    if (p_match(p, TOK_KW_RETURN)) {
        AstStmt *s = p_alloc_stmt(p, ST_RETURN, loc);
        if (!p_at_term(p)) {
            s->expr = p_parse_expr(p, 0);
        }
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_FAIL)) {
        AstStmt *s = p_alloc_stmt(p, ST_FAIL, loc);
        s->expr = p_parse_expr(p, 0);
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_BREAK)) {
        AstStmt *s = p_alloc_stmt(p, ST_BREAK, loc);
        if (p_check(p, TOK_IDENT)) s->name = p_advance(p)->text;
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_CONTINUE)) {
        AstStmt *s = p_alloc_stmt(p, ST_CONTINUE, loc);
        if (p_check(p, TOK_IDENT)) s->name = p_advance(p)->text;
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_GOTO)) {
        AstStmt *s = p_alloc_stmt(p, ST_GOTO, loc);
        s->name = p_expect(p, TOK_IDENT, "label name")->text;
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_STATIC_ASSERT) ||
        p_match(p, TOK_KW_STATIC_ASSERT_C)) {
        AstStmt *s = p_alloc_stmt(p, ST_STATIC_ASSERT, loc);
        p_expect(p, TOK_LPAREN, "'('");
        s->expr = p_parse_expr(p, 0);
        if (p_match(p, TOK_COMMA)) {
            s->msg = p_expect(p, TOK_STRING, "message string")->text;
        }
        p_expect(p, TOK_RPAREN, "')'");
        p_expect_term(p);
        return s;
    }
    if (p_match(p, TOK_KW_STATIC)) {
        return p_parse_var_stmt(p, true, false);
    }
    if (p_is_type_start(p, 0u)) {
        return p_parse_var_stmt(p, false, false);
    }

    AstStmt *s = p_alloc_stmt(p, ST_EXPR, loc);
    s->expr = p_parse_expr(p, 0);
    p_expect_term(p);
    return s;
}
