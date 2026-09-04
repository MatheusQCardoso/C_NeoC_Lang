/* NeoC self-hosted lexer literal scanners */

include "lexer"

struct LitBuf {
    char[256] stack
    char *data
    usize len
    usize cap
}

static void nc_lb_init(LitBuf *b) {
    b->data = b->stack
    b->len = 0
    b->cap = 256
    b->data[0] = '\0'
}

static void nc_lb_free(LitBuf *b) {
    if (b->data != b->stack) free(b->data)
}

static void nc_lb_push(LitBuf *b, char c) {
    if (b->len + 1 >= b->cap) {
        usize ncap = b->cap * 2
        char *nd = nil
        if (b->data == b->stack) {
            nd = (char *)malloc(ncap)
            if (nd != nil) memcpy(nd, b->stack, b->len)
        } else {
            nd = (char *)realloc(b->data, ncap)
        }
        if (nd == nil) {
            fprintf(stderr, "neoc: fatal: out of memory in lexer\n")
            exit(1)
        }
        b->data = nd
        b->cap = ncap
    }
    b->data[b->len] = c
    b->len += 1
    b->data[b->len] = '\0'
}

void nc_lex_scan_number(Lexer *l, TokenList *out) {
    SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                      .col = l->col, .len = 1 }
    LitBuf sb
    nc_lb_init(&sb)
    bool is_float = false
    bool is_hex = false

    char c = nc_lex_peek(l, 0)
    if (c == '0') {
        char n = nc_lex_peek(l, 1)
        if (n == 'x' || n == 'X') {
            is_hex = true
            nc_lb_push(&sb, nc_lex_advance(l))
            nc_lb_push(&sb, nc_lex_advance(l))
        } else if (n == 'b' || n == 'B') {
            nc_lb_push(&sb, nc_lex_advance(l))
            nc_lb_push(&sb, nc_lex_advance(l))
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
        if (is_hex ? isxdigit((u8)c) : isdigit((u8)c)) {
            nc_lb_push(&sb, nc_lex_advance(l))
            continue
        }
        if (c == '.' && nc_lex_peek(l, 1) != '.' &&
            nc_lex_peek(l, 1) != '<' && !is_float) {
            is_float = true
            nc_lb_push(&sb, nc_lex_advance(l))
            continue
        }
        if ((!is_hex && (c == 'e' || c == 'E')) ||
            (is_hex && (c == 'p' || c == 'P'))) {
            is_float = true
            nc_lb_push(&sb, nc_lex_advance(l))
            char sgn = nc_lex_peek(l, 0)
            if (sgn == '+' || sgn == '-') {
                nc_lb_push(&sb, nc_lex_advance(l))
            }
            continue
        }
        break
    }

    while (l->pos < l->len) {
        char s = nc_lex_peek(l, 0)
        if (isalnum((u8)s)) {
            if ((s == 'f' || s == 'F') && !is_hex) is_float = true
            nc_lb_push(&sb, nc_lex_advance(l))
        } else {
            break
        }
    }

    char *copy = nc_arena_strdup(l->arena, sb.data, sb.len)
    loc.len = (u32)(sb.len ? sb.len : 1)
    nc_lex_push_tok(l, out, is_float ? .TOK_FLOAT : .TOK_INT,
                    loc, copy, sb.len)
    nc_lb_free(&sb)
}

static void nc_trim_multiline(const LitBuf *sb, Arena *arena,
                              char **out_ptr, usize *out_len) {
    const char *s = sb->data
    usize len = sb->len
    if (len > 0 && s[0] == '\n') {
        s += 1
        len -= 1
    }

    bool has_min = false
    usize min_indent = 0
    usize i = 0
    while (i < len) {
        usize ls = i
        while (i < len && (s[i] == ' ' || s[i] == '\t')) i += 1
        if (i < len && s[i] != '\n') {
            usize ind = i - ls
            if (!has_min || ind < min_indent) {
                min_indent = ind
                has_min = true
            }
        }
        while (i < len && s[i] != '\n') i += 1
        if (i < len && s[i] == '\n') i += 1
    }

    LitBuf out
    nc_lb_init(&out)
    i = 0
    while (i < len) {
        usize skip = 0
        while (skip < min_indent && i + skip < len &&
               (s[i + skip] == ' ' || s[i + skip] == '\t')) {
            skip += 1
        }
        i += skip
        while (i < len && s[i] != '\n') nc_lb_push(&out, s[i++])
        if (i < len && s[i] == '\n') nc_lb_push(&out, s[i++])
    }

    usize olen = out.len
    if (olen > 0 && out.data[olen - 1] == '\n') olen -= 1
    *out_ptr = nc_arena_strdup(arena, out.data, olen)
    *out_len = olen
    nc_lb_free(&out)
}

static void nc_scan_esc(Lexer *l, LitBuf *sb) {
    nc_lb_push(sb, nc_lex_advance(l))
    if (l->pos < l->len) {
        nc_lb_push(sb, nc_lex_advance(l))
    }
}

void nc_lex_scan_string(Lexer *l, TokenList *out, bool is_wide,
                        bool is_raw, bool is_multi, bool is_interp_cont) {
    SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                      .col = l->col, .len = 1 }
    LitBuf sb
    nc_lb_init(&sb)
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
                char *trimmed = nil
                usize tlen = 0
                nc_trim_multiline(&sb, l->arena, &trimmed, &tlen)
                nc_lex_push_tok(l, out, .TOK_STRING, loc, trimmed, tlen)
                nc_lb_free(&sb)
                return
            }
            nc_lb_push(&sb, nc_lex_advance(l))
            continue
        }
        if (is_raw) {
            if (c == '"') {
                nc_lex_advance(l)
                char *copy = nc_arena_strdup(l->arena, sb.data, sb.len)
                loc.len = (u32)(sb.len + 2)
                nc_lex_push_tok(l, out, .TOK_RAW_STRING, loc, copy, sb.len)
                nc_lb_free(&sb)
                return
            }
            nc_lb_push(&sb, nc_lex_advance(l))
            continue
        }
        if (c == '\\' && nc_lex_peek(l, 1) == '$') {
            nc_lex_advance(l)
            nc_lb_push(&sb, nc_lex_advance(l))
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
            char *copy = nc_arena_strdup(l->arena, sb.data, sb.len)
            TokenKind k = .TOK_INTERP_START
            if (is_wide) {
                k = is_interp_cont ? .TOK_WINTERP_MID : .TOK_WINTERP_START
            } else if (is_interp_cont) {
                k = .TOK_INTERP_MID
            }
            nc_lex_push_tok(l, out, k, loc, copy, sb.len)
            nc_lb_free(&sb)
            return
        }
        if (c == '"') {
            nc_lex_advance(l)
            char *copy = nc_arena_strdup(l->arena, sb.data, sb.len)
            TokenKind k = is_wide ? .TOK_WSTRING : .TOK_STRING
            if (is_interp_cont) {
                k = is_wide ? .TOK_WINTERP_END : .TOK_INTERP_END
            }
            loc.len = (u32)(sb.len + 2)
            nc_lex_push_tok(l, out, k, loc, copy, sb.len)
            nc_lb_free(&sb)
            return
        }
        if (c == '\n' || c == '\r') break
        nc_lb_push(&sb, nc_lex_advance(l))
    }

    nc_diag_error(l->diag, loc, "unterminated string literal")
    nc_lb_free(&sb)
}

void nc_lex_scan_char(Lexer *l, TokenList *out, bool is_wide) {
    SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                      .col = l->col, .len = 1 }
    LitBuf sb
    nc_lb_init(&sb)
    nc_lex_advance(l)
    while (l->pos < l->len) {
        char c = nc_lex_peek(l, 0)
        if (c == '\\') {
            nc_scan_esc(l, &sb)
            continue
        }
        if (c == '\'') {
            nc_lex_advance(l)
            char *copy = nc_arena_strdup(l->arena, sb.data, sb.len)
            loc.len = (u32)(sb.len + 2)
            nc_lex_push_tok(l, out, is_wide ? .TOK_WCHAR : .TOK_CHAR,
                            loc, copy, sb.len)
            nc_lb_free(&sb)
            return
        }
        if (c == '\n' || c == '\r') break
        nc_lb_push(&sb, nc_lex_advance(l))
    }
    nc_diag_error(l->diag, loc, "unterminated character literal")
    nc_lb_free(&sb)
}
