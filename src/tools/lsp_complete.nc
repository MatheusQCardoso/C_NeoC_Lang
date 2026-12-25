/* Basic autocomplete and Swift-like snippet completion for neoc lsp */

include "lsp_complete_ctx"

struct CompCtx {
    StrBuf prefix
    StrBuf recv
    bool after_dot
    usize dot_pos
    bool is_inc
    bool is_angle
    bool has_open_paren
    bool has_replace_range
    u32 rep_line
    u32 rep_start
    u32 rep_end
}

static void lc_build_fn_snippet(const AstDecl *d, bool has_open_paren,
                                StrBuf *out) {
    nc_sb_clear(out)
    nc_sb_append(out, d->name != nil ? d->name : "")
    if (has_open_paren) return
    nc_sb_append_c(out, '(')
    StrBuf pt
    nc_sb_init(&pt)
    for (usize k = 0; k < d->param_count; ++k) {
        if (k > 0) nc_sb_append(out, ", ")
        nc_sb_clear(&pt)
        nc_doc_fmt_type(&pt, d->params[k].ty)
        if (d->params[k].is_variadic) nc_sb_append(&pt, "...")
        if (d->params[k].name != nil) {
            nc_sb_printf(&pt, " %s", d->params[k].name)
        }
        if (d->params[k].def_val != nil) nc_sb_append(&pt, " = ...")
        lc_append_placeholder(out, k + 1, nc_sb_cstr(&pt))
    }
    nc_sb_free(&pt)
    nc_sb_append(out, ")$0")
}

static void lc_build_enum_snippet(const EnumItem *it, bool has_open_paren,
                                  StrBuf *out) {
    nc_sb_clear(out)
    nc_sb_append(out, it->name != nil ? it->name : "")
    if (has_open_paren || (it->payload_count == 0 && it->payload_ty == nil)) {
        return
    }
    nc_sb_append_c(out, '(')
    StrBuf pt
    nc_sb_init(&pt)
    if (it->payload_count > 0) {
        for (usize k = 0; k < it->payload_count; ++k) {
            if (k > 0) nc_sb_append(out, ", ")
            nc_sb_clear(&pt)
            nc_doc_fmt_type(&pt, it->payload_tys[k])
            if (it->payload_names != nil && it->payload_names[k] != nil) {
                nc_sb_printf(&pt, " %s", it->payload_names[k])
            }
            lc_append_placeholder(out, k + 1, nc_sb_cstr(&pt))
        }
    } else if (it->payload_ty != nil) {
        nc_doc_fmt_type(&pt, it->payload_ty)
        lc_append_placeholder(out, 1, nc_sb_cstr(&pt))
    }
    nc_sb_free(&pt)
    nc_sb_append(out, ")$0")
}

static void lc_extract_summary(const LspAnalysis *an, const AstDecl *d,
                               StrBuf *out) {
    nc_sb_clear(out)
    if (an == nil || d == nil || d->loc.line == 0) return
    if (d->file_id >= an->diag.file_count) return
    const SourceFile *sf = &an->diag.files[d->file_id]
    Arena da
    usize *offs = nil
    usize lcnt = 0
    DocBlock db
    nc_arena_init(&da, 0)
    nc_doc_index_lines(&da, sf->src, sf->len, &offs, &lcnt)
    if (nc_doc_extract_for_line(&da, sf->src, sf->len, offs, lcnt,
                                d->loc.line, &db)) {
        if (db.summary != nil) nc_sb_append(out, db.summary)
    }
    nc_arena_free(&da)
}

static void lc_emit_decl_fn(CompList *cl, const LspAnalysis *an,
                            const AstDecl *d, i32 kind, bool has_open_paren) {
    if (d->name == nil || d->name[0] == '\0') return
    if (!lc_starts_ci(d->name, cl->prefix, cl->plen)) return
    StrBuf sig
    StrBuf snip
    StrBuf doc
    nc_sb_init(&sig)
    nc_sb_init(&snip)
    nc_sb_init(&doc)
    nc_doc_fmt_decl_sig(&sig, d)
    lc_build_fn_snippet(d, has_open_paren, &snip)
    lc_extract_summary(an, d, &doc)
    lc_emit_item(cl, d->name, kind, nc_sb_cstr(&sig),
                 nc_sb_cstr(&snip), !has_open_paren, nc_sb_cstr(&doc))
    nc_sb_free(&sig)
    nc_sb_free(&snip)
    nc_sb_free(&doc)
}

static void lc_ctx_at(const LspDoc *doc, u32 line0, u32 col0, CompCtx *ctx) {
    nc_sb_init(&ctx->prefix)
    nc_sb_init(&ctx->recv)
    ctx->after_dot = false
    ctx->dot_pos = 0
    ctx->is_inc = false
    ctx->is_angle = false
    ctx->has_open_paren = false
    ctx->has_replace_range = false
    ctx->rep_line = line0
    ctx->rep_start = 0
    ctx->rep_end = 0
    usize ls = 0
    usize le = 0
    if (!nc_lsp_find_line(doc->text, doc->len, line0, &ls, &le)) return
    const char *ln = doc->text + ls
    usize llen = le - ls
    usize c = ((usize)col0 <= llen) ? (usize)col0 : llen

    usize ns = 0
    while (ns < llen && (ln[ns] == ' ' || ln[ns] == '\t')) ns += 1
    if (ns + 7 <= llen && memcmp(ln + ns, "include", 7) == 0 &&
        (ns + 7 == llen || ln[ns + 7] == ' ' || ln[ns + 7] == '\t')) {
        usize j = ns + 7
        while (j < llen && (ln[j] == ' ' || ln[j] == '\t')) j += 1
        if (j < llen && (ln[j] == '<' || ln[j] == '"') && c > j) {
            ctx->is_inc = true
            ctx->is_angle = (ln[j] == '<')
            nc_sb_append_n(&ctx->prefix, ln + j + 1, c - (j + 1))
            usize end_c = c
            while (end_c < llen && ln[end_c] != '>' && ln[end_c] != '"' &&
                   ln[end_c] != ' ' && ln[end_c] != '\t') {
                end_c += 1
            }
            ctx->has_replace_range = true
            ctx->rep_line = line0
            ctx->rep_start = (u32)(j + 1)
            ctx->rep_end = (u32)end_c
            return
        }
    }

    usize ws = c
    while (ws > 0 && lc_is_id(ln[ws - 1])) ws -= 1
    if (c > ws) nc_sb_append_n(&ctx->prefix, ln + ws, c - ws)

    usize after = c
    while (after < llen && (ln[after] == ' ' || ln[after] == '\t')) after += 1
    if (after < llen && ln[after] == '(') ctx->has_open_paren = true

    usize p = ws
    while (p > 0 && (ln[p - 1] == ' ' || ln[p - 1] == '\t')) p -= 1
    if (p > 0 && ln[p - 1] == '.') {
        ctx->after_dot = true
        ctx->dot_pos = p - 1
        p -= 1
    } else if (p >= 2 && ln[p - 2] == '-' && ln[p - 1] == '>') {
        ctx->after_dot = true
        ctx->dot_pos = p - 2
        p -= 2
    }
    if (ctx->after_dot) {
        while (p > 0 && (ln[p - 1] == ' ' || ln[p - 1] == '\t')) p -= 1
        usize re = p
        while (p > 0 && lc_is_id(ln[p - 1])) p -= 1
        if (re > p) nc_sb_append_n(&ctx->recv, ln + p, re - p)
    }
}

static void lc_emit_include_dir(CompList *cl, const char *dir,
                                const char *pfx) {
    if (!nc_plat_is_dir(dir)) return
    PlatFileList files
    if (!nc_plat_find_nc_files(dir, &files)) return
    StrBuf lbl
    nc_sb_init(&lbl)
    for (usize i = 0; i < files.count; ++i) {
        const char *fp = files.items[i]
        const char *s1 = strrchr(fp, '/')
        const char *s2 = strrchr(fp, '\\')
        const char *base = fp
        if (s1 != nil && s1 + 1 > base) base = s1 + 1
        if (s2 != nil && s2 + 1 > base) base = s2 + 1
        const char *dot = strrchr(base, '.')
        usize blen = (dot != nil) ? (usize)(dot - base) : strlen(base)
        nc_sb_clear(&lbl)
        if (pfx != nil) nc_sb_append(&lbl, pfx)
        nc_sb_append_n(&lbl, base, blen)
        lc_emit_item(cl, nc_sb_cstr(&lbl), 9, "module",
                     nc_sb_cstr(&lbl), false, nil)
    }
    nc_sb_free(&lbl)
    nc_plat_file_list_free(&files)
}

static void lc_complete_include(CompList *cl, const LspDoc *doc,
                                const CompCtx *ctx) {
    if (ctx->is_angle) {
        const char *home = getenv("NEOC_HOME")
        StrBuf d
        nc_sb_init(&d)
        if (home != nil && home[0] != '\0') {
            nc_sb_printf(&d, "%s/stdlib/neo", home)
            lc_emit_include_dir(cl, nc_sb_cstr(&d), "neo::")
        }
        lc_emit_include_dir(cl, "stdlib/neo", "neo::")
        StrBuf ed
        nc_sb_init(&ed)
        if (nc_plat_exe_dir(&ed)) {
            nc_sb_clear(&d)
            nc_sb_printf(&d, "%s/../share/neoc/stdlib/neo", nc_sb_cstr(&ed))
            lc_emit_include_dir(cl, nc_sb_cstr(&d), "neo::")
            nc_sb_clear(&d)
            nc_sb_printf(&d, "%s/../stdlib/neo", nc_sb_cstr(&ed))
            lc_emit_include_dir(cl, nc_sb_cstr(&d), "neo::")
        }
        nc_sb_free(&ed)
        nc_sb_free(&d)
        return
    }
    StrBuf dir
    nc_sb_init(&dir)
    const char *s1 = strrchr(doc->path, '/')
    const char *s2 = strrchr(doc->path, '\\')
    const char *sep = s1
    if (s2 != nil && (s1 == nil || s2 > s1)) sep = s2
    if (sep != nil) nc_sb_append_n(&dir, doc->path, (usize)(sep - doc->path))
    else nc_sb_append_c(&dir, '.')
    lc_emit_include_dir(cl, nc_sb_cstr(&dir), nil)
    nc_sb_free(&dir)
}

static void lc_emit_type_members(CompList *cl, const LspAnalysis *an,
                                 const char *owner, bool has_paren) {
    if (owner == nil || owner[0] == '\0') return
    const AstDecl *td = nc_lsp_find_type_decl(an, owner)
    StrBuf tmp
    StrBuf snip
    nc_sb_init(&tmp)
    nc_sb_init(&snip)
    if (td != nil) {
        for (usize i = 0; i < td->field_count; ++i) {
            nc_sb_clear(&tmp)
            nc_doc_fmt_type(&tmp, td->fields[i].ty)
            lc_emit_item(cl, td->fields[i].name, 5, nc_sb_cstr(&tmp),
                         td->fields[i].name, false, nil)
        }
        for (usize i = 0; i < td->item_count; ++i) {
            lc_build_enum_snippet(&td->items[i], has_paren, &snip)
            bool is_sn = !has_paren && (td->items[i].payload_count > 0 ||
                                        td->items[i].payload_ty != nil)
            lc_emit_item(cl, td->items[i].name, 20, owner,
                         nc_sb_cstr(&snip), is_sn, nil)
        }
    }
    nc_sb_free(&tmp)
    nc_sb_free(&snip)
    for (usize fi = 0; fi < an->unit.file_count; ++fi) {
        const AstFile *af = &an->unit.files[fi]
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->kind == .DK_FUNC && d->owner_type != nil &&
                strcmp(d->owner_type, owner) == 0) {
                lc_emit_decl_fn(cl, an, d, 2, has_paren)
            }
        }
    }
}

static const AstType *lc_find_global_var_ty(const LspAnalysis *an,
                                            const char *name) {
    for (usize fi = 0; fi < an->unit.file_count; ++fi) {
        const AstFile *af = &an->unit.files[fi]
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->kind == .DK_VAR && d->name != nil &&
                strcmp(d->name, name) == 0) return d->ty
        }
    }
    return nil
}

static void lc_emit_enum_only(CompList *cl, const AstDecl *td,
                              bool has_paren) {
    if (td == nil) return
    StrBuf snip
    nc_sb_init(&snip)
    for (usize i = 0; i < td->item_count; ++i) {
        lc_build_enum_snippet(&td->items[i], has_paren, &snip)
        bool is_sn = !has_paren && (td->items[i].payload_count > 0 ||
                                    td->items[i].payload_ty != nil)
        lc_emit_item(cl, td->items[i].name, 20, td->name,
                     nc_sb_cstr(&snip), is_sn, nil)
    }
    nc_sb_free(&snip)
}

static void lc_complete_member(CompList *cl, const LspDoc *doc,
                               const LspAnalysis *an, CompCtx *ctx,
                               u32 line0) {
    u32 line1 = line0 + 1
    const char *rs = nc_sb_cstr(&ctx->recv)
    if (rs[0] == '\0') {
        StrBuf owner
        bool is_fields = false
        bool is_fail = false
        nc_sb_init(&owner)
        if (nc_lsp_infer_dot_target(doc, an, line0, ctx->dot_pos, &owner,
                                    &is_fields, &is_fail)) {
            if (is_fail) {
                for (usize fi = 0; fi < an->unit.file_count; ++fi) {
                    const AstFile *af = &an->unit.files[fi]
                    for (usize i = 0; i < af->decl_count; ++i) {
                        if (af->decls[i]->kind == .DK_ERROR) {
                            lc_emit_enum_only(cl, af->decls[i],
                                              ctx->has_open_paren)
                        }
                    }
                }
            } else if (is_fields) {
                const AstDecl *td =
                    nc_lsp_find_type_decl(an, nc_sb_cstr(&owner))
                StrBuf tmp
                nc_sb_init(&tmp)
                if (td != nil) {
                    for (usize i = 0; i < td->field_count; ++i) {
                        nc_sb_clear(&tmp)
                        nc_doc_fmt_type(&tmp, td->fields[i].ty)
                        lc_emit_item(cl, td->fields[i].name, 5,
                                     nc_sb_cstr(&tmp), td->fields[i].name,
                                     false, nil)
                    }
                }
                nc_sb_free(&tmp)
            } else {
                const AstDecl *td =
                    nc_lsp_find_type_decl(an, nc_sb_cstr(&owner))
                lc_emit_enum_only(cl, td, ctx->has_open_paren)
            }
        }
        nc_sb_free(&owner)
        return
    }
    if (nc_lsp_find_type_decl(an, rs) != nil) {
        lc_emit_type_members(cl, an, rs, ctx->has_open_paren)
        return
    }
    const AstDecl *encl = nc_lsp_find_enclosing(an, line1)
    if (strcmp(rs, "self") == 0 && encl != nil && encl->owner_type != nil) {
        lc_emit_type_members(cl, an, encl->owner_type, ctx->has_open_paren)
        return
    }
    const AstType *rty = nil
    LspTarget lv
    if (encl != nil && nc_lsp_find_local(encl, line1, rs, &lv)) {
        rty = lv.ty
    } else {
        rty = lc_find_global_var_ty(an, rs)
    }
    while (rty != nil && (rty->kind == .TY_PTR || rty->kind == .TY_RESULT)) {
        rty = rty->base
    }
    if (rty == nil) return
    if (rty->kind == .TY_NAMED && rty->name != nil) {
        lc_emit_type_members(cl, an, rty->name, ctx->has_open_paren)
    } else if (rty->kind == .TY_STR) {
        lc_emit_str_methods(cl, ctx->has_open_paren)
        lc_emit_type_members(cl, an, "str", ctx->has_open_paren)
    } else if (rty->kind == .TY_SLICE || rty->kind == .TY_ARRAY) {
        lc_emit_snip_raw(cl, "len", 5, "usize", nil, ctx->has_open_paren, true)
        lc_emit_snip_raw(cl, "ptr", 5, "T *", nil, ctx->has_open_paren, true)
        lc_emit_snip_raw(cl, "sort", 2, "void sort()", nil,
                         ctx->has_open_paren, false)
        lc_emit_snip_raw(cl, "sort_by", 2, "void sort_by(fn<T, T>i32 cmp)",
                         "fn<T, T>i32 cmp", ctx->has_open_paren, false)
    } else if (rty->kind == .TY_MAP) {
        lc_emit_snip_raw(cl, "len", 5, "usize", nil, ctx->has_open_paren, true)
        lc_emit_snip_raw(cl, "has", 2, "bool has(K key)", "K key",
                         ctx->has_open_paren, false)
        lc_emit_snip_raw(cl, "remove", 2, "void remove(K key)", "K key",
                         ctx->has_open_paren, false)
        lc_emit_snip_raw(cl, "clear", 2, "void clear()", nil,
                         ctx->has_open_paren, false)
        lc_emit_snip_raw(cl, "free", 2, "void free()", nil,
                         ctx->has_open_paren, false)
    } else {
        StrBuf tn
        nc_sb_init(&tn)
        nc_doc_fmt_type(&tn, rty)
        lc_emit_type_members(cl, an, nc_sb_cstr(&tn), ctx->has_open_paren)
        nc_sb_free(&tn)
    }
}

void nc_lsp_build_completion(const LspDoc *doc, const LspAnalysis *an,
                             u32 line0, u32 col0, StrBuf *out) {
    CompCtx ctx
    lc_ctx_at(doc, line0, col0, &ctx)
    CompList cl
    lc_list_init(&cl, out, nc_sb_cstr(&ctx.prefix))
    cl.has_range = ctx.has_replace_range
    cl.rep_line = ctx.rep_line
    cl.rep_start = ctx.rep_start
    cl.rep_end = ctx.rep_end

    if (ctx.is_inc) {
        lc_complete_include(&cl, doc, &ctx)
    } else if (ctx.after_dot) {
        lc_complete_member(&cl, doc, an, &ctx, line0)
    } else {
        u32 line1 = line0 + 1
        const AstDecl *encl = nc_lsp_find_enclosing(an, line1)
        StrBuf tmp
        nc_sb_init(&tmp)
        if (encl != nil) {
            LspLocalList ll
            nc_lsp_collect_locals(encl, line1, &ll)
            for (usize i = 0; i < ll.count; ++i) {
                nc_sb_clear(&tmp)
                nc_doc_fmt_type(&tmp, ll.tys[i])
                lc_emit_item(&cl, ll.names[i], 6, nc_sb_cstr(&tmp),
                             ll.names[i], false, nil)
            }
            nc_lsp_locals_free(&ll)
        }
        for (usize fi = 0; fi < an->unit.file_count; ++fi) {
            const AstFile *af = &an->unit.files[fi]
            for (usize i = 0; i < af->decl_count; ++i) {
                const AstDecl *d = af->decls[i]
                if (d->name == nil || d->name[0] == '\0') continue
                if (d->kind == .DK_FUNC && d->owner_type == nil) {
                    lc_emit_decl_fn(&cl, an, d, 3, ctx.has_open_paren)
                } else if (d->kind == .DK_STRUCT || d->kind == .DK_UNION ||
                           d->kind == .DK_TAGGED_UNION ||
                           d->kind == .DK_TYPEDEF) {
                    lc_emit_item(&cl, d->name, 22, nil, d->name, false, nil)
                } else if (d->kind == .DK_ENUM || d->kind == .DK_ERROR) {
                    lc_emit_item(&cl, d->name, 13, nil, d->name, false, nil)
                } else if (d->kind == .DK_VAR) {
                    nc_sb_clear(&tmp)
                    nc_doc_fmt_type(&tmp, d->ty)
                    lc_emit_item(&cl, d->name, 6, nc_sb_cstr(&tmp),
                                 d->name, false, nil)
                }
            }
        }
        nc_sb_free(&tmp)
        lc_emit_builtins(&cl, ctx.has_open_paren)
    }

    lc_list_free(&cl)
    nc_sb_free(&ctx.prefix)
    nc_sb_free(&ctx.recv)
}
