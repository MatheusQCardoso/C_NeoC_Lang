/* NeoC self-hosted declaration parser & entry point */

include "parser"

static AstDecl *nc_parse_include(Parser *p, SourceLoc loc) {
    AstDecl *d = nc_p_alloc_decl(p, .DK_INCLUDE, loc)
    if (nc_p_check(p, .TOK_STRING)) {
        const Token *t = nc_p_advance(p)
        d->text = t->text
        d->is_angle = false
    } else if (nc_p_match(p, .TOK_LT)) {
        StrBuf sb
        nc_sb_init(&sb)
        while (!nc_p_check(p, .TOK_GT) && !nc_p_check(p, .TOK_EOF) &&
               !nc_p_check(p, .TOK_NEWLINE)) {
            const Token *t = nc_p_advance(p)
            if (t->text != nil) nc_sb_append_n(&sb, t->text, t->len)
            else if (t->kind == .TOK_SLASH) nc_sb_append_c(&sb, '/')
            else if (t->kind == .TOK_DOT) nc_sb_append_c(&sb, '.')
            else if (t->kind == .TOK_COLON) nc_sb_append_c(&sb, ':')
            else if (t->kind == .TOK_MINUS) nc_sb_append_c(&sb, '-')
        }
        nc_p_expect(p, .TOK_GT, "'>' in include")
        d->text = nc_arena_strdup(p->arena, nc_sb_cstr(&sb), sb.len)
        d->is_angle = true
        nc_sb_free(&sb)
        nc_p_match(p, .TOK_SEMI)
        nc_p_match(p, .TOK_NEWLINE)
        return d
    } else {
        nc_diag_error(p->diag, nc_p_cur(p)->loc,
                      "expected \"path\" or <path> after include")
    }
    nc_p_expect_term(p)
    return d
}

static const char **nc_parse_type_param_list(Parser *p, usize *out_count) {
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

static usize nc_push_temp_type_params(Parser *p, usize start_off) {
    usize saved = p->type_names.count
    usize i = start_off
    while (i < p->count) {
        TokenKind k = p->toks[i].kind
        if (k == .TOK_LBRACE || k == .TOK_SEMI || k == .TOK_NEWLINE ||
            k == .TOK_FATARROW || k == .TOK_EQ || k == .TOK_EOF) {
            break
        }
        if (k == .TOK_LT && i + 2 < p->count &&
            p->toks[i + 1].kind == .TOK_IDENT) {
            usize j = i + 1
            bool ok = true
            while (j < p->count) {
                if (p->toks[j].kind != .TOK_IDENT) { ok = false; break }
                j += 1
                if (j < p->count && p->toks[j].kind == .TOK_COMMA) {
                    j += 1
                    continue
                }
                break
            }
            if (ok && j + 1 < p->count && p->toks[j].kind == .TOK_GT &&
                (p->toks[j + 1].kind == .TOK_LPAREN ||
                 p->toks[j + 1].kind == .TOK_DOT)) {
                usize m = i + 1
                while (m < j) {
                    if (p->toks[m].kind == .TOK_IDENT) {
                        nc_p_register_type(p, p->toks[m].text)
                    }
                    m += 1
                }
                break
            }
        }
        i += 1
    }
    return saved
}

static AstDecl *nc_parse_struct_or_union(Parser *p, SourceLoc loc,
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
    d->type_params = nc_parse_type_param_list(p, &d->type_param_count)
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

static AstDecl *nc_parse_tagged_union(Parser *p, SourceLoc loc) {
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
            it.payload_ty = nc_p_parse_type(p)
            nc_p_expect(p, .TOK_RPAREN, "')'")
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

static AstDecl *nc_parse_enum(Parser *p, SourceLoc loc) {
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

static AstDecl *nc_parse_typedef(Parser *p, SourceLoc loc) {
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

static Param *nc_parse_params(Parser *p, usize *out_count,
                              bool *out_c_varargs) {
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

AstDecl *nc_p_parse_decl(Parser *p) {
    nc_p_skip_nl(p)
    const Token *t = nc_p_cur(p)
    SourceLoc loc = t->loc

    if (t->kind == .TOK_PREPROC) {
        nc_p_advance(p)
        AstDecl *d = nc_p_alloc_decl(p, .DK_PREPROC, loc)
        d->text = t->text
        return d
    }
    if (nc_p_match(p, .TOK_KW_INCLUDE)) {
        return nc_parse_include(p, loc)
    }
    if (nc_p_match(p, .TOK_KW_TEST)) {
        AstDecl *d = nc_p_alloc_decl(p, .DK_TEST, loc)
        d->text = nc_p_expect(p, .TOK_STRING, "test name string")->text
        nc_p_skip_nl(p)
        d->body = nc_p_parse_block(p)
        return d
    }
    if (nc_p_match(p, .TOK_KW_STATIC_ASSERT) ||
        nc_p_match(p, .TOK_KW_STATIC_ASSERT_C)) {
        AstDecl *d = nc_p_alloc_decl(p, .DK_STATIC_ASSERT, loc)
        nc_p_expect(p, .TOK_LPAREN, "'('")
        d->init_expr = nc_p_parse_expr(p, 0)
        if (nc_p_match(p, .TOK_COMMA)) {
            d->msg = nc_p_expect(p, .TOK_STRING, "message string")->text
        }
        nc_p_expect(p, .TOK_RPAREN, "')'")
        nc_p_expect_term(p)
        return d
    }

    bool is_static = false
    bool is_extern = false
    bool is_inline = false
    bool is_packed = false
    bool is_comptime = false
    bool is_tls = false
    AstExpr *align_expr = nil
    for (;;) {
        if (nc_p_match(p, .TOK_KW_STATIC)) is_static = true
        else if (nc_p_match(p, .TOK_KW_EXTERN)) is_extern = true
        else if (nc_p_match(p, .TOK_KW_INLINE)) is_inline = true
        else if (nc_p_match(p, .TOK_KW_PACKED)) is_packed = true
        else if (nc_p_match(p, .TOK_KW_COMPTIME)) is_comptime = true
        else if (nc_p_match(p, .TOK_KW_THREAD_LOCAL) ||
                 nc_p_match(p, .TOK_KW_THREAD_LOCAL_C)) {
            is_tls = true
        } else if (nc_p_match(p, .TOK_KW_ALIGNAS) ||
                   nc_p_match(p, .TOK_KW_ALIGNAS_C)) {
            nc_p_expect(p, .TOK_LPAREN, "'('")
            align_expr = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
        } else if (nc_p_match(p, .TOK_KW_NORETURN)) {
            /* accepted qualifier */
        } else {
            break
        }
    }

    if (nc_p_match(p, .TOK_KW_TAGGED)) {
        nc_p_expect(p, .TOK_KW_UNION, "'union' after tagged")
        return nc_parse_tagged_union(p, loc)
    }
    if (nc_p_match(p, .TOK_KW_STRUCT)) {
        return nc_parse_struct_or_union(p, loc, false, is_packed, align_expr)
    }
    if (nc_p_match(p, .TOK_KW_UNION)) {
        return nc_parse_struct_or_union(p, loc, true, is_packed, align_expr)
    }
    if (nc_p_match(p, .TOK_KW_ENUM)) {
        return nc_parse_enum(p, loc)
    }
    if (nc_p_match(p, .TOK_KW_TYPEDEF)) {
        return nc_parse_typedef(p, loc)
    }

    usize saved_tn = nc_push_temp_type_params(p, p->pos)
    AstType *ty = nc_p_parse_type(p)
    const char *first = nil
    if (nc_p_is_prim_owner_kw(nc_p_cur(p)->kind) &&
        nc_p_peek(p, 1)->kind == .TOK_DOT) {
        first = nc_p_advance(p)->text
    } else {
        first = nc_p_expect_name(p, "declaration name")->text
    }
    const char *owner = nil
    const char *name = first
    const char **tparams = nil
    usize tpcount = 0
    if (nc_p_check(p, .TOK_LT)) {
        tparams = nc_parse_type_param_list(p, &tpcount)
    }
    if (nc_p_match(p, .TOK_DOT)) {
        owner = first
        name = nc_p_expect(p, .TOK_IDENT, "method name")->text
        if (tparams == nil && nc_p_check(p, .TOK_LT)) {
            tparams = nc_parse_type_param_list(p, &tpcount)
        }
    }

    if (nc_p_check(p, .TOK_LPAREN)) {
        AstDecl *d = nc_p_alloc_decl(p, .DK_FUNC, loc)
        d->ty = ty
        d->owner_type = owner
        d->name = name
        d->is_static = is_static
        d->is_extern = is_extern
        d->is_inline = is_inline
        d->is_comptime = is_comptime
        d->type_params = tparams
        d->type_param_count = tpcount
        d->params = nc_parse_params(p, &d->param_count, &d->is_c_varargs)
        if (owner != nil && nc_p_match(p, .TOK_KW_CONST)) {
            d->is_method_const = true
        }
        bool had_nl = nc_p_check(p, .TOK_NEWLINE)
        nc_p_skip_nl(p)
        if (nc_p_match(p, .TOK_FATARROW)) {
            AstStmt *ret = nc_p_alloc_stmt(p, .ST_RETURN, nc_p_cur(p)->loc)
            ret->expr = nc_p_parse_assign_expr(p)
            nc_p_expect_term(p)
            AstStmt *blk = nc_p_alloc_stmt(p, .ST_BLOCK, ret->loc)
            blk->stmts = (AstStmt **)nc_arena_alloc(
                p->arena, sizeof(AstStmt *))
            blk->stmts[0] = ret
            blk->stmt_count = 1
            d->body = blk
        } else if (nc_p_check(p, .TOK_LBRACE)) {
            d->body = nc_p_parse_block(p)
        } else if (!had_nl) {
            nc_p_expect_term(p)
        }
        p->type_names.count = saved_tn
        return d
    }
    p->type_names.count = saved_tn

    AstDecl *d = nc_p_alloc_decl(p, .DK_VAR, loc)
    d->name = name
    d->ty = nc_p_parse_type_suffixes(p, ty, &d->name)
    d->is_static = is_static
    d->is_extern = is_extern
    d->is_thread_local = is_tls
    d->align_expr = align_expr
    if (nc_p_match(p, .TOK_EQ)) {
        if (nc_p_match(p, .TOK_KW_UNINIT)) {
            d->is_uninit = true
        } else {
            d->init_expr = nc_p_parse_assign_expr(p)
        }
    }
    nc_p_expect_term(p)
    return d
}

bool nc_parse_file_with_types(Arena *arena, InternTable *intern,
                              DiagEngine *diag, u32 file_id,
                              const char *path, const TokenList *toks,
                              const char *const *known_types,
                              usize known_count, AstFile *out) {
    Parser p
    memset(&p, 0, sizeof(p))
    p.arena = arena
    p.intern = intern
    p.diag = diag
    p.toks = toks->items
    p.count = toks->count
    p.file_id = file_id
    p.allow_brace_init = true

    usize errs_before = diag->error_count
    for (usize i = 0; i < known_count; ++i) {
        nc_p_register_type(&p, known_types[i])
    }
    nc_p_prescan_types(&p)

    AstDecl **decls = nil
    usize dc = 0
    usize dcap = 0
    nc_p_skip_nl(&p)
    while (!nc_p_check(&p, .TOK_EOF)) {
        if (nc_p_match(&p, .TOK_SEMI)) {
            nc_p_skip_nl(&p)
            continue
        }
        usize before = p.pos
        AstDecl *d = nc_p_parse_decl(&p)
        if (dc == dcap) {
            usize nc = dcap ? dcap * 2 : 32
            AstDecl **nd = (AstDecl **)nc_arena_alloc(
                arena, nc * sizeof(AstDecl *))
            if (dc > 0) memcpy(nd, decls, dc * sizeof(AstDecl *))
            decls = nd
            dcap = nc
        }
        decls[dc] = d
        dc += 1
        if (p.pos == before) {
            nc_p_advance(&p)
        }
        nc_p_skip_nl(&p)
    }

    out->file_id = file_id
    out->path = path
    out->decls = decls
    out->decl_count = dc
    return diag->error_count == errs_before
}

bool nc_parse_file(Arena *arena, InternTable *intern, DiagEngine *diag,
                   u32 file_id, const char *path,
                   const TokenList *toks, AstFile *out) {
    return nc_parse_file_with_types(arena, intern, diag, file_id, path,
                                     toks, nil, 0, out)
}
