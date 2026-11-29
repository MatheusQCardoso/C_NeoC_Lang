/* NeoC self-hosted declaration item parsers */

include "parser"

const char **nc_p_parse_type_param_list(Parser *p, usize *out_count) {
    *out_count = 0
    if (!nc_p_match(p, .TOK_LT)) return nil
    const char **tps = nil
    usize tc = 0
    usize tcap = 0
    if (!nc_p_check(p, .TOK_GT)) {
        for (;;) {
            const char *nm = nc_p_expect(p, .TOK_IDENT,
                                         "type parameter")->text
            if (tc == tcap) {
                usize nc = tcap ? tcap * 2 : 4
                const char **nt = (const char **)nc_arena_alloc(
                    p->arena, nc * sizeof(const char *))
                if (tc > 0) memcpy(nt, tps, tc * sizeof(const char *))
                tps = nt
                tcap = nc
            }
            tps[tc] = nm
            tc += 1
            if (!nc_p_match(p, .TOK_COMMA)) break
        }
    }
    nc_p_expect(p, .TOK_GT, "'>'")
    *out_count = tc
    return tps
}

AstDecl *nc_p_parse_struct_or_union(Parser *p, SourceLoc loc,
                                    bool is_union, bool is_packed,
                                    AstExpr *align_expr) {
    DeclKind dk = is_union ? .DK_UNION : .DK_STRUCT
    AstDecl *d = nc_p_alloc_decl(p, dk, loc)
    d->is_packed = is_packed
    d->align_expr = align_expr
    const Token *nm = nc_p_expect(p, .TOK_IDENT, "struct/union name")
    d->name = nm->text
    nc_p_register_type(p, d->name)

    usize saved_tn = p->type_names.count
    d->type_params = nc_p_parse_type_param_list(p, &d->type_param_count)
    for (usize i = 0; i < d->type_param_count; ++i) {
        nc_p_register_type(p, d->type_params[i])
    }

    nc_p_skip_nl(p)
    if (!nc_p_check(p, .TOK_LBRACE)) {
        d->is_opaque = true
        p->type_names.count = saved_tn
        nc_p_match(p, .TOK_SEMI)
        return d
    }

    nc_p_advance(p)
    Field *fields = nil
    usize fc = 0
    usize fcap = 0
    nc_p_skip_nl(p)
    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        usize before = p->pos
        Field f
        memset(&f, 0, sizeof(f))
        f.loc = nc_p_cur(p)->loc
        if (nc_p_match(p, .TOK_KW_ALIGNAS) ||
            nc_p_match(p, .TOK_KW_ALIGNAS_C)) {
            nc_p_expect(p, .TOK_LPAREN, "'('")
            if (nc_p_is_type_start(p, 0)) {
                f.align_type = nc_p_parse_type(p)
            } else {
                f.align_expr = nc_p_parse_expr(p, 0)
            }
            nc_p_expect(p, .TOK_RPAREN, "')'")
        }
        f.ty = nc_p_parse_type(p)
        f.name = nc_p_expect(p, .TOK_IDENT, "field name")->text
        f.ty = nc_p_parse_type_suffixes(p, f.ty, &f.name)
        if (nc_p_match(p, .TOK_COLON)) {
            f.bit_width = nc_p_parse_expr(p, 0)
        } else if (nc_p_match(p, .TOK_EQ)) {
            f.def_val = nc_p_parse_assign_expr(p)
        }
        nc_p_expect_term(p)
        if (p->pos == before) nc_p_advance(p)
        nc_p_skip_nl(p)

        if (fc == fcap) {
            usize nc = fcap ? fcap * 2 : 8
            Field *nf = (Field *)nc_arena_alloc(p->arena, nc * sizeof(Field))
            if (fc > 0) memcpy(nf, fields, fc * sizeof(Field))
            fields = nf
            fcap = nc
        }
        fields[fc] = f
        fc += 1
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    p->type_names.count = saved_tn
    nc_p_match(p, .TOK_SEMI)
    d->fields = fields
    d->field_count = fc
    return d
}

AstDecl *nc_p_parse_tagged_union(Parser *p, SourceLoc loc) {
    AstDecl *d = nc_p_alloc_decl(p, .DK_TAGGED_UNION, loc)
    d->name = nc_p_expect(p, .TOK_IDENT, "tagged union name")->text
    nc_p_register_type(p, d->name)
    nc_p_skip_nl(p)
    nc_p_expect(p, .TOK_LBRACE, "'{'")

    EnumItem *items = nil
    usize ic = 0
    usize icap = 0
    nc_p_skip_nl(p)
    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        EnumItem it
        memset(&it, 0, sizeof(it))
        it.loc = nc_p_cur(p)->loc
        it.name = nc_p_expect(p, .TOK_IDENT, "variant name")->text
        if (nc_p_match(p, .TOK_LPAREN)) {
            nc_p_parse_tu_payload(p, &it)
        }
        if (ic == icap) {
            usize nc = icap ? icap * 2 : 8
            EnumItem *ni = (EnumItem *)nc_arena_alloc(
                p->arena, nc * sizeof(EnumItem))
            if (ic > 0) memcpy(ni, items, ic * sizeof(EnumItem))
            items = ni
            icap = nc
        }
        items[ic] = it
        ic += 1
        nc_p_skip_nl(p)
        if (!nc_p_match(p, .TOK_COMMA)) break
        nc_p_skip_nl(p)
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    nc_p_match(p, .TOK_SEMI)
    d->items = items
    d->item_count = ic
    return d
}

AstDecl *nc_p_parse_enum(Parser *p, SourceLoc loc) {
    AstDecl *d = nc_p_alloc_decl(p, .DK_ENUM, loc)
    d->name = nc_p_expect(p, .TOK_IDENT, "enum name")->text
    nc_p_register_type(p, d->name)
    if (nc_p_match(p, .TOK_COLON)) {
        d->ty = nc_p_parse_type(p)
        if (d->ty != nil && d->ty->kind == .TY_ERROR) {
            d->kind = .DK_ERROR
            d->ty = nil
        }
    }
    nc_p_skip_nl(p)
    nc_p_expect(p, .TOK_LBRACE, "'{'")

    EnumItem *items = nil
    usize ic = 0
    usize icap = 0
    nc_p_skip_nl(p)
    while (!nc_p_check(p, .TOK_RBRACE) && !nc_p_check(p, .TOK_EOF)) {
        EnumItem it
        memset(&it, 0, sizeof(it))
        it.loc = nc_p_cur(p)->loc
        it.name = nc_p_expect(p, .TOK_IDENT, "variant name")->text
        if (nc_p_match(p, .TOK_EQ)) {
            if (d->kind == .DK_ERROR) {
                nc_diag_error(
                    p->diag, it.loc,
                    "error enum variant cannot have an explicit value")
            }
            it.val = nc_p_parse_assign_expr(p)
        }
        if (ic == icap) {
            usize nc = icap ? icap * 2 : 8
            EnumItem *ni = (EnumItem *)nc_arena_alloc(
                p->arena, nc * sizeof(EnumItem))
            if (ic > 0) memcpy(ni, items, ic * sizeof(EnumItem))
            items = ni
            icap = nc
        }
        items[ic] = it
        ic += 1
        nc_p_skip_nl(p)
        if (!nc_p_match(p, .TOK_COMMA)) {
            break
        }
        nc_p_skip_nl(p)
    }
    nc_p_expect(p, .TOK_RBRACE, "'}'")
    nc_p_match(p, .TOK_SEMI)
    d->items = items
    d->item_count = ic
    return d
}

AstDecl *nc_p_parse_typedef(Parser *p, SourceLoc loc) {
    AstDecl *d = nc_p_alloc_decl(p, .DK_TYPEDEF, loc)
    AstType *ty = nc_p_parse_type(p)
    if (nc_p_check(p, .TOK_LPAREN) && nc_p_peek(p, 1)->kind == .TOK_STAR) {
        nc_p_advance(p)
        nc_p_advance(p)
        const char *nm = nc_p_expect(p, .TOK_IDENT, "typedef name")->text
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_expect(p, .TOK_LPAREN, "'('")
        AstType *fnty = nc_p_alloc_type(p, .TY_FN, loc)
        fnty->base = ty
        AstType **ps = nil
        usize pc = 0
        usize pcap = 0
        if (!nc_p_check(p, .TOK_RPAREN)) {
            for (;;) {
                AstType *pt = nc_p_parse_type(p)
                if (nc_p_check(p, .TOK_IDENT)) nc_p_advance(p)
                if (pc == pcap) {
                    usize nc = pcap ? pcap * 2 : 4
                    AstType **np = (AstType **)nc_arena_alloc(
                        p->arena, nc * sizeof(AstType *))
                    if (pc > 0) memcpy(np, ps, pc * sizeof(AstType *))
                    ps = np
                    pcap = nc
                }
                ps[pc] = pt
                pc += 1
                if (!nc_p_match(p, .TOK_COMMA)) break
            }
        }
        nc_p_expect(p, .TOK_RPAREN, "')'")
        fnty->params = ps
        fnty->param_count = pc
        d->ty = fnty
        d->name = nm
    } else {
        d->name = nc_p_expect(p, .TOK_IDENT, "typedef name")->text
        d->ty = nc_p_parse_type_suffixes(p, ty, &d->name)
    }
    nc_p_register_type(p, d->name)
    nc_p_expect_term(p)
    return d
}

Param *nc_p_parse_params(Parser *p, usize *out_count, bool *out_c_varargs) {
    nc_p_expect(p, .TOK_LPAREN, "'('")
    Param *ps = nil
    usize pc = 0
    usize pcap = 0
    *out_c_varargs = false

    if (!nc_p_check(p, .TOK_RPAREN)) {
        if (nc_p_check(p, .TOK_KW_VOID) &&
            nc_p_peek(p, 1)->kind == .TOK_RPAREN) {
            nc_p_advance(p)
        } else {
            for (;;) {
                if (nc_p_match(p, .TOK_ELLIPSIS)) {
                    *out_c_varargs = true
                    break
                }
                Param pr
                memset(&pr, 0, sizeof(pr))
                pr.loc = nc_p_cur(p)->loc
                pr.ty = nc_p_parse_type(p)
                if (nc_p_match(p, .TOK_ELLIPSIS)) {
                    pr.is_variadic = true
                }
                if (nc_p_check(p, .TOK_IDENT)) {
                    pr.name = nc_p_advance(p)->text
                    pr.ty = nc_p_parse_type_suffixes(p, pr.ty, &pr.name)
                }
                if (nc_p_match(p, .TOK_EQ)) {
                    pr.def_val = nc_p_parse_assign_expr(p)
                }
                if (pc == pcap) {
                    usize nc = pcap ? pcap * 2 : 4
                    Param *np = (Param *)nc_arena_alloc(
                        p->arena, nc * sizeof(Param))
                    if (pc > 0) memcpy(np, ps, pc * sizeof(Param))
                    ps = np
                    pcap = nc
                }
                ps[pc] = pr
                pc += 1
                if (!nc_p_match(p, .TOK_COMMA)) {
                    break
                }
            }
        }
    }
    nc_p_expect(p, .TOK_RPAREN, "')'")
    *out_count = pc
    return ps
}
