/* NeoC self-hosted statement parser */

include "parser"

AstStmt *nc_p_alloc_stmt(Parser *p, StmtKind kind, SourceLoc loc) {
    AstStmt *s = (AstStmt *)nc_arena_alloc_zero(p->arena, sizeof(AstStmt))
    s->kind = kind
    s->loc = loc
    return s
}

static void nc_push_stmt(Parser *p, AstStmt ***arr, usize *cnt,
                         usize *cap, AstStmt *val) {
    if (*cnt == *cap) {
        usize nc = *cap ? *cap * 2 : 8
        AstStmt **na = (AstStmt **)nc_arena_alloc(
            p->arena, nc * sizeof(AstStmt *))
        if (*cnt > 0) {
            memcpy(na, *arr, *cnt * sizeof(AstStmt *))
        }
        *arr = na
        *cap = nc
    }
    (*arr)[*cnt] = val
    *cnt += 1
}

SwitchArm *nc_p_parse_switch_arms(Parser *p, bool is_expr, usize *out_count) {
    nc_p_expect(p, .TOK_LBRACE, "'{' in switch")
    SwitchArm *arms = nil
    usize count = 0
    usize cap = 0
    nc_p_skip_nl(p)

    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        SwitchArm arm
        memset(&arm, 0, sizeof(arm))
        if (nc_p_match(p, .TOK_KW_DEFAULT)) {
            arm.is_default = true
        } else {
            SwitchArmPat *pats = nil
            usize pc = 0
            usize pcap = 0
            for (;;) {
                SwitchArmPat pat
                memset(&pat, 0, sizeof(pat))
                if (nc_p_check(p, .TOK_DOTDOTLT)) {
                    nc_p_advance(p)
                    pat.is_range = true
                    pat.is_open_low = true
                    pat.hi = nc_p_parse_expr(p, 12)
                } else if (nc_p_is_type_start(p, 0) &&
                           nc_p_peek(p, 1)->kind == .TOK_IDENT &&
                           nc_p_peek(p, 2)->kind == .TOK_KW_IF) {
                    pat.bind_type = nc_p_parse_type(p)
                    pat.bind_name = nc_p_advance(p)->text
                    arm.pats = nil
                } else if (nc_p_check(p, .TOK_DOT) &&
                           nc_p_peek(p, 1)->kind == .TOK_IDENT &&
                           nc_p_peek(p, 2)->kind == .TOK_LPAREN &&
                           nc_p_is_type_start(p, 3)) {
                    SourceLoc vloc = nc_p_advance(p)->loc
                    const Token *vn = nc_p_advance(p)
                    AstExpr *ve = nc_p_alloc_expr(p, .EX_ENUM_LIT, vloc)
                    ve->text = vn->text
                    ve->text_len = vn->len
                    pat.lo = ve
                    nc_p_advance(p)
                    usize bcap = 0
                    while (!nc_p_check(p, .TOK_RPAREN) &&
                           !nc_p_check(p, .TOK_EOF)) {
                        AstType *bt = nc_p_parse_type(p)
                        const char *bn = nc_p_expect(
                            p, .TOK_IDENT, "binding variable name")->text
                        if (pat.bind_count == bcap) {
                            usize nc = bcap ? bcap * 2 : 4
                            AstType **nt = (AstType **)nc_arena_alloc(
                                p->arena, nc * sizeof(AstType *))
                            const char **nn = (const char **)nc_arena_alloc(
                                p->arena, nc * sizeof(const char *))
                            if (pat.bind_count > 0) {
                                memcpy(nt, pat.bind_types,
                                       pat.bind_count * sizeof(AstType *))
                                memcpy(nn, pat.bind_names,
                                       pat.bind_count * sizeof(const char *))
                            }
                            pat.bind_types = nt
                            pat.bind_names = nn
                            bcap = nc
                        }
                        pat.bind_types[pat.bind_count] = bt
                        pat.bind_names[pat.bind_count] = bn
                        pat.bind_count += 1
                        if (!nc_p_match(p, .TOK_COMMA)) break
                    }
                    if (pat.bind_count > 0) {
                        pat.bind_type = pat.bind_types[0]
                        pat.bind_name = pat.bind_names[0]
                    }
                    nc_p_expect(p, .TOK_RPAREN, "')'")
                } else {
                    AstExpr *lo = nc_p_parse_expr(p, 12)
                    if (nc_p_check(p, .TOK_DOTDOTLT) ||
                        nc_p_check(p, .TOK_ELLIPSIS)) {
                        pat.is_range = true
                        pat.is_inclusive =
                            (nc_p_advance(p)->kind == .TOK_ELLIPSIS)
                        pat.lo = lo
                        pat.hi = nc_p_parse_expr(p, 12)
                    } else {
                        pat.lo = lo
                    }
                }
                if (pc == pcap) {
                    usize nc = pcap ? pcap * 2 : 4
                    SwitchArmPat *np = (SwitchArmPat *)nc_arena_alloc(
                        p->arena, nc * sizeof(SwitchArmPat))
                    if (pc > 0) memcpy(np, pats, pc * sizeof(SwitchArmPat))
                    pats = np
                    pcap = nc
                }
                pats[pc] = pat
                pc += 1
                if (!nc_p_match(p, .TOK_PIPE)) {
                    break
                }
            }
            arm.pats = pats
            arm.pat_count = pc
            if (nc_p_match(p, .TOK_KW_IF)) {
                arm.guard_expr = nc_p_parse_expr(p, 0)
            }
        }

        nc_p_expect(p, .TOK_FATARROW, "'=>' in switch arm")
        nc_p_skip_nl(p)
        if (is_expr && !nc_p_check(p, .TOK_LBRACE) &&
            !nc_p_check(p, .TOK_KW_RETURN) && !nc_p_check(p, .TOK_KW_FAIL) &&
            !nc_p_check(p, .TOK_KW_BREAK) &&
            !nc_p_check(p, .TOK_KW_CONTINUE)) {
            arm.body_expr = nc_p_parse_assign_expr(p)
        } else {
            arm.body_stmt = nc_p_parse_stmt(p)
        }

        if (count == cap) {
            usize nc = cap ? cap * 2 : 8
            SwitchArm *na = (SwitchArm *)nc_arena_alloc(
                p->arena, nc * sizeof(SwitchArm))
            if (count > 0) memcpy(na, arms, count * sizeof(SwitchArm))
            arms = na
            cap = nc
        }
        arms[count] = arm
        count += 1
        nc_p_match(p, .TOK_COMMA)
        nc_p_skip_nl(p)
    }

    nc_p_expect(p, .TOK_RBRACE, "'}'")
    *out_count = count
    return arms
}

static bool nc_is_pattern_switch(const Parser *p) {
    usize i = 0
    i32 depth = 0
    while (nc_p_peek(p, i)->kind != .TOK_EOF) {
        TokenKind k = nc_p_peek(p, i)->kind
        if (k == .TOK_LBRACE) depth += 1
        else if (k == .TOK_RBRACE) {
            depth -= 1
            if (depth == 0) return false
        } else if (depth == 1) {
            if (k == .TOK_KW_CASE) return false
            if (k == .TOK_FATARROW) return true
        }
        i += 1
    }
    return false
}

static AstStmt *nc_parse_switch_stmt(Parser *p, SourceLoc loc) {
    nc_p_expect(p, .TOK_LPAREN, "'(' after switch")
    AstExpr *scrut = nc_p_parse_expr(p, 0)
    nc_p_expect(p, .TOK_RPAREN, "')'")
    nc_p_skip_nl(p)

    if (nc_is_pattern_switch(p)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_SWITCH_PAT, loc)
        s->expr = scrut
        s->arms = nc_p_parse_switch_arms(p, false, &s->arm_count)
        return s
    }

    AstStmt *s = nc_p_alloc_stmt(p, .ST_SWITCH_C, loc)
    s->expr = scrut
    nc_p_expect(p, .TOK_LBRACE, "'{'")
    CaseItem *cases = nil
    usize cc = 0
    usize ccap = 0
    nc_p_skip_nl(p)

    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        CaseItem ci
        memset(&ci, 0, sizeof(ci))
        if (nc_p_match(p, .TOK_KW_DEFAULT)) {
            ci.is_default = true
            nc_p_expect(p, .TOK_COLON, "':'")
        } else {
            nc_p_expect(p, .TOK_KW_CASE, "'case' or 'default'")
            ci.val = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_COLON, "':'")
        }
        usize scap = 0
        nc_p_skip_nl(p)
        while (!nc_p_check(p, .TOK_KW_CASE) &&
               !nc_p_check(p, .TOK_KW_DEFAULT) &&
               !nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
            AstStmt *st = nc_p_parse_stmt(p)
            nc_push_stmt(p, &ci.stmts, &ci.stmt_count, &scap, st)
            nc_p_skip_nl(p)
        }
        if (cc == ccap) {
            usize nc = ccap ? ccap * 2 : 8
            CaseItem *ncases = (CaseItem *)nc_arena_alloc(
                p->arena, nc * sizeof(CaseItem))
            if (cc > 0) memcpy(ncases, cases, cc * sizeof(CaseItem))
            cases = ncases
            ccap = nc
        }
        cases[cc] = ci
        cc += 1
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    s->cases = cases
    s->case_count = cc
    return s
}

AstStmt *nc_p_parse_var_stmt(Parser *p, bool is_static, bool is_const_hint) {
    SourceLoc loc = nc_p_cur(p)->loc
    AstType *ty = nc_p_parse_type(p)
    if (is_const_hint) {
        ty->is_const = true
    }
    const Token *nm = nc_p_expect_name(p, "variable name")
    const char *vname = nm->text
    ty = nc_p_parse_type_suffixes(p, ty, &vname)

    AstStmt *s = nc_p_alloc_stmt(p, .ST_VAR, loc)
    s->var_type = ty
    s->name = vname
    s->is_static = is_static
    s->is_const = ty->is_const

    if (nc_p_match(p, .TOK_EQ)) {
        if (nc_p_match(p, .TOK_KW_UNINIT)) {
            s->is_uninit = true
        } else {
            s->init_expr = nc_p_parse_assign_expr(p)
        }
    }
    nc_p_expect_term(p)
    return s
}

static bool nc_is_for_in(const Parser *p) {
    usize i = 0
    i32 depth = 0
    while (nc_p_peek(p, i)->kind != .TOK_EOF) {
        TokenKind k = nc_p_peek(p, i)->kind
        if (k == .TOK_LPAREN) depth += 1
        else if (k == .TOK_RPAREN) {
            if (depth == 0) return false
            depth -= 1
        } else if (depth == 0) {
            if (k == .TOK_SEMI) return false
            if (k == .TOK_KW_IN) return true
        }
        i += 1
    }
    return false
}

static AstStmt *nc_parse_for_stmt(Parser *p, SourceLoc loc,
                                  const char *label) {
    nc_p_expect(p, .TOK_LPAREN, "'(' after for")
    bool prev_bi = p->allow_brace_init
    p->allow_brace_init = false

    if (nc_is_for_in(p)) {
        AstType *t1 = nc_p_parse_type(p)
        const char *n1 = nc_p_expect(p, .TOK_IDENT, "loop variable")->text
        AstType *t2 = nil
        const char *n2 = nil
        if (nc_p_match(p, .TOK_COMMA)) {
            t2 = nc_p_parse_type(p)
            n2 = nc_p_expect(p, .TOK_IDENT, "loop value variable")->text
        }
        nc_p_expect(p, .TOK_KW_IN, "'in'")
        AstExpr *first = nc_p_parse_expr(p, 0)
        if (t2 == nil &&
            (nc_p_check(p, .TOK_DOTDOTLT) || nc_p_check(p, .TOK_ELLIPSIS))) {
            bool inc = (nc_p_advance(p)->kind == .TOK_ELLIPSIS)
            AstExpr *hi = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            p->allow_brace_init = prev_bi
            nc_p_skip_nl(p)
            AstStmt *s = nc_p_alloc_stmt(p, .ST_FOR_RANGE, loc)
            s->var_type = t1
            s->name = n1
            s->init_expr = first
            s->cond_expr = hi
            s->is_inclusive = inc
            s->msg = label
            s->then_stmt = nc_p_parse_stmt(p)
            return s
        }
        nc_p_expect(p, .TOK_RPAREN, "')'")
        p->allow_brace_init = prev_bi
        nc_p_skip_nl(p)
        AstStmt *s = nc_p_alloc_stmt(p, .ST_FOR_SLICE, loc)
        s->var_type = t1
        s->name = n1
        s->var_type2 = t2
        s->name2 = n2
        s->expr = first
        s->msg = label
        s->then_stmt = nc_p_parse_stmt(p)
        return s
    }

    AstStmt *s = nc_p_alloc_stmt(p, .ST_FOR_C, loc)
    s->msg = label
    if (!nc_p_check(p, .TOK_SEMI)) {
        if (nc_p_is_type_start(p, 0)) {
            s->init_stmt = nc_p_parse_var_stmt(p, false, false)
        } else {
            s->init_expr = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_SEMI, "';'")
        }
    } else {
        nc_p_advance(p)
    }
    if (!nc_p_check(p, .TOK_SEMI)) {
        s->cond_expr = nc_p_parse_expr(p, 0)
    }
    nc_p_expect(p, .TOK_SEMI, "';'")
    if (!nc_p_check(p, .TOK_RPAREN)) {
        s->step_expr = nc_p_parse_expr(p, 0)
    }
    nc_p_expect(p, .TOK_RPAREN, "')'")
    p->allow_brace_init = prev_bi
    nc_p_skip_nl(p)
    s->then_stmt = nc_p_parse_stmt(p)
    return s
}

AstStmt *nc_p_parse_block(Parser *p) {
    SourceLoc loc = nc_p_expect(p, .TOK_LBRACE, "'{'")->loc
    AstStmt *b = nc_p_alloc_stmt(p, .ST_BLOCK, loc)
    usize cap = 0
    nc_p_skip_nl(p)
    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        usize before = p->pos
        AstStmt *st = nc_p_parse_stmt(p)
        nc_push_stmt(p, &b->stmts, &b->stmt_count, &cap, st)
        if (p->pos == before && !nc_p_check(p, .TOK_EOF)) nc_p_advance(p)
        nc_p_skip_nl(p)
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    return b
}

AstStmt *nc_p_parse_stmt(Parser *p) {
    nc_p_skip_nl(p)
    const Token *t = nc_p_cur(p)
    SourceLoc loc = t->loc

    if (nc_p_match(p, .TOK_SEMI)) {
        return nc_p_alloc_stmt(p, .ST_EMPTY, loc)
    }
    if (t->kind == .TOK_PREPROC) {
        nc_p_advance(p)
        AstStmt *s = nc_p_alloc_stmt(p, .ST_PREPROC, loc)
        s->msg = t->text
        return s
    }
    if (t->kind == .TOK_LBRACE) {
        return nc_p_parse_block(p)
    }
    if (t->kind == .TOK_IDENT && nc_p_peek(p, 1)->kind == .TOK_COLON) {
        const char *lbl = nc_p_advance(p)->text
        nc_p_advance(p)
        nc_p_skip_nl(p)
        if (nc_p_match(p, .TOK_KW_FOR)) {
            return nc_parse_for_stmt(p, loc, lbl)
        }
        AstStmt *s = nc_p_alloc_stmt(p, .ST_LABEL, loc)
        s->name = lbl
        s->then_stmt = nc_p_parse_stmt(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_IF)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_IF, loc)
        nc_p_expect(p, .TOK_LPAREN, "'('")
        bool prev_bi = p->allow_brace_init
        p->allow_brace_init = false
        s->expr = nc_p_parse_expr(p, 0)
        p->allow_brace_init = prev_bi
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_skip_nl(p)
        s->then_stmt = nc_p_parse_stmt(p)
        nc_p_skip_nl(p)
        if (nc_p_match(p, .TOK_KW_ELSE)) {
            nc_p_skip_nl(p)
            s->else_stmt = nc_p_parse_stmt(p)
        }
        return s
    }
    if (nc_p_check(p, .TOK_KW_GUARD) &&
        nc_p_peek(p, 1)->kind == .TOK_LPAREN) {
        nc_p_advance(p)
        AstStmt *s = nc_p_alloc_stmt(p, .ST_GUARD, loc)
        nc_p_expect(p, .TOK_LPAREN, "'('")
        bool prev_bi = p->allow_brace_init
        p->allow_brace_init = false
        s->expr = nc_p_parse_expr(p, 0)
        p->allow_brace_init = prev_bi
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_skip_nl(p)
        nc_p_expect(p, .TOK_KW_ELSE, "'else' after guard")
        nc_p_skip_nl(p)
        s->else_stmt = nc_p_parse_block(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_DEFER)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_DEFER, loc)
        nc_p_skip_nl(p)
        s->then_stmt = nc_p_parse_stmt(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_WHILE)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_WHILE, loc)
        nc_p_expect(p, .TOK_LPAREN, "'('")
        bool prev_bi = p->allow_brace_init
        p->allow_brace_init = false
        s->expr = nc_p_parse_expr(p, 0)
        p->allow_brace_init = prev_bi
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_skip_nl(p)
        s->then_stmt = nc_p_parse_stmt(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_DO)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_DO_WHILE, loc)
        nc_p_skip_nl(p)
        s->then_stmt = nc_p_parse_stmt(p)
        nc_p_skip_nl(p)
        nc_p_expect(p, .TOK_KW_WHILE, "'while'")
        nc_p_expect(p, .TOK_LPAREN, "'('")
        s->expr = nc_p_parse_expr(p, 0)
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_FOR)) {
        return nc_parse_for_stmt(p, loc, nil)
    }
    if (nc_p_match(p, .TOK_KW_SWITCH)) {
        return nc_parse_switch_stmt(p, loc)
    }
    if (nc_p_match(p, .TOK_KW_RETURN)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_RETURN, loc)
        if (!nc_p_at_term(p)) {
            s->expr = nc_p_parse_expr(p, 0)
        }
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_FAIL)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_FAIL, loc)
        s->expr = nc_p_parse_expr(p, 0)
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_BREAK)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_BREAK, loc)
        if (nc_p_check(p, .TOK_IDENT)) s->name = nc_p_advance(p)->text
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_CONTINUE)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_CONTINUE, loc)
        if (nc_p_check(p, .TOK_IDENT)) s->name = nc_p_advance(p)->text
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_GOTO)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_GOTO, loc)
        s->name = nc_p_expect(p, .TOK_IDENT, "label name")->text
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_STATIC_ASSERT) ||
        nc_p_match(p, .TOK_KW_STATIC_ASSERT_C)) {
        AstStmt *s = nc_p_alloc_stmt(p, .ST_STATIC_ASSERT, loc)
        nc_p_expect(p, .TOK_LPAREN, "'('")
        s->expr = nc_p_parse_expr(p, 0)
        if (nc_p_match(p, .TOK_COMMA)) {
            s->msg = nc_p_expect(p, .TOK_STRING, "message string")->text
        }
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_expect_term(p)
        return s
    }
    if (nc_p_match(p, .TOK_KW_STATIC)) {
        return nc_p_parse_var_stmt(p, true, false)
    }
    if (nc_p_is_type_start(p, 0)) {
        return nc_p_parse_var_stmt(p, false, false)
    }

    AstStmt *s = nc_p_alloc_stmt(p, .ST_EXPR, loc)
    s->expr = nc_p_parse_expr(p, 0)
    nc_p_expect_term(p)
    return s
}
