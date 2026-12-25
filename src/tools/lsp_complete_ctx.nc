/* Contextual dot-target inference for bare '.' completions (neoc lsp) */

include "lsp_complete_emit"

static usize lcx_skip_ws_back(const char *s, usize p) {
    while (p > 0 && (s[p - 1] == ' ' || s[p - 1] == '\t')) p -= 1
    return p
}

static usize lcx_read_id_back(const char *s, usize p, StrBuf *out) {
    nc_sb_clear(out)
    p = lcx_skip_ws_back(s, p)
    usize end = p
    while (p > 0 && lc_is_id(s[p - 1])) p -= 1
    if (end > p) nc_sb_append_n(out, s + p, end - p)
    return p
}

static const AstType *lcx_var_type(const LspAnalysis *an,
                                   const AstDecl *encl, const char *name,
                                   u32 line1) {
    if (name == nil || name[0] == '\0') return nil
    if (strcmp(name, "self") == 0 && encl != nil && encl->owner_type != nil) {
        return nil
    }
    LspTarget lv
    if (encl != nil && nc_lsp_find_local(encl, line1, name, &lv)) {
        return lv.ty
    }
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

static bool lcx_is_enum_decl(const AstDecl *d) {
    return d != nil && (d->kind == .DK_ENUM || d->kind == .DK_ERROR ||
                        d->kind == .DK_TAGGED_UNION) && d->item_count > 0
}

static const AstDecl *lcx_find_func(const LspAnalysis *an,
                                    const char *owner, const char *name) {
    if (name == nil || name[0] == '\0') return nil
    for (usize fi = 0; fi < an->unit.file_count; ++fi) {
        const AstFile *af = &an->unit.files[fi]
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->kind != .DK_FUNC || d->name == nil) continue
            if (strcmp(d->name, name) != 0) continue
            if (owner != nil && owner[0] != '\0') {
                if (d->owner_type != nil &&
                    strcmp(d->owner_type, owner) == 0) return d
            } else if (d->owner_type == nil) {
                return d
            }
        }
    }
    return nil
}

static void lcx_extract_nth_targ(const char *s, usize lt, usize gt,
                                 usize idx, StrBuf *out) {
    nc_sb_clear(out)
    i32 dep = 0
    usize cur = 0
    usize st = lt + 1
    for (usize i = lt + 1; i <= gt; ++i) {
        char ch = (i < gt) ? s[i] : ','
        if (ch == '<') dep += 1
        else if (ch == '>') dep -= 1
        else if (ch == ',' && dep == 0) {
            if (cur == idx) {
                usize a = st
                usize b = i
                while (a < b && (s[a] == ' ' || s[a] == '\t')) a += 1
                while (b > a && (s[b - 1] == ' ' || s[b - 1] == '\t')) b -= 1
                nc_sb_append_n(out, s + a, b - a)
                return
            }
            cur += 1
            st = i + 1
        }
    }
}

static bool lcx_infer_call(const LspAnalysis *an, const AstDecl *encl,
                           const char *ln, usize dot_pos, u32 line1,
                           StrBuf *owner_out) {
    StrBuf named
    nc_sb_init(&named)
    usize scan = lcx_skip_ws_back(ln, dot_pos)
    if (scan > 0 && ln[scan - 1] == ':') {
        scan = lcx_read_id_back(ln, scan - 1, &named)
    }
    i32 pdep = 0
    i32 bdep = 0
    i32 cdep = 0
    usize arg_idx = 0
    isize open_p = -1
    for (usize i = scan; i > 0; --i) {
        char ch = ln[i - 1]
        if (ch == ')') pdep += 1
        else if (ch == ']') bdep += 1
        else if (ch == '}') cdep += 1
        else if (ch == '(') {
            if (pdep == 0) { open_p = (isize)(i - 1); break }
            pdep -= 1
        } else if (ch == '[') {
            if (bdep > 0) bdep -= 1
        } else if (ch == '{') {
            if (cdep == 0) break
            cdep -= 1
        } else if (ch == ',' && pdep == 0 && bdep == 0 && cdep == 0) {
            arg_idx += 1
        }
    }
    if (open_p < 0) { nc_sb_free(&named); return false }

    usize p = lcx_skip_ws_back(ln, (usize)open_p)
    bool has_targs = false
    usize t_lt = 0
    usize t_gt = 0
    if (p > 0 && ln[p - 1] == '>') {
        i32 ad = 1
        usize j = p - 1
        while (j > 0 && ad > 0) {
            j -= 1
            if (ln[j] == '>') ad += 1
            else if (ln[j] == '<') ad -= 1
        }
        if (ad == 0) {
            has_targs = true
            t_lt = j
            t_gt = p - 1
            p = j
        }
    }
    StrBuf callee
    StrBuf recv
    nc_sb_init(&callee)
    nc_sb_init(&recv)
    p = lcx_read_id_back(ln, p, &callee)
    p = lcx_skip_ws_back(ln, p)
    if (p > 0 && ln[p - 1] == '.') {
        lcx_read_id_back(ln, p - 1, &recv)
    } else if (p >= 2 && ln[p - 2] == '-' && ln[p - 1] == '>') {
        lcx_read_id_back(ln, p - 2, &recv)
    }

    const AstDecl *fdecl = nil
    if (recv.len > 0) {
        const char *rs = nc_sb_cstr(&recv)
        const char *own = nil
        if (strcmp(rs, "self") == 0 && encl != nil &&
            encl->owner_type != nil) {
            own = encl->owner_type
        } else if (nc_lsp_find_type_decl(an, rs) != nil) {
            own = rs
        } else {
            own = nc_lsp_type_name(lcx_var_type(an, encl, rs, line1))
        }
        if (own != nil) fdecl = lcx_find_func(an, own, nc_sb_cstr(&callee))
    } else if (callee.len > 0) {
        fdecl = lcx_find_func(an, nil, nc_sb_cstr(&callee))
    }

    bool ok = false
    if (fdecl != nil) {
        usize pi = arg_idx
        if (named.len > 0) {
            for (usize j = 0; j < fdecl->param_count; ++j) {
                if (fdecl->params[j].name != nil &&
                    strcmp(fdecl->params[j].name, nc_sb_cstr(&named)) == 0) {
                    pi = j
                    break
                }
            }
        }
        if (pi < fdecl->param_count) {
            const AstType *pty = fdecl->params[pi].ty
            const char *pn = nc_lsp_type_name(pty)
            const AstDecl *td = nc_lsp_find_type_decl(an, pn)
            if (lcx_is_enum_decl(td)) {
                nc_sb_clear(owner_out)
                nc_sb_append(owner_out, td->name)
                ok = true
            } else if (has_targs && pn != nil) {
                StrBuf ta
                nc_sb_init(&ta)
                for (usize ti = 0; ti < fdecl->type_param_count; ++ti) {
                    if (strcmp(pn, fdecl->type_params[ti]) != 0) continue
                    lcx_extract_nth_targ(ln, t_lt, t_gt, ti, &ta)
                    const AstDecl *et =
                        nc_lsp_find_type_decl(an, nc_sb_cstr(&ta))
                    if (lcx_is_enum_decl(et)) {
                        nc_sb_clear(owner_out)
                        nc_sb_append(owner_out, et->name)
                        ok = true
                    }
                    break
                }
                nc_sb_free(&ta)
            }
        }
    }
    nc_sb_free(&named)
    nc_sb_free(&callee)
    nc_sb_free(&recv)
    return ok
}

static bool lcx_infer_struct_lit(const LspAnalysis *an, const char *ln,
                                 usize dot_pos, StrBuf *owner_out) {
    usize p = lcx_skip_ws_back(ln, dot_pos)
    if (p == 0 || (ln[p - 1] != '{' && ln[p - 1] != ',')) return false
    i32 cdep = 0
    isize open_b = -1
    for (usize i = p; i > 0; --i) {
        char ch = ln[i - 1]
        if (ch == '}') cdep += 1
        else if (ch == '{') {
            if (cdep == 0) { open_b = (isize)(i - 1); break }
            cdep -= 1
        }
    }
    if (open_b < 0) return false
    usize h = lcx_skip_ws_back(ln, (usize)open_b)
    if (h > 0 && ln[h - 1] == '>') {
        i32 ad = 1
        usize j = h - 1
        while (j > 0 && ad > 0) {
            j -= 1
            if (ln[j] == '>') ad += 1
            else if (ln[j] == '<') ad -= 1
        }
        if (ad == 0) h = j
    }
    StrBuf tname
    nc_sb_init(&tname)
    lcx_read_id_back(ln, h, &tname)
    const AstDecl *td = nc_lsp_find_type_decl(an, nc_sb_cstr(&tname))
    bool ok = (td != nil && td->field_count > 0)
    if (ok) {
        nc_sb_clear(owner_out)
        nc_sb_append(owner_out, td->name)
    }
    nc_sb_free(&tname)
    return ok
}

static bool lcx_infer_switch(const LspAnalysis *an, const AstDecl *encl,
                             const char *src, usize abs_pos, u32 line1,
                             StrBuf *owner_out) {
    i32 cdep = 0
    isize open_b = -1
    for (usize i = abs_pos; i > 0; --i) {
        char ch = src[i - 1]
        if (ch == '}') cdep += 1
        else if (ch == '{') {
            if (cdep == 0) { open_b = (isize)(i - 1); break }
            cdep -= 1
        }
    }
    if (open_b < 0) return false
    usize p = (usize)open_b
    while (p > 0 && (src[p - 1] == ' ' || src[p - 1] == '\t' ||
                     src[p - 1] == '\n' || src[p - 1] == '\r')) p -= 1
    if (p == 0 || src[p - 1] != ')') return false
    i32 pd = 1
    usize op = p - 1
    while (op > 0 && pd > 0) {
        op -= 1
        if (src[op] == ')') pd += 1
        else if (src[op] == '(') pd -= 1
    }
    if (pd != 0) return false
    StrBuf kw
    StrBuf var
    nc_sb_init(&kw)
    nc_sb_init(&var)
    lcx_read_id_back(src, op, &kw)
    lcx_read_id_back(src, p - 1, &var)
    bool ok = false
    if (strcmp(nc_sb_cstr(&kw), "switch") == 0 && var.len > 0) {
        const char *tn =
            nc_lsp_type_name(lcx_var_type(an, encl, nc_sb_cstr(&var), line1))
        const AstDecl *td = nc_lsp_find_type_decl(an, tn)
        if (lcx_is_enum_decl(td)) {
            nc_sb_clear(owner_out)
            nc_sb_append(owner_out, td->name)
            ok = true
        }
    }
    nc_sb_free(&kw)
    nc_sb_free(&var)
    return ok
}

bool nc_lsp_infer_dot_target(const LspDoc *doc, const LspAnalysis *an,
                             u32 line0, usize dot_pos, StrBuf *owner_out,
                             bool *is_fields_out, bool *is_fail_out) {
    nc_sb_clear(owner_out)
    *is_fields_out = false
    *is_fail_out = false
    usize ls = 0
    usize le = 0
    if (!nc_lsp_find_line(doc->text, doc->len, line0, &ls, &le)) return false
    const char *ln = doc->text + ls
    u32 line1 = line0 + 1
    const AstDecl *encl = nc_lsp_find_enclosing(an, line1)

    usize p = lcx_skip_ws_back(ln, dot_pos)
    StrBuf tok
    nc_sb_init(&tok)
    lcx_read_id_back(ln, p, &tok)
    if (strcmp(nc_sb_cstr(&tok), "fail") == 0) {
        *is_fail_out = true
        nc_sb_free(&tok)
        return true
    }
    if (strcmp(nc_sb_cstr(&tok), "return") == 0 && encl != nil) {
        const char *rn = nc_lsp_type_name(encl->ty)
        const AstDecl *td = nc_lsp_find_type_decl(an, rn)
        if (lcx_is_enum_decl(td)) {
            nc_sb_append(owner_out, td->name)
            nc_sb_free(&tok)
            return true
        }
    }
    nc_sb_free(&tok)

    if (p >= 2 && ln[p - 2] == '=' && ln[p - 1] == '>' && encl != nil) {
        const char *rn = nc_lsp_type_name(encl->ty)
        const AstDecl *td = nc_lsp_find_type_decl(an, rn)
        if (lcx_is_enum_decl(td)) {
            nc_sb_append(owner_out, td->name)
            return true
        }
    }

    if (lcx_infer_call(an, encl, ln, dot_pos, line1, owner_out)) return true

    if (lcx_infer_struct_lit(an, ln, dot_pos, owner_out)) {
        *is_fields_out = true
        return true
    }

    if ((p >= 2 && ((ln[p - 2] == '=' && ln[p - 1] == '=') ||
                    (ln[p - 2] == '!' && ln[p - 1] == '='))) ||
        (p >= 1 && ln[p - 1] == '=' &&
         (p < 2 || (ln[p - 2] != '<' && ln[p - 2] != '>' &&
                    ln[p - 2] != '=')))) {
        usize op_s = ((p >= 2 && (ln[p - 2] == '=' || ln[p - 2] == '!')) ?
            (p - 2) : (p - 1))
        StrBuf lhs
        StrBuf lty
        nc_sb_init(&lhs)
        nc_sb_init(&lty)
        usize lp = lcx_read_id_back(ln, op_s, &lhs)
        const char *tn =
            nc_lsp_type_name(lcx_var_type(an, encl, nc_sb_cstr(&lhs), line1))
        const AstDecl *td = nc_lsp_find_type_decl(an, tn)
        if (td == nil) {
            lcx_read_id_back(ln, lp, &lty)
            td = nc_lsp_find_type_decl(an, nc_sb_cstr(&lty))
        }
        bool ok = lcx_is_enum_decl(td)
        if (ok) nc_sb_append(owner_out, td->name)
        nc_sb_free(&lhs)
        nc_sb_free(&lty)
        if (ok) return true
    }

    return lcx_infer_switch(an, encl, doc->text, ls + dot_pos, line1,
                            owner_out)
}
