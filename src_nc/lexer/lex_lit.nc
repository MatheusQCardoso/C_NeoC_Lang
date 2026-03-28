/* NeoC self-hosted lexer literal scanners */

include "lexer"

void nc_lex_scan_number(Lexer *l, TokenList *out) {
    SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                      .col = l->col, .len = 1 }
    StrBuf sb
    nc_sb_init(&sb)
    bool is_float = false
    bool is_hex = false

    char c = nc_lex_peek(l, 0)
    if (c == '0') {
        char n = nc_lex_peek(l, 1)
        if (n == 'x' || n == 'X') {
            is_hex = true
            nc_sb_append_c(&sb, nc_lex_advance(l))
            nc_sb_append_c(&sb, nc_lex_advance(l))
        } else if (n == 'b' || n == 'B') {
            nc_sb_append_c(&sb, nc_lex_advance(l))
            nc_sb_append_c(&sb, nc_lex_advance(l))
        }
    }

    while (l->pos < l->len) {
        c = nc_lex_peek(l, 0)
        if (c == '_') {
            char n = nc_lex_peek(l, 1)
            if (n == 'u' || n == 'i' || n == 'f') {
                nc_lex_advance(l)
                break
            }
            nc_lex_advance(l)
            continue
        }
        if (isxdigit((u8)c)) {
            nc_sb_append_c(&sb, nc_lex_advance(l))
            continue
        }
        if (c == '.' && nc_lex_peek(l, 1) != '.' &&
            nc_lex_peek(l, 1) != '<' && !is_float) {
            is_float = true
            nc_sb_append_c(&sb, nc_lex_advance(l))
            continue
        }
        if ((!is_hex && (c == 'e' || c == 'E')) ||
            (is_hex && (c == 'p' || c == 'P'))) {
            is_float = true
            nc_sb_append_c(&sb, nc_lex_advance(l))
            char sgn = nc_lex_peek(l, 0)
            if (sgn == '+' || sgn == '-') {
                nc_sb_append_c(&sb, nc_lex_advance(l))
            }
            continue
        }
        break
    }

    while (l->pos < l->len) {
        char s = nc_lex_peek(l, 0)
        if (isalnum((u8)s)) {
            if ((s == 'f' || s == 'F') && !is_hex) is_float = true
            nc_sb_append_c(&sb, nc_lex_advance(l))
        } else {
            break
        }
    }

    char *copy = nc_arena_strdup(l->arena, nc_sb_cstr(&sb), sb.len)
    loc.len = (u32)(sb.len ? sb.len : 1)
    nc_lex_push_tok(l, out, is_float ? .TOK_FLOAT : .TOK_INT,
                    loc, copy, sb.len)
    nc_sb_free(&sb)
}

static void nc_scan_esc(Lexer *l, StrBuf *sb) {
    nc_sb_append_c(sb, nc_lex_advance(l))
    if (l->pos < l->len) {
        nc_sb_append_c(sb, nc_lex_advance(l))
    }
}

void nc_lex_scan_string(Lexer *l, TokenList *out, bool is_wide,
                        bool is_raw, bool is_multi, bool is_interp_cont) {
    SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                      .col = l->col, .len = 1 }
    StrBuf sb
    nc_sb_init(&sb)
    if (!is_interp_cont) {
        nc_lex_advance(l)
        if (is_multi) {
            nc_lex_advance(l)
            nc_lex_advance(l)
        }
    }

    while (l->pos < l->len) {
        char c = nc_lex_peek(l, 0)
        if (is_multi) {
            if (c == '"' && nc_lex_peek(l, 1) == '"' &&
                nc_lex_peek(l, 2) == '"') {
                nc_lex_advance(l)
                nc_lex_advance(l)
                nc_lex_advance(l)
                char *copy = nc_arena_strdup(l->arena, nc_sb_cstr(&sb), sb.len)
                nc_lex_push_tok(l, out, .TOK_STRING, loc, copy, sb.len)
                nc_sb_free(&sb)
                return
            }
            nc_sb_append_c(&sb, nc_lex_advance(l))
            continue
        }
        if (is_raw) {
            if (c == '"') {
                nc_lex_advance(l)
                char *copy = nc_arena_strdup(l->arena, nc_sb_cstr(&sb), sb.len)
                loc.len = (u32)(sb.len + 2)
                nc_lex_push_tok(l, out, .TOK_RAW_STRING, loc, copy, sb.len)
                nc_sb_free(&sb)
                return
            }
            nc_sb_append_c(&sb, nc_lex_advance(l))
            continue
        }
        if (c == '\\' && nc_lex_peek(l, 1) == '$') {
            nc_lex_advance(l)
            nc_sb_append_c(&sb, nc_lex_advance(l))
            continue
        }
        if (c == '\\') {
            nc_scan_esc(l, &sb)
            continue
        }
        if (c == '$' && nc_lex_peek(l, 1) == '{') {
            nc_lex_advance(l)
            nc_lex_advance(l)
            if (l->interp_top + 1 < 32) {
                l->interp_top += 1
                l->interp_stack[l->interp_top].is_wide = is_wide
                l->interp_stack[l->interp_top].brace_depth = 0
            } else {
                nc_diag_error(l->diag, loc, "interpolation too deep")
            }
            char *copy = nc_arena_strdup(l->arena, nc_sb_cstr(&sb), sb.len)
            TokenKind k = .TOK_INTERP_START
            if (is_wide) {
                k = is_interp_cont ? .TOK_WINTERP_MID : .TOK_WINTERP_START
            } else if (is_interp_cont) {
                k = .TOK_INTERP_MID
            }
            nc_lex_push_tok(l, out, k, loc, copy, sb.len)
            nc_sb_free(&sb)
            return
        }
        if (c == '"') {
            nc_lex_advance(l)
            char *copy = nc_arena_strdup(l->arena, nc_sb_cstr(&sb), sb.len)
            TokenKind k = is_wide ? .TOK_WSTRING : .TOK_STRING
            if (is_interp_cont) {
                k = is_wide ? .TOK_WINTERP_END : .TOK_INTERP_END
            }
            loc.len = (u32)(sb.len + 2)
            nc_lex_push_tok(l, out, k, loc, copy, sb.len)
            nc_sb_free(&sb)
            return
        }
        if (c == '\n' || c == '\r') break
        nc_sb_append_c(&sb, nc_lex_advance(l))
    }

    nc_diag_error(l->diag, loc, "unterminated string literal")
    nc_sb_free(&sb)
}

void nc_lex_scan_char(Lexer *l, TokenList *out, bool is_wide) {
    SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                      .col = l->col, .len = 1 }
    StrBuf sb
    nc_sb_init(&sb)
    nc_lex_advance(l)
    while (l->pos < l->len) {
        char c = nc_lex_peek(l, 0)
        if (c == '\\') {
            nc_scan_esc(l, &sb)
            continue
        }
        if (c == '\'') {
            nc_lex_advance(l)
            char *copy = nc_arena_strdup(l->arena, nc_sb_cstr(&sb), sb.len)
            loc.len = (u32)(sb.len + 2)
            nc_lex_push_tok(l, out, is_wide ? .TOK_WCHAR : .TOK_CHAR,
                            loc, copy, sb.len)
            nc_sb_free(&sb)
            return
        }
        if (c == '\n' || c == '\r') break
        nc_sb_append_c(&sb, nc_lex_advance(l))
    }
    nc_diag_error(l->diag, loc, "unterminated character literal")
    nc_sb_free(&sb)
}
