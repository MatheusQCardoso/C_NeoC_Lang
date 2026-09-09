#include "parser/parser.h"

#include <string.h>

AstExpr *p_parse_interp(Parser *p, bool is_wide)
{
    const Token *start = p_advance(p);
    AstExpr *e = p_alloc_expr(p, EX_INTERP, start->loc);
    e->is_wide = is_wide;

    InterpPart *parts = NULL;
    size_t count = 0u, cap = 0u;
    TokenKind mid_k = is_wide ? TOK_WINTERP_MID : TOK_INTERP_MID;
    TokenKind end_k = is_wide ? TOK_WINTERP_END : TOK_INTERP_END;

    const char *cur_txt = start->text;
    size_t cur_len = start->len;
    for (;;) {
        AstExpr *sub = p_parse_expr(p, 0);
        if (count == cap) {
            size_t nc = cap ? cap * 2u : 4u;
            InterpPart *np = (InterpPart *)arena_alloc(
                p->arena, nc * sizeof(InterpPart));
            if (count > 0u) {
                memcpy(np, parts, count * sizeof(InterpPart));
            }
            parts = np;
            cap = nc;
        }
        parts[count].text = cur_txt;
        parts[count].text_len = cur_len;
        parts[count].expr = sub;
        count++;

        if (p_check(p, mid_k)) {
            const Token *m = p_advance(p);
            cur_txt = m->text;
            cur_len = m->len;
            continue;
        }
        const Token *end = p_expect(p, end_k, "closing quote in interpolation");
        if (count == cap) {
            size_t nc = cap ? cap * 2u : 4u;
            InterpPart *np = (InterpPart *)arena_alloc(
                p->arena, nc * sizeof(InterpPart));
            memcpy(np, parts, count * sizeof(InterpPart));
            parts = np;
            cap = nc;
        }
        parts[count].text = end->text;
        parts[count].text_len = end->len;
        parts[count].expr = NULL;
        count++;
        break;
    }

    e->parts = parts;
    e->part_count = count;
    return e;
}

AstExpr *p_parse_comptime_switch(Parser *p, SourceLoc loc)
{
    p_expect(p, TOK_KW_SWITCH, "'switch' after comptime");
    p_expect(p, TOK_LPAREN, "'(' after switch");
    AstExpr *e = p_alloc_expr(p, EX_COMPTIME_SWITCH, loc);
    e->target_type = p_parse_type(p);
    p_expect(p, TOK_RPAREN, "')'");
    p_skip_nl(p);
    p_expect(p, TOK_LBRACE, "'{'");

    SwitchArm *arms = NULL;
    size_t ac = 0u, acap = 0u;
    p_skip_nl(p);
    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        SwitchArm arm;
        memset(&arm, 0, sizeof(arm));
        if (p_match(p, TOK_KW_DEFAULT)) {
            arm.is_default = true;
        } else {
            SwitchArmPat *pts = NULL;
            size_t pc = 0u, pcap = 0u;
            for (;;) {
                SwitchArmPat pt;
                memset(&pt, 0, sizeof(pt));
                pt.pat_type = p_parse_type(p);
                if (pc == pcap) {
                    size_t nc = pcap ? pcap * 2u : 4u;
                    SwitchArmPat *np = (SwitchArmPat *)arena_alloc(
                        p->arena, nc * sizeof(SwitchArmPat));
                    if (pc > 0u) {
                        memcpy(np, pts, pc * sizeof(SwitchArmPat));
                    }
                    pts = np; pcap = nc;
                }
                pts[pc++] = pt;
                if (!p_match(p, TOK_PIPE)) break;
            }
            arm.pats = pts;
            arm.pat_count = pc;
        }
        p_expect(p, TOK_FATARROW, "'=>' in comptime switch arm");
        p_skip_nl(p);
        arm.body_expr = p_parse_assign_expr(p);
        if (ac == acap) {
            size_t nc = acap ? acap * 2u : 4u;
            SwitchArm *na = (SwitchArm *)arena_alloc(
                p->arena, nc * sizeof(SwitchArm));
            if (ac > 0u) memcpy(na, arms, ac * sizeof(SwitchArm));
            arms = na; acap = nc;
        }
        arms[ac++] = arm;
        p_match(p, TOK_COMMA);
        p_skip_nl(p);
    }
    p_expect(p, TOK_RBRACE, "'}'");
    e->arms = arms;
    e->arm_count = ac;
    return e;
}

void p_concat_str_lits(Parser *p, TokenKind kind, const Token *first,
                       const char **out_text, size_t *out_len)
{
    if (!p_check(p, kind)) {
        *out_text = first->text;
        *out_len = first->len;
        return;
    }
    StrBuf sb;
    sb_init(&sb);
    sb_append_n(&sb, first->text, first->len);
    while (p_check(p, kind)) {
        const Token *nt = p_advance(p);
        sb_append_n(&sb, nt->text, nt->len);
    }
    *out_text = arena_strdup(p->arena, sb_cstr(&sb), sb.len);
    *out_len = sb.len;
    sb_free(&sb);
}
