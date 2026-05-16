#include "parser/parser.h"

#include <stdlib.h>
#include <string.h>

static AstDecl *parse_include(Parser *p, SourceLoc loc)
{
    AstDecl *d = p_alloc_decl(p, DK_INCLUDE, loc);
    if (p_check(p, TOK_STRING)) {
        const Token *t = p_advance(p);
        d->text = t->text;
        d->is_angle = false;
    } else if (p_match(p, TOK_LT)) {
        StrBuf sb;
        sb_init(&sb);
        while (!p_check(p, TOK_GT) && !p_check(p, TOK_EOF) &&
               !p_check(p, TOK_NEWLINE)) {
            const Token *t = p_advance(p);
            if (t->text) sb_append_n(&sb, t->text, t->len);
            else if (t->kind == TOK_SLASH) sb_append_c(&sb, '/');
            else if (t->kind == TOK_DOT) sb_append_c(&sb, '.');
            else if (t->kind == TOK_COLON) sb_append_c(&sb, ':');
            else if (t->kind == TOK_MINUS) sb_append_c(&sb, '-');
        }
        p_expect(p, TOK_GT, "'>' in include");
        d->text = arena_strdup(p->arena, sb_cstr(&sb), sb.len);
        d->is_angle = true;
        sb_free(&sb);
        p_match(p, TOK_SEMI);
        p_match(p, TOK_NEWLINE);
        return d;
    } else {
        diag_error(p->diag, p_cur(p)->loc,
                   "expected \"path\" or <path> after include");
    }
    p_expect_term(p);
    return d;
}

static const char **parse_type_param_list(Parser *p, size_t *out_count)
{
    *out_count = 0u;
    if (!p_match(p, TOK_LT)) return NULL;
    const char **tps = NULL;
    size_t tc = 0u, tcap = 0u;
    if (!p_check(p, TOK_GT)) {
        for (;;) {
            const char *nm = p_expect(p, TOK_IDENT, "type parameter")->text;
            if (tc == tcap) {
                size_t nc = tcap ? tcap * 2u : 4u;
                const char **nt = (const char **)arena_alloc(
                    p->arena, nc * sizeof(const char *));
                if (tc > 0u) memcpy(nt, tps, tc * sizeof(const char *));
                tps = nt;
                tcap = nc;
            }
            tps[tc++] = nm;
            if (!p_match(p, TOK_COMMA)) break;
        }
    }
    p_expect(p, TOK_GT, "'>'");
    *out_count = tc;
    return tps;
}

static size_t push_temp_type_params(Parser *p, size_t start_off)
{
    size_t saved = p->type_names.count;
    size_t i = start_off;
    while (i < p->count) {
        TokenKind k = p->toks[i].kind;
        if (k == TOK_LBRACE || k == TOK_SEMI || k == TOK_NEWLINE ||
            k == TOK_FATARROW || k == TOK_EQ || k == TOK_EOF) {
            break;
        }
        if (k == TOK_LT && i + 2u < p->count &&
            p->toks[i + 1u].kind == TOK_IDENT) {
            size_t j = i + 1u;
            bool ok = true;
            while (j < p->count) {
                if (p->toks[j].kind != TOK_IDENT) { ok = false; break; }
                j++;
                if (j < p->count && p->toks[j].kind == TOK_COMMA) {
                    j++;
                    continue;
                }
                break;
            }
            if (ok && j + 1u < p->count && p->toks[j].kind == TOK_GT &&
                (p->toks[j + 1u].kind == TOK_LPAREN ||
                 p->toks[j + 1u].kind == TOK_DOT)) {
                size_t m = i + 1u;
                while (m < j) {
                    if (p->toks[m].kind == TOK_IDENT) {
                        p_register_type(p, p->toks[m].text);
                    }
                    m++;
                }
                break;
            }
        }
        i++;
    }
    return saved;
}

static AstDecl *parse_struct_or_union(Parser *p, SourceLoc loc,
                                      bool is_union, bool is_packed,
                                      AstExpr *align_expr)
{
    AstDecl *d = p_alloc_decl(p, is_union ? DK_UNION : DK_STRUCT, loc);
    d->is_packed = is_packed;
    d->align_expr = align_expr;
    const Token *nm = p_expect(p, TOK_IDENT, "struct/union name");
    d->name = nm->text;
    p_register_type(p, d->name);

    size_t saved_tn = p->type_names.count;
    d->type_params = parse_type_param_list(p, &d->type_param_count);
    for (size_t i = 0; i < d->type_param_count; ++i) {
        p_register_type(p, d->type_params[i]);
    }

    p_skip_nl(p);
    if (!p_check(p, TOK_LBRACE)) {
        d->is_opaque = true;
        p->type_names.count = saved_tn;
        p_match(p, TOK_SEMI);
        return d;
    }

    p_advance(p);
    Field *fields = NULL;
    size_t fc = 0u, fcap = 0u;
    p_skip_nl(p);
    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        size_t before = p->pos;
        Field f;
        memset(&f, 0, sizeof(f));
        f.loc = p_cur(p)->loc;
        if (p_match(p, TOK_KW_ALIGNAS) || p_match(p, TOK_KW_ALIGNAS_C)) {
            p_expect(p, TOK_LPAREN, "'('");
            if (p_is_type_start(p, 0u)) {
                f.align_type = p_parse_type(p);
            } else {
                f.align_expr = p_parse_expr(p, 0);
            }
            p_expect(p, TOK_RPAREN, "')'");
        }
        f.ty = p_parse_type(p);
        f.name = p_expect(p, TOK_IDENT, "field name")->text;
        f.ty = p_parse_type_suffixes(p, f.ty, &f.name);
        if (p_match(p, TOK_COLON)) {
            f.bit_width = p_parse_expr(p, 0);
        } else if (p_match(p, TOK_EQ)) {
            f.def_val = p_parse_assign_expr(p);
        }
        p_expect_term(p);
        if (p->pos == before) p_advance(p);
        p_skip_nl(p);

        if (fc == fcap) {
            size_t nc = fcap ? fcap * 2u : 8u;
            Field *nf = (Field *)arena_alloc(p->arena, nc * sizeof(Field));
            if (fc > 0u) memcpy(nf, fields, fc * sizeof(Field));
            fields = nf;
            fcap = nc;
        }
        fields[fc++] = f;
    }
    p_expect(p, TOK_RBRACE, "'}'");
    p->type_names.count = saved_tn;
    p_match(p, TOK_SEMI);
    d->fields = fields;
    d->field_count = fc;
    return d;
}

static AstDecl *parse_tagged_union(Parser *p, SourceLoc loc)
{
    AstDecl *d = p_alloc_decl(p, DK_TAGGED_UNION, loc);
    d->name = p_expect(p, TOK_IDENT, "tagged union name")->text;
    p_register_type(p, d->name);
    p_skip_nl(p);
    p_expect(p, TOK_LBRACE, "'{'");

    EnumItem *items = NULL;
    size_t ic = 0u, icap = 0u;
    p_skip_nl(p);
    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        EnumItem it;
        memset(&it, 0, sizeof(it));
        it.loc = p_cur(p)->loc;
        it.name = p_expect(p, TOK_IDENT, "variant name")->text;
        if (p_match(p, TOK_LPAREN)) {
            it.payload_ty = p_parse_type(p);
            p_expect(p, TOK_RPAREN, "')'");
        }
        if (ic == icap) {
            size_t nc = icap ? icap * 2u : 8u;
            EnumItem *ni = (EnumItem *)arena_alloc(
                p->arena, nc * sizeof(EnumItem));
            if (ic > 0u) memcpy(ni, items, ic * sizeof(EnumItem));
            items = ni;
            icap = nc;
        }
        items[ic++] = it;
        p_skip_nl(p);
        if (!p_match(p, TOK_COMMA)) break;
        p_skip_nl(p);
    }
    p_expect(p, TOK_RBRACE, "'}'");
    p_match(p, TOK_SEMI);
    d->items = items;
    d->item_count = ic;
    return d;
}

static AstDecl *parse_enum(Parser *p, SourceLoc loc)
{
    AstDecl *d = p_alloc_decl(p, DK_ENUM, loc);
    d->name = p_expect(p, TOK_IDENT, "enum name")->text;
    p_register_type(p, d->name);
    if (p_match(p, TOK_COLON)) {
        d->ty = p_parse_type(p);
        if (d->ty && d->ty->kind == TY_ERROR) {
            d->kind = DK_ERROR;
            d->ty = NULL;
        }
    }
    p_skip_nl(p);
    p_expect(p, TOK_LBRACE, "'{'");

    EnumItem *items = NULL;
    size_t ic = 0u, icap = 0u;
    p_skip_nl(p);
    while (!p_check(p, TOK_RBRACE) && !p_check(p, TOK_EOF)) {
        EnumItem it;
        memset(&it, 0, sizeof(it));
        it.loc = p_cur(p)->loc;
        it.name = p_expect(p, TOK_IDENT, "variant name")->text;
        if (p_match(p, TOK_EQ)) {
            if (d->kind == DK_ERROR) {
                diag_error_hint(
                    p->diag, it.loc,
                    "remove '= value'; error enum variants receive "
                    "automatic identities",
                    "error enum variant '%s' cannot have an explicit value",
                    it.name);
            }
            it.val = p_parse_assign_expr(p);
        }
        if (ic == icap) {
            size_t nc = icap ? icap * 2u : 8u;
            EnumItem *ni = (EnumItem *)arena_alloc(
                p->arena, nc * sizeof(EnumItem));
            if (ic > 0u) memcpy(ni, items, ic * sizeof(EnumItem));
            items = ni;
            icap = nc;
        }
        items[ic++] = it;
        p_skip_nl(p);
        if (!p_match(p, TOK_COMMA)) {
            break;
        }
        p_skip_nl(p);
    }
    p_expect(p, TOK_RBRACE, "'}'");
    p_match(p, TOK_SEMI);
    d->items = items;
    d->item_count = ic;
    return d;
}

static AstDecl *parse_typedef(Parser *p, SourceLoc loc)
{
    AstDecl *d = p_alloc_decl(p, DK_TYPEDEF, loc);
    AstType *ty = p_parse_type(p);
    if (p_check(p, TOK_LPAREN) && p_peek(p, 1u)->kind == TOK_STAR) {
        /* C fn pointer typedef: typedef int (*Op)(int, int); */
        p_advance(p); p_advance(p);
        const char *nm = p_expect(p, TOK_IDENT, "typedef name")->text;
        p_expect(p, TOK_RPAREN, "')'");
        p_expect(p, TOK_LPAREN, "'('");
        AstType *fn = p_alloc_type(p, TY_FN, loc);
        fn->base = ty;
        AstType **ps = NULL;
        size_t pc = 0u, pcap = 0u;
        if (!p_check(p, TOK_RPAREN)) {
            for (;;) {
                AstType *pt = p_parse_type(p);
                if (p_check(p, TOK_IDENT)) p_advance(p);
                if (pc == pcap) {
                    size_t nc = pcap ? pcap * 2u : 4u;
                    AstType **np = (AstType **)arena_alloc(
                        p->arena, nc * sizeof(AstType *));
                    if (pc > 0u) memcpy(np, ps, pc * sizeof(AstType *));
                    ps = np; pcap = nc;
                }
                ps[pc++] = pt;
                if (!p_match(p, TOK_COMMA)) break;
            }
        }
        p_expect(p, TOK_RPAREN, "')'");
        fn->params = ps;
        fn->param_count = pc;
        d->ty = fn;
        d->name = nm;
    } else {
        d->name = p_expect(p, TOK_IDENT, "typedef name")->text;
        d->ty = p_parse_type_suffixes(p, ty, &d->name);
    }
    p_register_type(p, d->name);
    p_expect_term(p);
    return d;
}

static Param *parse_params(Parser *p, size_t *out_count, bool *out_c_varargs)
{
    p_expect(p, TOK_LPAREN, "'('");
    Param *ps = NULL;
    size_t pc = 0u, pcap = 0u;
    *out_c_varargs = false;

    if (!p_check(p, TOK_RPAREN)) {
        if (p_check(p, TOK_KW_VOID) && p_peek(p, 1u)->kind == TOK_RPAREN) {
            p_advance(p);
        } else {
            for (;;) {
                if (p_match(p, TOK_ELLIPSIS)) {
                    *out_c_varargs = true;
                    break;
                }
                Param pr;
                memset(&pr, 0, sizeof(pr));
                pr.loc = p_cur(p)->loc;
                pr.ty = p_parse_type(p);
                if (p_match(p, TOK_ELLIPSIS)) {
                    pr.is_variadic = true;
                }
                if (p_check(p, TOK_IDENT)) {
                    pr.name = p_advance(p)->text;
                    pr.ty = p_parse_type_suffixes(p, pr.ty, &pr.name);
                }
                if (p_match(p, TOK_EQ)) {
                    pr.def_val = p_parse_assign_expr(p);
                }
                if (pc == pcap) {
                    size_t nc = pcap ? pcap * 2u : 4u;
                    Param *np = (Param *)arena_alloc(
                        p->arena, nc * sizeof(Param));
                    if (pc > 0u) memcpy(np, ps, pc * sizeof(Param));
                    ps = np; pcap = nc;
                }
                ps[pc++] = pr;
                if (!p_match(p, TOK_COMMA)) {
                    break;
                }
            }
        }
    }
    p_expect(p, TOK_RPAREN, "')'");
    *out_count = pc;
    return ps;
}

AstDecl *p_parse_decl(Parser *p)
{
    p_skip_nl(p);
    const Token *t = p_cur(p);
    SourceLoc loc = t->loc;

    if (t->kind == TOK_PREPROC) {
        p_advance(p);
        AstDecl *d = p_alloc_decl(p, DK_PREPROC, loc);
        d->text = t->text;
        return d;
    }
    if (p_match(p, TOK_KW_INCLUDE)) {
        return parse_include(p, loc);
    }
    if (p_match(p, TOK_KW_TEST)) {
        AstDecl *d = p_alloc_decl(p, DK_TEST, loc);
        d->text = p_expect(p, TOK_STRING, "test name string")->text;
        p_skip_nl(p);
        d->body = p_parse_block(p);
        return d;
    }
    if (p_match(p, TOK_KW_STATIC_ASSERT) ||
        p_match(p, TOK_KW_STATIC_ASSERT_C)) {
        AstDecl *d = p_alloc_decl(p, DK_STATIC_ASSERT, loc);
        p_expect(p, TOK_LPAREN, "'('");
        d->init_expr = p_parse_expr(p, 0);
        if (p_match(p, TOK_COMMA)) {
            d->msg = p_expect(p, TOK_STRING, "message string")->text;
        }
        p_expect(p, TOK_RPAREN, "')'");
        p_expect_term(p);
        return d;
    }

    bool is_static = false, is_extern = false, is_inline = false;
    bool is_packed = false, is_comptime = false, is_tls = false;
    AstExpr *align_expr = NULL;
    for (;;) {
        if (p_match(p, TOK_KW_STATIC)) is_static = true;
        else if (p_match(p, TOK_KW_EXTERN)) is_extern = true;
        else if (p_match(p, TOK_KW_INLINE)) is_inline = true;
        else if (p_match(p, TOK_KW_PACKED)) is_packed = true;
        else if (p_match(p, TOK_KW_COMPTIME)) is_comptime = true;
        else if (p_match(p, TOK_KW_THREAD_LOCAL) ||
                 p_match(p, TOK_KW_THREAD_LOCAL_C)) {
            is_tls = true;
        } else if (p_match(p, TOK_KW_ALIGNAS) || p_match(p, TOK_KW_ALIGNAS_C)) {
            p_expect(p, TOK_LPAREN, "'('");
            align_expr = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
        } else if (p_match(p, TOK_KW_NORETURN)) {
            /* accepted qualifier */
        } else {
            break;
        }
    }

    if (p_match(p, TOK_KW_TAGGED)) {
        p_expect(p, TOK_KW_UNION, "'union' after tagged");
        return parse_tagged_union(p, loc);
    }
    if (p_match(p, TOK_KW_STRUCT)) {
        return parse_struct_or_union(p, loc, false, is_packed, align_expr);
    }
    if (p_match(p, TOK_KW_UNION)) {
        return parse_struct_or_union(p, loc, true, is_packed, align_expr);
    }
    if (p_match(p, TOK_KW_ENUM)) {
        return parse_enum(p, loc);
    }
    if (p_match(p, TOK_KW_TYPEDEF)) {
        return parse_typedef(p, loc);
    }

    size_t saved_tn = push_temp_type_params(p, p->pos);
    AstType *ty = p_parse_type(p);
    const char *first = (p_is_prim_owner_kw(p_cur(p)->kind) &&
                         p_peek(p, 1u)->kind == TOK_DOT)
                            ? p_advance(p)->text
                            : p_expect_name(p, "declaration name")->text;
    const char *owner = NULL;
    const char *name = first;
    const char **tparams = NULL;
    size_t tpcount = 0u;
    if (p_check(p, TOK_LT)) {
        tparams = parse_type_param_list(p, &tpcount);
    }
    if (p_match(p, TOK_DOT)) {
        owner = first;
        name = p_expect(p, TOK_IDENT, "method name")->text;
        if (!tparams && p_check(p, TOK_LT)) {
            tparams = parse_type_param_list(p, &tpcount);
        }
    }

    if (p_check(p, TOK_LPAREN)) {
        AstDecl *d = p_alloc_decl(p, DK_FUNC, loc);
        d->ty = ty;
        d->owner_type = owner;
        d->name = name;
        d->is_static = is_static;
        d->is_extern = is_extern;
        d->is_inline = is_inline;
        d->is_comptime = is_comptime;
        d->type_params = tparams;
        d->type_param_count = tpcount;
        d->params = parse_params(p, &d->param_count, &d->is_c_varargs);
        if (owner && p_match(p, TOK_KW_CONST)) {
            d->is_method_const = true;
        }
        bool had_nl = p_check(p, TOK_NEWLINE);
        p_skip_nl(p);
        if (p_match(p, TOK_FATARROW)) {
            AstStmt *ret = p_alloc_stmt(p, ST_RETURN, p_cur(p)->loc);
            ret->expr = p_parse_assign_expr(p);
            p_expect_term(p);
            AstStmt *blk = p_alloc_stmt(p, ST_BLOCK, ret->loc);
            blk->stmts = (AstStmt **)arena_alloc(p->arena, sizeof(AstStmt *));
            blk->stmts[0] = ret;
            blk->stmt_count = 1u;
            d->body = blk;
        } else if (p_check(p, TOK_LBRACE)) {
            d->body = p_parse_block(p);
        } else if (!had_nl) {
            p_expect_term(p);
        }
        p->type_names.count = saved_tn;
        return d;
    }
    p->type_names.count = saved_tn;

    AstDecl *d = p_alloc_decl(p, DK_VAR, loc);
    d->name = name;
    d->ty = p_parse_type_suffixes(p, ty, &d->name);
    d->is_static = is_static;
    d->is_extern = is_extern;
    d->is_thread_local = is_tls;
    d->align_expr = align_expr;
    if (p_match(p, TOK_EQ)) {
        if (p_match(p, TOK_KW_UNINIT)) {
            d->is_uninit = true;
        } else {
            d->init_expr = p_parse_assign_expr(p);
        }
    }
    p_expect_term(p);
    return d;
}

bool parse_file_with_types(Arena *arena, InternTable *intern, DiagEngine *diag,
                           uint32_t file_id, const char *path,
                           const TokenList *toks,
                           const char *const *known_types, size_t known_count,
                           AstFile *out)
{
    Parser p;
    memset(&p, 0, sizeof(p));
    p.arena = arena;
    p.intern = intern;
    p.diag = diag;
    p.toks = toks->items;
    p.count = toks->count;
    p.file_id = file_id;
    p.allow_brace_init = true;

    size_t errs_before = diag->error_count;
    for (size_t i = 0; i < known_count; ++i) {
        p_register_type(&p, known_types[i]);
    }
    p_prescan_types(&p);

    AstDecl **decls = NULL;
    size_t dc = 0u, dcap = 0u;
    p_skip_nl(&p);
    while (!p_check(&p, TOK_EOF)) {
        if (p_match(&p, TOK_SEMI)) {
            p_skip_nl(&p);
            continue;
        }
        size_t before = p.pos;
        AstDecl *d = p_parse_decl(&p);
        if (dc == dcap) {
            size_t nc = dcap ? dcap * 2u : 32u;
            AstDecl **nd = (AstDecl **)arena_alloc(
                arena, nc * sizeof(AstDecl *));
            if (dc > 0u) memcpy(nd, decls, dc * sizeof(AstDecl *));
            decls = nd;
            dcap = nc;
        }
        decls[dc++] = d;
        if (p.pos == before) {
            p_advance(&p);
        }
        p_skip_nl(&p);
    }

    out->file_id = file_id;
    out->path = path;
    out->decls = decls;
    out->decl_count = dc;
    return diag->error_count == errs_before;
}

bool parse_file(Arena *arena, InternTable *intern, DiagEngine *diag,
                uint32_t file_id, const char *path,
                const TokenList *toks, AstFile *out)
{
    return parse_file_with_types(arena, intern, diag, file_id, path,
                                 toks, NULL, 0u, out);
}
