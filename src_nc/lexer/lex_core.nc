/* NeoC self-hosted core lexer */

include "lexer"
include "lex_lit"

struct KwPair {
    const char *name
    TokenKind kind
}

TokenKind nc_lex_lookup_kw(const char *s, usize len) {
    static const KwPair tbl[81] = {
        { "auto", .TOK_KW_AUTO }, { "break", .TOK_KW_BREAK },
        { "case", .TOK_KW_CASE }, { "char", .TOK_KW_CHAR },
        { "const", .TOK_KW_CONST }, { "continue", .TOK_KW_CONTINUE },
        { "default", .TOK_KW_DEFAULT }, { "do", .TOK_KW_DO },
        { "double", .TOK_KW_DOUBLE }, { "else", .TOK_KW_ELSE },
        { "enum", .TOK_KW_ENUM }, { "extern", .TOK_KW_EXTERN },
        { "float", .TOK_KW_FLOAT }, { "for", .TOK_KW_FOR },
        { "goto", .TOK_KW_GOTO }, { "if", .TOK_KW_IF },
        { "inline", .TOK_KW_INLINE }, { "int", .TOK_KW_INT },
        { "long", .TOK_KW_LONG }, { "register", .TOK_KW_REGISTER },
        { "restrict", .TOK_KW_RESTRICT }, { "return", .TOK_KW_RETURN },
        { "short", .TOK_KW_SHORT }, { "signed", .TOK_KW_SIGNED },
        { "sizeof", .TOK_KW_SIZEOF }, { "static", .TOK_KW_STATIC },
        { "struct", .TOK_KW_STRUCT }, { "switch", .TOK_KW_SWITCH },
        { "typedef", .TOK_KW_TYPEDEF }, { "union", .TOK_KW_UNION },
        { "unsigned", .TOK_KW_UNSIGNED }, { "void", .TOK_KW_VOID },
        { "volatile", .TOK_KW_VOLATILE }, { "while", .TOK_KW_WHILE },
        { "_Atomic", .TOK_KW_ATOMIC }, { "_Complex", .TOK_KW_COMPLEX },
        { "_Noreturn", .TOK_KW_NORETURN }, { "_Alignas", .TOK_KW_ALIGNAS_C },
        { "_Alignof", .TOK_KW_ALIGNOF_C },
        { "_Static_assert", .TOK_KW_STATIC_ASSERT_C },
        { "_Thread_local", .TOK_KW_THREAD_LOCAL_C },
        { "_Bool", .TOK_KW_BOOL_C },
        { "include", .TOK_KW_INCLUDE },
        { "i8", .TOK_KW_I8 }, { "i16", .TOK_KW_I16 },
        { "i32", .TOK_KW_I32 }, { "i64", .TOK_KW_I64 },
        { "u8", .TOK_KW_U8 }, { "u16", .TOK_KW_U16 },
        { "u32", .TOK_KW_U32 }, { "u64", .TOK_KW_U64 },
        { "isize", .TOK_KW_ISIZE }, { "usize", .TOK_KW_USIZE },
        { "f32", .TOK_KW_F32 }, { "f64", .TOK_KW_F64 },
        { "bool", .TOK_KW_BOOL }, { "wchar", .TOK_KW_WCHAR },
        { "str", .TOK_KW_STR }, { "wstr", .TOK_KW_WSTR },
        { "true", .TOK_KW_TRUE }, { "false", .TOK_KW_FALSE },
        { "fn", .TOK_KW_FN },
        { "fail", .TOK_KW_FAIL }, { "catch", .TOK_KW_CATCH },
        { "defer", .TOK_KW_DEFER }, { "guard", .TOK_KW_GUARD },
        { "in", .TOK_KW_IN }, { "tagged", .TOK_KW_TAGGED },
        { "packed", .TOK_KW_PACKED }, { "alignas", .TOK_KW_ALIGNAS },
        { "alignof", .TOK_KW_ALIGNOF },
        { "static_assert", .TOK_KW_STATIC_ASSERT },
        { "thread_local", .TOK_KW_THREAD_LOCAL }, { "as", .TOK_KW_AS },
        { "bitcast", .TOK_KW_BITCAST }, { "uninit", .TOK_KW_UNINIT },
        { "comptime", .TOK_KW_COMPTIME }, { "typeof", .TOK_KW_TYPEOF },
        { "nameof", .TOK_KW_NAMEOF }, { "typeinfo", .TOK_KW_TYPEINFO },
        { "embed", .TOK_KW_EMBED },
    }
    for (usize i = 0; i < 81; ++i) {
        if (strlen(tbl[i].name) == len &&
            memcmp(tbl[i].name, s, len) == 0) {
            return tbl[i].kind
        }
    }
    if (len == 4 && memcmp(s, "test", 4) == 0) return .TOK_KW_TEST
    if (len == 4 && memcmp(s, "todo", 4) == 0) return .TOK_KW_TODO
    if (len == 3 && memcmp(s, "map", 3) == 0) return .TOK_KW_MAP
    if (len == 5 && memcmp(s, "Error", 5) == 0) return .TOK_KW_ERROR_TYPE
    if (len == 6 && memcmp(s, "String", 6) == 0) return .TOK_KW_STRING_TYPE
    if (len == 3 && memcmp(s, "any", 3) == 0) return .TOK_KW_ANY
    return .TOK_IDENT
}

char nc_lex_peek(const Lexer *l, usize ahead) {
    usize idx = l->pos + ahead
    if (idx >= l->len) return '\0'
    return l->src[idx]
}

char nc_lex_advance(Lexer *l) {
    if (l->pos >= l->len) return '\0'
    char c = l->src[l->pos]
    l->pos += 1
    if (c == '\r') {
        if (l->pos < l->len && l->src[l->pos] == '\n') l->pos += 1
        l->line += 1
        l->col = 1
        l->at_line_start = true
        return '\n'
    }
    if (c == '\n') {
        l->line += 1
        l->col = 1
        l->at_line_start = true
        return '\n'
    }
    l->col += 1
    if (c != ' ' && c != '\t') l->at_line_start = false
    return c
}

void nc_lex_push_tok(Lexer *l, TokenList *out, TokenKind kind,
                     SourceLoc loc, const char *text, usize len) {
    if (out->count == out->cap) {
        usize ncap = out->cap ? out->cap * 2 : 128
        Token *nt = (Token *)nc_arena_alloc(l->arena, ncap * sizeof(Token))
        if (out->count > 0) {
            memcpy(nt, out->items, out->count * sizeof(Token))
        }
        out->items = nt
        out->cap = ncap
    }
    out->items[out->count] = Token{ .kind = kind, .loc = loc,
                                    .text = text, .len = len }
    out->count += 1
    if (kind != .TOK_NEWLINE) l->prev_kind = kind
}

static bool nc_is_cont(TokenKind k) {
    switch (k) {
        case .TOK_PLUS: case .TOK_MINUS: case .TOK_STAR: case .TOK_SLASH:
        case .TOK_PERCENT: case .TOK_EQ: case .TOK_EQEQ: case .TOK_BANGEQ:
        case .TOK_LT: case .TOK_LTEQ: case .TOK_GT: case .TOK_GTEQ:
        case .TOK_AMP: case .TOK_PIPE: case .TOK_CARET: case .TOK_AMPAMP:
        case .TOK_PIPEPIPE: case .TOK_COMMA: case .TOK_DOT: case .TOK_ARROW:
        case .TOK_FATARROW: case .TOK_QUESTION: case .TOK_QQUESTION:
        case .TOK_LPAREN: case .TOK_LBRACKET: case .TOK_LBRACE:
        case .TOK_NEWLINE: case .TOK_SEMI: case .TOK_EOF:
            return true
        default:
            return false
    }
}

static void nc_skip_ws_comments(Lexer *l, TokenList *out) {
    while (l->pos < l->len) {
        char c = nc_lex_peek(l, 0)
        if (c == ' ' || c == '\t') {
            nc_lex_advance(l)
            continue
        }
        if (c == '\r' || c == '\n') {
            SourceLoc loc = { .file_id = l->file_id, .line = l->line,
                              .col = l->col, .len = 1 }
            nc_lex_advance(l)
            if (l->paren_depth == 0 && l->bracket_depth == 0 &&
                !nc_is_cont(l->prev_kind)) {
                nc_lex_push_tok(l, out, .TOK_NEWLINE, loc, nil, 0)
            }
            continue
        }
        if (c == '/' && nc_lex_peek(l, 1) == '/') {
            while (l->pos < l->len && nc_lex_peek(l, 0) != '\n' &&
                   nc_lex_peek(l, 0) != '\r') {
                nc_lex_advance(l)
            }
            continue
        }
        if (c == '/' && nc_lex_peek(l, 1) == '*') {
            nc_lex_advance(l)
            nc_lex_advance(l)
            while (l->pos < l->len) {
                if (nc_lex_peek(l, 0) == '*' && nc_lex_peek(l, 1) == '/') {
                    nc_lex_advance(l)
                    nc_lex_advance(l)
                    break
                }
                nc_lex_advance(l)
            }
            continue
        }
        break
    }
}

bool nc_lex_file(Arena *a, InternTable *it, DiagEngine *d,
                 u32 file_id, const char *src, usize len, TokenList *out) {
    Lexer l
    memset(&l, 0, sizeof(l))
    l.src = src
    l.len = len
    l.file_id = file_id
    l.line = 1
    l.col = 1
    l.at_line_start = true
    l.prev_kind = .TOK_EOF
    l.interp_top = -1
    l.arena = a
    l.intern = it
    l.diag = d

    out->items = nil
    out->count = 0
    out->cap = 0

    if (len >= 2 && src[0] == '#' && src[1] == '!') {
        while (l.pos < l.len && nc_lex_peek(&l, 0) != '\n' &&
               nc_lex_peek(&l, 0) != '\r') {
            nc_lex_advance(&l)
        }
    }

    usize errs_before = d->error_count
    while (l.pos < l.len) {
        nc_skip_ws_comments(&l, out)
        if (l.pos >= l.len) break
        SourceLoc loc = { .file_id = l.file_id, .line = l.line,
                          .col = l.col, .len = 1 }
        char c = nc_lex_peek(&l, 0)

        if (c == '#' && l.at_line_start) {
            StrBuf sb
            nc_sb_init(&sb)
            while (l.pos < l.len) {
                char ch = nc_lex_peek(&l, 0)
                if (ch == '\n' || ch == '\r') break
                nc_sb_append_c(&sb, nc_lex_advance(&l))
            }
            char *cp = nc_arena_strdup(a, nc_sb_cstr(&sb), sb.len)
            nc_lex_push_tok(&l, out, .TOK_PREPROC, loc, cp, sb.len)
            nc_sb_free(&sb)
            continue
        }
        if (c == 'r' && nc_lex_peek(&l, 1) == '"') {
            nc_lex_advance(&l)
            nc_lex_scan_string(&l, out, false, true, false, false)
            continue
        }
        if (c == 'L' && nc_lex_peek(&l, 1) == '"') {
            nc_lex_advance(&l)
            nc_lex_scan_string(&l, out, true, false, false, false)
            continue
        }
        if (c == 'L' && nc_lex_peek(&l, 1) == '\'') {
            nc_lex_advance(&l)
            nc_lex_scan_char(&l, out, true)
            continue
        }
        if (c == '"') {
            bool multi = (nc_lex_peek(&l, 1) == '"' &&
                          nc_lex_peek(&l, 2) == '"')
            nc_lex_scan_string(&l, out, false, false, multi, false)
            continue
        }
        if (c == '\'') {
            nc_lex_scan_char(&l, out, false)
            continue
        }
        if (isdigit((u8)c)) {
            nc_lex_scan_number(&l, out)
            continue
        }
        if (isalpha((u8)c) || c == '_') {
            usize start = l.pos
            while (l.pos < l.len &&
                   (isalnum((u8)nc_lex_peek(&l, 0)) ||
                    nc_lex_peek(&l, 0) == '_')) {
                nc_lex_advance(&l)
            }
            usize wlen = l.pos - start
            const char *txt = nc_intern_n(it, src + start, wlen)
            TokenKind kw = nc_lex_lookup_kw(txt, wlen)
            loc.len = (u32)wlen
            nc_lex_push_tok(&l, out, kw, loc, txt, wlen)
            continue
        }

        char n = nc_lex_peek(&l, 1)
        char n2 = nc_lex_peek(&l, 2)
        if (c == '}' && l.interp_top >= 0 &&
            l.interp_stack[l.interp_top].brace_depth == 0) {
            bool is_w = l.interp_stack[l.interp_top].is_wide
            l.interp_top -= 1
            nc_lex_advance(&l)
            nc_lex_scan_string(&l, out, is_w, false, false, true)
            continue
        }
        if (c == '.' && n == '.' && n2 == '.') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_ELLIPSIS, loc, nil, 3)
            continue
        }
        if (c == '.' && n == '.' && n2 == '<') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_DOTDOTLT, loc, nil, 3)
            continue
        }
        if (c == '=' && n == '>') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_FATARROW, loc, nil, 2)
            continue
        }
        if (c == '-' && n == '>') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_ARROW, loc, nil, 2)
            continue
        }
        if (c == '?' && n == '?') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_QQUESTION, loc, nil, 2)
            continue
        }
        if (c == '=' && n == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_EQEQ, loc, nil, 2)
            continue
        }
        if (c == '!' && n == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_BANGEQ, loc, nil, 2)
            continue
        }
        if (c == '<' && n == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_LTEQ, loc, nil, 2)
            continue
        }
        if (c == '>' && n == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_GTEQ, loc, nil, 2)
            continue
        }
        if (c == '&' && n == '&') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_AMPAMP, loc, nil, 2)
            continue
        }
        if (c == '|' && n == '|') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_PIPEPIPE, loc, nil, 2)
            continue
        }
        if (c == '+' && n == '%') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_PLUS_PCT, loc, nil, 2)
            continue
        }
        if (c == '+' && n == '|') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_PLUS_PIPE, loc, nil, 2)
            continue
        }
        if (c == '+' && n == '+') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_PLUSPLUS, loc, nil, 2)
            continue
        }
        if (c == '-' && n == '-') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_MINUSMINUS, loc, nil, 2)
            continue
        }
        if (c == '<' && n == '<' && n2 == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_LSHIFTEQ, loc, nil, 3)
            continue
        }
        if (c == '>' && n == '>' && n2 == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_RSHIFTEQ, loc, nil, 3)
            continue
        }
        if (c == '<' && n == '<') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_LSHIFT, loc, nil, 2)
            continue
        }
        if (c == '>' && n == '>') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_RSHIFT, loc, nil, 2)
            continue
        }
        if (c == '-' && n == '%') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_MINUS_PCT, loc, nil, 2)
            continue
        }
        if (c == '*' && n == '%') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_STAR_PCT, loc, nil, 2)
            continue
        }
        if (c == '-' && n == '|') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_MINUS_PIPE, loc, nil, 2)
            continue
        }
        if (c == '*' && n == '|') {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_STAR_PIPE, loc, nil, 2)
            continue
        }
        if (n == '=') {
            TokenKind eqk = switch (c) {
                '+' => .TOK_PLUSEQ,
                '-' => .TOK_MINUSEQ,
                '*' => .TOK_STAREQ,
                '/' => .TOK_SLASHEQ,
                '%' => .TOK_PERCENTEQ,
                '&' => .TOK_AMPEQ,
                '|' => .TOK_PIPEEQ,
                '^' => .TOK_CARETEQ,
                default => .TOK_EOF,
            }
            if (eqk != .TOK_EOF) {
                nc_lex_advance(&l); nc_lex_advance(&l)
                nc_lex_push_tok(&l, out, eqk, loc, nil, 2)
                continue
            }
        }
        nc_lex_advance(&l)
        TokenKind sk = switch (c) {
            '(' => .TOK_LPAREN,
            ')' => .TOK_RPAREN,
            '{' => .TOK_LBRACE,
            '}' => .TOK_RBRACE,
            '[' => .TOK_LBRACKET,
            ']' => .TOK_RBRACKET,
            ';' => .TOK_SEMI,
            ',' => .TOK_COMMA,
            '.' => .TOK_DOT,
            ':' => .TOK_COLON,
            '?' => .TOK_QUESTION,
            '!' => .TOK_BANG,
            '~' => .TOK_TILDE,
            '+' => .TOK_PLUS,
            '-' => .TOK_MINUS,
            '*' => .TOK_STAR,
            '/' => .TOK_SLASH,
            '%' => .TOK_PERCENT,
            '&' => .TOK_AMP,
            '|' => .TOK_PIPE,
            '^' => .TOK_CARET,
            '=' => .TOK_EQ,
            '<' => .TOK_LT,
            '>' => .TOK_GT,
            default => .TOK_EOF,
        }
        if (sk == .TOK_LPAREN) l.paren_depth += 1
        if (sk == .TOK_RPAREN && l.paren_depth > 0) l.paren_depth -= 1
        if (sk == .TOK_LBRACKET) l.bracket_depth += 1
        if (sk == .TOK_RBRACKET && l.bracket_depth > 0) l.bracket_depth -= 1
        if (sk == .TOK_LBRACE && l.interp_top >= 0) {
            l.interp_stack[l.interp_top].brace_depth += 1
        }
        if (sk == .TOK_RBRACE && l.interp_top >= 0 &&
            l.interp_stack[l.interp_top].brace_depth > 0) {
            l.interp_stack[l.interp_top].brace_depth -= 1
        }
        if (sk != .TOK_EOF) nc_lex_push_tok(&l, out, sk, loc, nil, 1)
    }

    SourceLoc eof_loc = { .file_id = l.file_id, .line = l.line,
                          .col = l.col, .len = 0 }
    nc_lex_push_tok(&l, out, .TOK_EOF, eof_loc, nil, 0)
    return d->error_count == errs_before
}

test "nc lexer tokens and interp" {
    Arena a
    InternTable it
    DiagEngine d
    TokenList tl
    nc_arena_init(&a, 0)
    nc_intern_init(&it, &a)
    nc_diag_init(&d, stderr)
    defer {
        nc_diag_free(&d)
        nc_intern_free(&it)
        nc_arena_free(&a)
    }
    const char *src = "i32 x = 1_000\r\nprintln(\"a=\${x}\")\r\n"
    assert(nc_lex_file(&a, &it, &d, 0, src, strlen(src), &tl))
    assert(tl.items[0].kind == .TOK_KW_I32)
    assert(tl.items[1].kind == .TOK_IDENT)
    assert(tl.items[3].kind == .TOK_INT)
    bool saw_interp = false
    for (usize i = 0; i < tl.count; ++i) {
        if (tl.items[i].kind == .TOK_INTERP_START) saw_interp = true
    }
    assert(saw_interp)
}
