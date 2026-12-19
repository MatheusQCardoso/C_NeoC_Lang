/* Cursor word extraction and symbol resolution for neoc lsp */

include "lsp_state"

struct LspTarget {
    u8 kind
    const AstDecl *decl
    const Field *field
    const EnumItem *eitem
    const AstType *ty
    const char *name
    const char *owner
    SourceLoc loc
    const char *inc_path
}

static bool lr_is_id_ch(char c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '_'
}

bool nc_lsp_find_line(const char *src, usize len, u32 line0,
                      usize *ls, usize *le) {
    u32 cur = 0
    usize i = 0
    while (cur < line0 && i < len) {
        if (src[i] == '\r') {
            if (i + 1 < len && src[i + 1] == '\n') i += 1
            cur += 1
        } else if (src[i] == '\n') {
            cur += 1
        }
        i += 1
    }
    if (cur != line0) return false
    usize start = i
    while (i < len && src[i] != '\n' && src[i] != '\r') i += 1
    *ls = start
    *le = i
    return true
}

void nc_lsp_word_at(const char *src, usize len, u32 line0, u32 col0,
                    StrBuf *word_out, StrBuf *recv_out,
                    bool *after_dot, StrBuf *inc_out) {
    nc_sb_clear(word_out)
    nc_sb_clear(recv_out)
    nc_sb_clear(inc_out)
    *after_dot = false
    usize ls = 0
    usize le = 0
    if (!nc_lsp_find_line(src, len, line0, &ls, &le)) return
    const char *ln = src + ls
    usize llen = le - ls

    usize ns = 0
    while (ns < llen && (ln[ns] == ' ' || ln[ns] == '\t')) ns += 1
    if (ns + 7 <= llen && memcmp(ln + ns, "include", 7) == 0 &&
        (ns + 7 == llen || ln[ns + 7] == ' ' || ln[ns + 7] == '\t')) {
        usize j = ns + 7
        while (j < llen && (ln[j] == ' ' || ln[j] == '\t')) j += 1
        if (j < llen && (ln[j] == '<' || ln[j] == '"')) {
            char close = (ln[j] == '<') ? '>' : '"'
            usize st = j + 1
            usize en = st
            while (en < llen && ln[en] != close) en += 1
            if (col0 >= st && col0 <= en && en > st) {
                nc_sb_append_n(inc_out, ln + st, en - st)
                return
            }
        }
    }

    if (llen == 0) return
    usize c = (usize)col0
    if (c >= llen) c = llen - 1
    if (!lr_is_id_ch(ln[c]) && c > 0 && lr_is_id_ch(ln[c - 1])) c -= 1
    if (!lr_is_id_ch(ln[c])) return

    usize ws = c
    while (ws > 0 && lr_is_id_ch(ln[ws - 1])) ws -= 1
    usize we = c + 1
    while (we < llen && lr_is_id_ch(ln[we])) we += 1
    nc_sb_append_n(word_out, ln + ws, we - ws)

    usize p = ws
    while (p > 0 && (ln[p - 1] == ' ' || ln[p - 1] == '\t')) p -= 1
    if (p > 0 && ln[p - 1] == '.') {
        *after_dot = true
        p -= 1
    } else if (p >= 2 && ln[p - 2] == '-' && ln[p - 1] == '>') {
        *after_dot = true
        p -= 2
    }
    if (*after_dot) {
        while (p > 0 && (ln[p - 1] == ' ' || ln[p - 1] == '\t')) p -= 1
        usize re = p
        while (p > 0 && lr_is_id_ch(ln[p - 1])) p -= 1
        if (re > p) nc_sb_append_n(recv_out, ln + p, re - p)
    }
}

static bool lr_loc_hit(SourceLoc loc, u32 line1, u32 col1) {
    if (loc.line != line1 || loc.col == 0) return false
    u32 el = (loc.len > 0) ? loc.len : 1
    return col1 >= loc.col && col1 <= loc.col + el
}

const char *nc_lsp_type_name(const AstType *ty) {
    while (ty != nil && (ty->kind == .TY_PTR || ty->kind == .TY_RESULT)) {
        ty = ty->base
    }
    if (ty != nil && ty->kind == .TY_NAMED && ty->name != nil) {
        return ty->name
    }
    return nil
}

const AstDecl *nc_lsp_find_type_decl(const LspAnalysis *an,
                                     const char *name) {
    if (name == nil || name[0] == '\0') return nil
    for (usize fi = 0; fi < an->unit.file_count; ++fi) {
        const AstFile *af = &an->unit.files[fi]
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if ((d->kind == .DK_STRUCT || d->kind == .DK_UNION ||
                 d->kind == .DK_TAGGED_UNION || d->kind == .DK_ENUM ||
                 d->kind == .DK_ERROR || d->kind == .DK_TYPEDEF) &&
                d->name != nil && strcmp(d->name, name) == 0) {
                return d
            }
        }
    }
    return nil
}

static bool lr_find_member(const LspAnalysis *an, const char *owner,
                           const char *member, LspTarget *out) {
    if (owner == nil || member == nil) return false
    const AstDecl *td = nc_lsp_find_type_decl(an, owner)
    if (td != nil) {
        for (usize i = 0; i < td->field_count; ++i) {
            if (td->fields[i].name != nil &&
                strcmp(td->fields[i].name, member) == 0) {
                out->kind = 3
                out->decl = td
                out->field = &td->fields[i]
                out->ty = td->fields[i].ty
                out->name = td->fields[i].name
                out->owner = td->name
                out->loc = (td->fields[i].loc.line > 0 ?
                    td->fields[i].loc : td->loc)
                return true
            }
        }
        for (usize i = 0; i < td->item_count; ++i) {
            if (td->items[i].name != nil &&
                strcmp(td->items[i].name, member) == 0) {
                out->kind = 4
                out->decl = td
                out->eitem = &td->items[i]
                out->name = td->items[i].name
                out->owner = td->name
                out->loc = (td->items[i].loc.line > 0 ?
                    td->items[i].loc : td->loc)
                return true
            }
        }
    }
    for (usize fi = 0; fi < an->unit.file_count; ++fi) {
        const AstFile *af = &an->unit.files[fi]
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->kind == .DK_FUNC && d->owner_type != nil &&
                d->name != nil && strcmp(d->owner_type, owner) == 0 &&
                strcmp(d->name, member) == 0) {
                out->kind = 1
                out->decl = d
                out->name = d->name
                out->owner = d->owner_type
                out->loc = d->loc
                return true
            }
        }
    }
    return false
}

static bool lr_scan_expr(const LspAnalysis *an, const AstExpr *e,
                         u32 line1, u32 col1, LspTarget *out) {
    if (e == nil) return false
    if (e->resolved_decl != nil && lr_loc_hit(e->loc, line1, col1)) {
        out->kind = 1
        out->decl = e->resolved_decl
        out->name = e->resolved_decl->name
        out->owner = e->resolved_decl->owner_type
        out->loc = e->resolved_decl->loc
        return true
    }
    if (e->kind == .EX_MEMBER && e->text != nil &&
        e->a != nil && lr_loc_hit(e->loc, line1, col1)) {
        const char *own = nc_lsp_type_name(e->a->ty)
        if (own != nil && lr_find_member(an, own, e->text, out)) return true
    }
    if (lr_scan_expr(an, e->a, line1, col1, out)) return true
    if (lr_scan_expr(an, e->b, line1, col1, out)) return true
    if (lr_scan_expr(an, e->c, line1, col1, out)) return true
    for (usize i = 0; i < e->arg_count; ++i) {
        if (lr_scan_expr(an, e->args[i], line1, col1, out)) return true
    }
    for (usize i = 0; i < e->init_count; ++i) {
        if (lr_scan_expr(an, e->inits[i].value, line1, col1, out)) return true
        if (lr_scan_expr(an, e->inits[i].index_expr, line1, col1, out)) {
            return true
        }
    }
    for (usize i = 0; i < e->part_count; ++i) {
        if (lr_scan_expr(an, e->parts[i].expr, line1, col1, out)) return true
    }
    for (usize i = 0; i < e->arm_count; ++i) {
        if (lr_scan_expr(an, e->arms[i].body_expr, line1, col1, out)) {
            return true
        }
    }
    if (lr_scan_expr(an, e->catch_clause.fallback_expr, line1, col1, out)) {
        return true
    }
    return false
}

static bool lr_scan_stmt(const LspAnalysis *an, const AstStmt *st,
                         u32 line1, u32 col1, const char *want_var,
                         LspTarget *var_out, LspTarget *hit_out) {
    if (st == nil) return false
    if (want_var != nil && st->name != nil && st->loc.line <= line1 &&
        (st->kind == .ST_VAR || st->kind == .ST_FOR_RANGE ||
         st->kind == .ST_FOR_SLICE) &&
        strcmp(st->name, want_var) == 0) {
        var_out->kind = 2
        var_out->ty = st->var_type
        var_out->name = st->name
        var_out->loc = st->loc
    }
    if (want_var != nil && st->name2 != nil && st->loc.line <= line1 &&
        st->kind == .ST_FOR_SLICE && strcmp(st->name2, want_var) == 0) {
        var_out->kind = 2
        var_out->ty = st->var_type2
        var_out->name = st->name2
        var_out->loc = st->loc
    }
    if (hit_out != nil) {
        if (lr_scan_expr(an, st->expr, line1, col1, hit_out)) return true
        if (lr_scan_expr(an, st->init_expr, line1, col1, hit_out)) return true
        if (lr_scan_expr(an, st->cond_expr, line1, col1, hit_out)) return true
        if (lr_scan_expr(an, st->step_expr, line1, col1, hit_out)) return true
    }
    if (lr_scan_stmt(an, st->init_stmt, line1, col1, want_var,
                     var_out, hit_out)) return true
    if (lr_scan_stmt(an, st->then_stmt, line1, col1, want_var,
                     var_out, hit_out)) return true
    if (lr_scan_stmt(an, st->else_stmt, line1, col1, want_var,
                     var_out, hit_out)) return true
    for (usize i = 0; i < st->stmt_count; ++i) {
        if (lr_scan_stmt(an, st->stmts[i], line1, col1, want_var,
                         var_out, hit_out)) return true
    }
    for (usize i = 0; i < st->case_count; ++i) {
        for (usize j = 0; j < st->cases[i].stmt_count; ++j) {
            if (lr_scan_stmt(an, st->cases[i].stmts[j], line1, col1,
                             want_var, var_out, hit_out)) return true
        }
    }
    for (usize i = 0; i < st->arm_count; ++i) {
        if (lr_scan_stmt(an, st->arms[i].body_stmt, line1, col1, want_var,
                         var_out, hit_out)) return true
    }
    return false
}

bool nc_lsp_find_local(const AstDecl *fn_decl, u32 line1,
                       const char *name, LspTarget *out) {
    if (fn_decl == nil || name == nil) return false
    for (usize i = 0; i < fn_decl->param_count; ++i) {
        if (fn_decl->params[i].name != nil &&
            strcmp(fn_decl->params[i].name, name) == 0) {
            out->kind = 2
            out->ty = fn_decl->params[i].ty
            out->name = fn_decl->params[i].name
            out->loc = fn_decl->params[i].loc
            return true
        }
    }
    LspTarget found
    memset(&found, 0, sizeof(LspTarget))
    lr_scan_stmt(nil, fn_decl->body, line1, 0, name, &found, nil)
    if (found.kind != 0) {
        *out = found
        return true
    }
    return false
}

const AstDecl *nc_lsp_find_enclosing(const LspAnalysis *an, u32 line1) {
    if (an == nil || an->unit.file_count == 0) return nil
    const AstFile *af = &an->unit.files[an->entry_slot]
    const AstDecl *encl = nil
    for (usize i = 0; i < af->decl_count; ++i) {
        const AstDecl *d = af->decls[i]
        if ((d->kind == .DK_FUNC || d->kind == .DK_TEST) &&
            d->loc.line <= line1) {
            if (encl == nil || d->loc.line >= encl->loc.line) encl = d
        }
    }
    return encl
}

struct LspLocalList {
    const char **names
    const AstType **tys
    usize count
    usize cap
}

static void lr_local_push(LspLocalList *ll, const char *nm,
                          const AstType *ty) {
    if (nm == nil || nm[0] == '\0' || (nm[0] == '_' && nm[1] == '\0')) return
    if (ll->count == ll->cap) {
        usize nc = ll->cap ? ll->cap * 2 : 32
        const char **nn = (const char **)realloc(
            (void *)ll->names, nc * sizeof(const char *))
        const AstType **nt = (const AstType **)realloc(
            (void *)ll->tys, nc * sizeof(const AstType *))
        if (nn == nil || nt == nil) return
        ll->names = nn
        ll->tys = nt
        ll->cap = nc
    }
    ll->names[ll->count] = nm
    ll->tys[ll->count] = ty
    ll->count += 1
}

static void lr_collect_stmt(const AstStmt *st, u32 line1, LspLocalList *ll) {
    if (st == nil) return
    if (st->loc.line <= line1 &&
        (st->kind == .ST_VAR || st->kind == .ST_FOR_RANGE ||
         st->kind == .ST_FOR_SLICE)) {
        lr_local_push(ll, st->name, st->var_type)
        if (st->kind == .ST_FOR_SLICE) {
            lr_local_push(ll, st->name2, st->var_type2)
        }
    }
    lr_collect_stmt(st->init_stmt, line1, ll)
    lr_collect_stmt(st->then_stmt, line1, ll)
    lr_collect_stmt(st->else_stmt, line1, ll)
    for (usize i = 0; i < st->stmt_count; ++i) {
        lr_collect_stmt(st->stmts[i], line1, ll)
    }
    for (usize i = 0; i < st->case_count; ++i) {
        for (usize j = 0; j < st->cases[i].stmt_count; ++j) {
            lr_collect_stmt(st->cases[i].stmts[j], line1, ll)
        }
    }
    for (usize i = 0; i < st->arm_count; ++i) {
        lr_collect_stmt(st->arms[i].body_stmt, line1, ll)
    }
}

void nc_lsp_collect_locals(const AstDecl *fn_decl, u32 line1,
                           LspLocalList *ll) {
    memset(ll, 0, sizeof(LspLocalList))
    if (fn_decl == nil) return
    for (usize i = 0; i < fn_decl->param_count; ++i) {
        lr_local_push(ll, fn_decl->params[i].name, fn_decl->params[i].ty)
    }
    lr_collect_stmt(fn_decl->body, line1, ll)
}

void nc_lsp_locals_free(LspLocalList *ll) {
    free((void *)ll->names)
    free((void *)ll->tys)
    memset(ll, 0, sizeof(LspLocalList))
}

bool nc_lsp_resolve(const LspDoc *doc, const LspAnalysis *an,
                    u32 line0, u32 col0, StrBuf *inc_buf, LspTarget *out) {
    memset(out, 0, sizeof(LspTarget))
    StrBuf word
    StrBuf recv
    bool after_dot = false
    nc_sb_init(&word)
    nc_sb_init(&recv)
    nc_lsp_word_at(doc->text, doc->len, line0, col0, &word, &recv,
                   &after_dot, inc_buf)
    if (inc_buf->len > 0) {
        StrBuf res
        nc_sb_init(&res)
        bool ok = nc_loader_resolve_path(&an->unit, doc->path,
                                         nc_sb_cstr(inc_buf), &res)
        if (ok) {
            nc_sb_clear(inc_buf)
            nc_sb_append(inc_buf, nc_sb_cstr(&res))
            out->kind = 5
            out->inc_path = nc_sb_cstr(inc_buf)
        }
        nc_sb_free(&res)
        nc_sb_free(&word)
        nc_sb_free(&recv)
        return ok
    }
    if (word.len == 0 || an->unit.file_count == 0) {
        nc_sb_free(&word)
        nc_sb_free(&recv)
        return false
    }
    const char *ws = nc_sb_cstr(&word)
    const char *rs = nc_sb_cstr(&recv)
    u32 line1 = line0 + 1
    u32 col1 = col0 + 1

    const AstDecl *encl = nc_lsp_find_enclosing(an, line1)

    if (encl != nil) {
        LspTarget unused_var
        memset(&unused_var, 0, sizeof(LspTarget))
        if (lr_scan_stmt(an, encl->body, line1, col1, nil,
                         &unused_var, out)) {
            nc_sb_free(&word)
            nc_sb_free(&recv)
            return true
        }
        if (after_dot && recv.len > 0) {
            const char *own = nil
            if (strcmp(rs, "self") == 0 && encl->owner_type != nil) {
                own = encl->owner_type
            } else {
                LspTarget lv
                if (nc_lsp_find_local(encl, line1, rs, &lv)) {
                    own = nc_lsp_type_name(lv.ty)
                }
            }
            if (own != nil && lr_find_member(an, own, ws, out)) {
                nc_sb_free(&word)
                nc_sb_free(&recv)
                return true
            }
        } else if (!after_dot && nc_lsp_find_local(encl, line1, ws, out)) {
            nc_sb_free(&word)
            nc_sb_free(&recv)
            return true
        }
    }

    if (after_dot && recv.len > 0) {
        if (lr_find_member(an, rs, ws, out)) {
            nc_sb_free(&word)
            nc_sb_free(&recv)
            return true
        }
    }

    const AstDecl *fallback_method = nil
    for (usize fi = 0; fi < an->unit.file_count; ++fi) {
        const AstFile *f = &an->unit.files[fi]
        for (usize i = 0; i < f->decl_count; ++i) {
            const AstDecl *d = f->decls[i]
            if (d->name == nil || strcmp(d->name, ws) != 0) continue
            if (d->kind == .DK_FUNC && d->owner_type != nil) {
                if (fallback_method == nil) fallback_method = d
                continue
            }
            if (d->kind == .DK_FUNC || d->kind == .DK_VAR ||
                d->kind == .DK_STRUCT || d->kind == .DK_UNION ||
                d->kind == .DK_TAGGED_UNION || d->kind == .DK_ENUM ||
                d->kind == .DK_ERROR || d->kind == .DK_TYPEDEF) {
                out->kind = 1
                out->decl = d
                out->name = d->name
                out->owner = d->owner_type
                out->loc = d->loc
                nc_sb_free(&word)
                nc_sb_free(&recv)
                return true
            }
        }
    }
    if (after_dot && fallback_method != nil) {
        out->kind = 1
        out->decl = fallback_method
        out->name = fallback_method->name
        out->owner = fallback_method->owner_type
        out->loc = fallback_method->loc
        nc_sb_free(&word)
        nc_sb_free(&recv)
        return true
    }
    nc_sb_free(&word)
    nc_sb_free(&recv)
    return false
}
