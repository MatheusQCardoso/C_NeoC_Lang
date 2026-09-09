/* NeoC self-hosted extended expression parser */

include "parser"

AstExpr *nc_p_parse_interp(Parser *p, bool is_wide) {
    const Token *start = nc_p_advance(p)
    AstExpr *e = nc_p_alloc_expr(p, .EX_INTERP, start->loc)
    e->is_wide = is_wide

    InterpPart *parts = nil
    usize count = 0
    usize cap = 0
    TokenKind mid_k = is_wide ? .TOK_WINTERP_MID : .TOK_INTERP_MID
    TokenKind end_k = is_wide ? .TOK_WINTERP_END : .TOK_INTERP_END

    const char *cur_txt = start->text
    usize cur_len = start->len
    for (;;) {
        AstExpr *sub = nc_p_parse_expr(p, 0)
        if (count == cap) {
            usize nc = cap ? cap * 2 : 4
            InterpPart *np = (InterpPart *)nc_arena_alloc(
                p->arena, nc * sizeof(InterpPart))
            if (count > 0) {
                memcpy(np, parts, count * sizeof(InterpPart))
            }
            parts = np
            cap = nc
        }
        parts[count].text = cur_txt
        parts[count].text_len = cur_len
        parts[count].expr = sub
        count += 1

        if (nc_p_check(p, mid_k)) {
            const Token *m = nc_p_advance(p)
            cur_txt = m->text
            cur_len = m->len
            continue
        }
        const Token *end = nc_p_expect(p, end_k,
                                       "closing quote in interpolation")
        if (count == cap) {
            usize nc = cap ? cap * 2 : 4
            InterpPart *np = (InterpPart *)nc_arena_alloc(
                p->arena, nc * sizeof(InterpPart))
            memcpy(np, parts, count * sizeof(InterpPart))
            parts = np
            cap = nc
        }
        parts[count].text = end->text
        parts[count].text_len = end->len
        parts[count].expr = nil
        count += 1
        break
    }

    e->parts = parts
    e->part_count = count
    return e
}

AstExpr *nc_p_parse_comptime_switch(Parser *p, SourceLoc loc) {
    nc_p_expect(p, .TOK_KW_SWITCH, "'switch' after comptime")
    nc_p_expect(p, .TOK_LPAREN, "'(' after switch")
    AstExpr *e = nc_p_alloc_expr(p, .EX_COMPTIME_SWITCH, loc)
    e->target_type = nc_p_parse_type(p)
    nc_p_expect(p, .TOK_RPAREN, "')'")
    nc_p_skip_nl(p)
    nc_p_expect(p, .TOK_LBRACE, "'{'")

    SwitchArm *arms = nil
    usize ac = 0
    usize acap = 0
    nc_p_skip_nl(p)
    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        SwitchArm arm
        memset(&arm, 0, sizeof(arm))
        if (nc_p_match(p, .TOK_KW_DEFAULT)) {
            arm.is_default = true
        } else {
            SwitchArmPat *pts = nil
            usize pc = 0
            usize pcap = 0
            for (;;) {
                SwitchArmPat pt
                memset(&pt, 0, sizeof(pt))
                pt.pat_type = nc_p_parse_type(p)
                if (pc == pcap) {
                    usize nc = pcap ? pcap * 2 : 4
                    SwitchArmPat *np = (SwitchArmPat *)nc_arena_alloc(
                        p->arena, nc * sizeof(SwitchArmPat))
                    if (pc > 0) {
                        memcpy(np, pts, pc * sizeof(SwitchArmPat))
                    }
                    pts = np
                    pcap = nc
                }
                pts[pc] = pt
                pc += 1
                if (!nc_p_match(p, .TOK_PIPE)) break
            }
            arm.pats = pts
            arm.pat_count = pc
        }
        nc_p_expect(p, .TOK_FATARROW, "'=>' in comptime switch arm")
        nc_p_skip_nl(p)
        arm.body_expr = nc_p_parse_assign_expr(p)
        if (ac == acap) {
            usize nc = acap ? acap * 2 : 4
            SwitchArm *na = (SwitchArm *)nc_arena_alloc(
                p->arena, nc * sizeof(SwitchArm))
            if (ac > 0) memcpy(na, arms, ac * sizeof(SwitchArm))
            arms = na
            acap = nc
        }
        arms[ac] = arm
        ac += 1
        nc_p_match(p, .TOK_COMMA)
        nc_p_skip_nl(p)
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    e->arms = arms
    e->arm_count = ac
    return e
}

AstExpr *nc_p_parse_compound_lit(Parser *p, AstType *ty, SourceLoc loc) {
    AstExpr *e = nc_p_alloc_expr(p, .EX_COMPOUND, loc)
    e->target_type = ty
    nc_p_expect(p, .TOK_LBRACE, "'{'")

    InitItem *items = nil
    usize count = 0
    usize cap = 0
    nc_p_skip_nl(p)
    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        InitItem it
        memset(&it, 0, sizeof(it))
        if (nc_p_check(p, .TOK_DOT) &&
            nc_p_peek(p, 1)->kind == .TOK_IDENT &&
            nc_p_peek(p, 2)->kind == .TOK_EQ) {
            nc_p_advance(p)
            it.is_designator_field = true
            it.field_name = nc_p_advance(p)->text
            nc_p_advance(p)
            it.value = nc_p_parse_assign_expr(p)
        } else if (nc_p_check(p, .TOK_LBRACKET)) {
            nc_p_advance(p)
            it.is_designator_index = true
            it.index_expr = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RBRACKET, "']'")
            nc_p_expect(p, .TOK_EQ, "'='")
            it.value = nc_p_parse_assign_expr(p)
        } else {
            AstExpr *first = nc_p_parse_assign_expr(p)
            if (nc_p_match(p, .TOK_COLON)) {
                e->kind = .EX_MAP_LIT
                it.index_expr = first
                it.value = nc_p_parse_assign_expr(p)
            } else {
                it.value = first
            }
        }

        if (count == cap) {
            usize nc = cap ? cap * 2 : 8
            InitItem *ni = (InitItem *)nc_arena_alloc(
                p->arena, nc * sizeof(InitItem))
            if (count > 0) {
                memcpy(ni, items, count * sizeof(InitItem))
            }
            items = ni
            cap = nc
        }
        items[count] = it
        count += 1
        nc_p_skip_nl(p)
        if (!nc_p_match(p, .TOK_COMMA)) {
            break
        }
        nc_p_skip_nl(p)
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    e->inits = items
    e->init_count = count
    return e
}

AstExpr *nc_p_parse_switch_expr(Parser *p, SourceLoc loc) {
    AstExpr *e = nc_p_alloc_expr(p, .EX_SWITCH, loc)
    nc_p_expect(p, .TOK_LPAREN, "'(' after switch")
    e->a = nc_p_parse_expr(p, 0)
    nc_p_expect(p, .TOK_RPAREN, "')'")
    nc_p_skip_nl(p)
    e->arms = nc_p_parse_switch_arms(p, true, &e->arm_count)
    return e
}

void nc_p_concat_str_lits(Parser *p, TokenKind kind, const Token *first,
                          const char **out_text, u32 *out_len) {
    if (!nc_p_check(p, kind)) {
        *out_text = first->text
        *out_len = first->len
        return
    }
    StrBuf sb
    nc_sb_init(&sb)
    nc_sb_append_n(&sb, first->text, first->len)
    while (nc_p_check(p, kind)) {
        const Token *nt = nc_p_advance(p)
        nc_sb_append_n(&sb, nt->text, nt->len)
    }
    *out_text = nc_arena_strdup(p->arena, nc_sb_cstr(&sb), sb.len)
    *out_len = (u32)sb.len
    nc_sb_free(&sb)
}
