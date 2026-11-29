/* NeoC self-hosted declaration parser & entry point */

include "parser"
include "parse_decl_items"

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
        return nc_p_parse_tagged_union(p, loc)
    }
    if (nc_p_match(p, .TOK_KW_STRUCT)) {
        return nc_p_parse_struct_or_union(p, loc, false, is_packed, align_expr)
    }
    if (nc_p_match(p, .TOK_KW_UNION)) {
        return nc_p_parse_struct_or_union(p, loc, true, is_packed, align_expr)
    }
    if (nc_p_match(p, .TOK_KW_ENUM)) {
        return nc_p_parse_enum(p, loc)
    }
    if (nc_p_match(p, .TOK_KW_TYPEDEF)) {
        return nc_p_parse_typedef(p, loc)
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
        tparams = nc_p_parse_type_param_list(p, &tpcount)
    }
    if (nc_p_match(p, .TOK_DOT)) {
        owner = first
        name = nc_p_expect_member_name(p, "method name")->text
        if (tparams == nil && nc_p_check(p, .TOK_LT)) {
            tparams = nc_p_parse_type_param_list(p, &tpcount)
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
        d->params = nc_p_parse_params(p, &d->param_count, &d->is_c_varargs)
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
