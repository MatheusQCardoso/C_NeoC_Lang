/* NeoC self-hosted parser common helpers */

include "parser"

const Token *nc_p_peek(const Parser *p, usize ahead) {
    usize idx = p->pos + ahead
    if (idx >= p->count) {
        return &p->toks[p->count - 1]
    }
    return &p->toks[idx]
}

const Token *nc_p_cur(const Parser *p) {
    return nc_p_peek(p, 0)
}

const Token *nc_p_advance(Parser *p) {
    const Token *t = nc_p_cur(p)
    if (p->pos + 1 < p->count) {
        p->pos += 1
    }
    return t
}

bool nc_p_check(const Parser *p, TokenKind k) {
    return nc_p_cur(p)->kind == k
}

bool nc_p_match(Parser *p, TokenKind k) {
    if (nc_p_check(p, k)) {
        nc_p_advance(p)
        return true
    }
    return false
}

const Token *nc_p_expect(Parser *p, TokenKind k, const char *what) {
    if (nc_p_check(p, k)) {
        return nc_p_advance(p)
    }
    StrBuf sb
    nc_sb_init(&sb)
    nc_sb_printf(&sb, "expected %s", what)
    nc_diag_error(p->diag, nc_p_cur(p)->loc, nc_sb_cstr(&sb))
    nc_sb_free(&sb)
    return nc_p_cur(p)
}

static bool nc_is_soft_name_kw(TokenKind k) {
    switch (k) {
        case .TOK_KW_I8: case .TOK_KW_I16: case .TOK_KW_I32:
        case .TOK_KW_I64: case .TOK_KW_U8: case .TOK_KW_U16:
        case .TOK_KW_U32: case .TOK_KW_U64: case .TOK_KW_ISIZE:
        case .TOK_KW_USIZE: case .TOK_KW_F32: case .TOK_KW_F64:
        case .TOK_KW_STR: case .TOK_KW_WSTR: case .TOK_KW_WCHAR:
        case .TOK_KW_GUARD:
            return true
        default:
            return false
    }
}

const Token *nc_p_expect_name(Parser *p, const char *what) {
    const Token *t = nc_p_cur(p)
    if (t->kind == .TOK_IDENT || nc_is_soft_name_kw(t->kind)) {
        return nc_p_advance(p)
    }
    StrBuf sb
    nc_sb_init(&sb)
    nc_sb_printf(&sb, "expected %s", what)
    nc_diag_error(p->diag, t->loc, nc_sb_cstr(&sb))
    nc_sb_free(&sb)
    return t
}

bool nc_p_is_prim_owner_kw(TokenKind k) {
    switch (k) {
        case .TOK_KW_I8: case .TOK_KW_I16: case .TOK_KW_I32:
        case .TOK_KW_I64: case .TOK_KW_U8: case .TOK_KW_U16:
        case .TOK_KW_U32: case .TOK_KW_U64: case .TOK_KW_ISIZE:
        case .TOK_KW_USIZE: case .TOK_KW_F32: case .TOK_KW_F64:
        case .TOK_KW_BOOL: case .TOK_KW_CHAR: case .TOK_KW_WCHAR:
        case .TOK_KW_STR: case .TOK_KW_WSTR:
            return true
        default:
            return false
    }
}

AstExpr *nc_p_try_prim_owner_expr(Parser *p) {
    const Token *t = nc_p_cur(p)
    if (nc_p_is_prim_owner_kw(t->kind) &&
        nc_p_peek(p, 1)->kind == .TOK_DOT) {
        nc_p_advance(p)
        AstExpr *e = nc_p_alloc_expr(p, .EX_IDENT, t->loc)
        e->text = t->text
        e->text_len = t->len
        return e
    }
    return nil
}

void nc_p_skip_nl(Parser *p) {
    while (nc_p_check(p, .TOK_NEWLINE)) {
        nc_p_advance(p)
    }
}

bool nc_p_at_term(const Parser *p) {
    TokenKind k = nc_p_cur(p)->kind
    return k == .TOK_NEWLINE || k == .TOK_SEMI || k == .TOK_RBRACE ||
           k == .TOK_EOF
}

void nc_p_expect_term(Parser *p) {
    if (nc_p_match(p, .TOK_SEMI) || nc_p_match(p, .TOK_NEWLINE)) {
        return
    }
    if (nc_p_check(p, .TOK_RBRACE) || nc_p_check(p, .TOK_EOF)) {
        return
    }
    nc_diag_error(p->diag, nc_p_cur(p)->loc, "expected ';' or newline")
}

AstDecl *nc_p_alloc_decl(Parser *p, DeclKind kind, SourceLoc loc) {
    AstDecl *d = (AstDecl *)nc_arena_alloc_zero(p->arena, sizeof(AstDecl))
    d->kind = kind
    d->loc = loc
    d->file_id = p->file_id
    return d
}

void nc_p_prescan_types(Parser *p) {
    static const char *builtin_types[33] = {
        "size_t", "ptrdiff_t", "time_t", "clock_t", "FILE", "wchar_t",
        "sig_atomic_t", "max_align_t", "jmp_buf", "int8_t", "int16_t",
        "int32_t", "int64_t", "uint8_t", "uint16_t", "uint32_t",
        "uint64_t", "intptr_t", "uintptr_t", "pthread_t",
        "pthread_mutex_t", "pthread_cond_t", "pthread_attr_t",
        "va_list", "DIR", "pid_t", "LARGE_INTEGER",
        "WIN32_FIND_DATAA", "HANDLE", "socklen_t", "SOCKET",
        "WSADATA", "DWORD"
    }
    for (usize i = 0; i < 33; ++i) {
        nc_p_register_type(p, nc_intern_cstr(p->intern, builtin_types[i]))
    }
    for (usize i = 0; i + 1 < p->count; ++i) {
        TokenKind k = p->toks[i].kind
        if (k == .TOK_KW_TAGGED && i + 2 < p->count &&
            p->toks[i + 1].kind == .TOK_KW_UNION &&
            p->toks[i + 2].kind == .TOK_IDENT) {
            nc_p_register_type(p, p->toks[i + 2].text)
        } else if ((k == .TOK_KW_STRUCT || k == .TOK_KW_UNION ||
                    k == .TOK_KW_ENUM) &&
                   p->toks[i + 1].kind == .TOK_IDENT) {
            nc_p_register_type(p, p->toks[i + 1].text)
        } else if (k == .TOK_KW_TYPEDEF) {
            usize j = i + 1
            const char *last = nil
            while (j < p->count && p->toks[j].kind != .TOK_SEMI &&
                   p->toks[j].kind != .TOK_NEWLINE &&
                   p->toks[j].kind != .TOK_EOF) {
                if (p->toks[j].kind == .TOK_IDENT) {
                    last = p->toks[j].text
                }
                if (p->toks[j].kind == .TOK_LBRACE) {
                    i32 dep = 1
                    j += 1
                    while (j < p->count && dep > 0) {
                        if (p->toks[j].kind == .TOK_LBRACE) dep += 1
                        else if (p->toks[j].kind == .TOK_RBRACE) dep -= 1
                        j += 1
                    }
                    continue
                }
                j += 1
            }
            if (last != nil) nc_p_register_type(p, last)
        }
    }
}

const Token *nc_p_expect_member_name(Parser *p, const char *what) {
    TokenKind k = nc_p_cur(p)->kind
    if (k == .TOK_IDENT || k == .TOK_KW_MAP || k == .TOK_KW_ANY) {
        return nc_p_advance(p)
    }
    return nc_p_expect(p, .TOK_IDENT, what)
}
