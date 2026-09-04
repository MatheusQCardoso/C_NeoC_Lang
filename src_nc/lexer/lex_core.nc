/* NeoC self-hosted core lexer */

include "lexer"
include "lex_lit"

TokenKind nc_lex_lookup_kw(const char *s, usize len) {
    if (len < 2 || len > 14) return .TOK_IDENT
    char c = s[0]
    switch (len) {
        case 2:
            if (c == 'a' && s[1] == 's') return .TOK_KW_AS
            if (c == 'd' && s[1] == 'o') return .TOK_KW_DO
            if (c == 'f' && s[1] == 'n') return .TOK_KW_FN
            if (c == 'i') {
                if (s[1] == 'f') return .TOK_KW_IF
                if (s[1] == 'n') return .TOK_KW_IN
                if (s[1] == '8') return .TOK_KW_I8
            } else if (c == 'u' && s[1] == '8') return .TOK_KW_U8
            return .TOK_IDENT
        case 3:
            if (c == 'i') {
                if (memcmp(s, "int", 3) == 0) return .TOK_KW_INT
                if (memcmp(s, "i16", 3) == 0) return .TOK_KW_I16
                if (memcmp(s, "i32", 3) == 0) return .TOK_KW_I32
                if (memcmp(s, "i64", 3) == 0) return .TOK_KW_I64
            } else if (c == 'u') {
                if (memcmp(s, "u16", 3) == 0) return .TOK_KW_U16
                if (memcmp(s, "u32", 3) == 0) return .TOK_KW_U32
                if (memcmp(s, "u64", 3) == 0) return .TOK_KW_U64
            } else if (c == 'f') {
                if (memcmp(s, "for", 3) == 0) return .TOK_KW_FOR
                if (memcmp(s, "f32", 3) == 0) return .TOK_KW_F32
                if (memcmp(s, "f64", 3) == 0) return .TOK_KW_F64
            } else if (c == 's' && memcmp(s, "str", 3) == 0)
                return .TOK_KW_STR
            else if (c == 'm' && memcmp(s, "map", 3) == 0)
                return .TOK_KW_MAP
            else if (c == 'a' && memcmp(s, "any", 3) == 0)
                return .TOK_KW_ANY
            return .TOK_IDENT
        case 4:
            if (c == 't') {
                if (memcmp(s, "true", 4) == 0) return .TOK_KW_TRUE
                if (memcmp(s, "test", 4) == 0) return .TOK_KW_TEST
                if (memcmp(s, "todo", 4) == 0) return .TOK_KW_TODO
            } else if (c == 'e') {
                if (memcmp(s, "else", 4) == 0) return .TOK_KW_ELSE
                if (memcmp(s, "enum", 4) == 0) return .TOK_KW_ENUM
            } else if (c == 'c') {
                if (memcmp(s, "case", 4) == 0) return .TOK_KW_CASE
                if (memcmp(s, "char", 4) == 0) return .TOK_KW_CHAR
            } else if (c == 'a' && memcmp(s, "auto", 4) == 0)
                return .TOK_KW_AUTO
            else if (c == 'b' && memcmp(s, "bool", 4) == 0)
                return .TOK_KW_BOOL
            else if (c == 'f' && memcmp(s, "fail", 4) == 0)
                return .TOK_KW_FAIL
            else if (c == 'g' && memcmp(s, "goto", 4) == 0)
                return .TOK_KW_GOTO
            else if (c == 'l' && memcmp(s, "long", 4) == 0)
                return .TOK_KW_LONG
            else if (c == 'v' && memcmp(s, "void", 4) == 0)
                return .TOK_KW_VOID
            else if (c == 'w' && memcmp(s, "wstr", 4) == 0)
                return .TOK_KW_WSTR
            return .TOK_IDENT
        case 5:
            if (c == 'c') {
                if (memcmp(s, "const", 5) == 0) return .TOK_KW_CONST
                if (memcmp(s, "catch", 5) == 0) return .TOK_KW_CATCH
            } else if (c == 'f') {
                if (memcmp(s, "float", 5) == 0) return .TOK_KW_FLOAT
                if (memcmp(s, "false", 5) == 0) return .TOK_KW_FALSE
            } else if (c == 'w') {
                if (memcmp(s, "while", 5) == 0) return .TOK_KW_WHILE
                if (memcmp(s, "wchar", 5) == 0) return .TOK_KW_WCHAR
            } else if (c == 'u') {
                if (memcmp(s, "union", 5) == 0) return .TOK_KW_UNION
                if (memcmp(s, "usize", 5) == 0) return .TOK_KW_USIZE
            } else if (c == 'b' && memcmp(s, "break", 5) == 0)
                return .TOK_KW_BREAK
            else if (c == 'd' && memcmp(s, "defer", 5) == 0)
                return .TOK_KW_DEFER
            else if (c == 'e' && memcmp(s, "embed", 5) == 0)
                return .TOK_KW_EMBED
            else if (c == 'E' && memcmp(s, "Error", 5) == 0)
                return .TOK_KW_ERROR_TYPE
            else if (c == 'g' && memcmp(s, "guard", 5) == 0)
                return .TOK_KW_GUARD
            else if (c == 'i' && memcmp(s, "isize", 5) == 0)
                return .TOK_KW_ISIZE
            else if (c == 's' && memcmp(s, "short", 5) == 0)
                return .TOK_KW_SHORT
            else if (c == '_' && memcmp(s, "_Bool", 5) == 0)
                return .TOK_KW_BOOL_C
            return .TOK_IDENT
        case 6:
            if (c == 's') {
                if (memcmp(s, "signed", 6) == 0) return .TOK_KW_SIGNED
                if (memcmp(s, "sizeof", 6) == 0) return .TOK_KW_SIZEOF
                if (memcmp(s, "static", 6) == 0) return .TOK_KW_STATIC
                if (memcmp(s, "struct", 6) == 0) return .TOK_KW_STRUCT
                if (memcmp(s, "switch", 6) == 0) return .TOK_KW_SWITCH
            } else if (c == 't') {
                if (memcmp(s, "tagged", 6) == 0) return .TOK_KW_TAGGED
                if (memcmp(s, "typeof", 6) == 0) return .TOK_KW_TYPEOF
            } else if (c == 'd' && memcmp(s, "double", 6) == 0)
                return .TOK_KW_DOUBLE
            else if (c == 'e' && memcmp(s, "extern", 6) == 0)
                return .TOK_KW_EXTERN
            else if (c == 'i' && memcmp(s, "inline", 6) == 0)
                return .TOK_KW_INLINE
            else if (c == 'n' && memcmp(s, "nameof", 6) == 0)
                return .TOK_KW_NAMEOF
            else if (c == 'p' && memcmp(s, "packed", 6) == 0)
                return .TOK_KW_PACKED
            else if (c == 'r' && memcmp(s, "return", 6) == 0)
                return .TOK_KW_RETURN
            else if (c == 'u' && memcmp(s, "uninit", 6) == 0)
                return .TOK_KW_UNINIT
            return .TOK_IDENT
        case 7:
            if (c == 'a') {
                if (memcmp(s, "alignas", 7) == 0) return .TOK_KW_ALIGNAS
                if (memcmp(s, "alignof", 7) == 0) return .TOK_KW_ALIGNOF
            } else if (c == 'b' && memcmp(s, "bitcast", 7) == 0)
                return .TOK_KW_BITCAST
            else if (c == 'd' && memcmp(s, "default", 7) == 0)
                return .TOK_KW_DEFAULT
            else if (c == 'i' && memcmp(s, "include", 7) == 0)
                return .TOK_KW_INCLUDE
            else if (c == 't' && memcmp(s, "typedef", 7) == 0)
                return .TOK_KW_TYPEDEF
            else if (c == '_' && memcmp(s, "_Atomic", 7) == 0)
                return .TOK_KW_ATOMIC
            return .TOK_IDENT
        case 8:
            if (c == '_') {
                if (memcmp(s, "_Complex", 8) == 0) return .TOK_KW_COMPLEX
                if (memcmp(s, "_Alignas", 8) == 0) return .TOK_KW_ALIGNAS_C
                if (memcmp(s, "_Alignof", 8) == 0) return .TOK_KW_ALIGNOF_C
            } else if (c == 'c') {
                if (memcmp(s, "continue", 8) == 0) return .TOK_KW_CONTINUE
                if (memcmp(s, "comptime", 8) == 0) return .TOK_KW_COMPTIME
            } else if (c == 'r') {
                if (memcmp(s, "register", 8) == 0) return .TOK_KW_REGISTER
                if (memcmp(s, "restrict", 8) == 0) return .TOK_KW_RESTRICT
            } else if (c == 't' && memcmp(s, "typeinfo", 8) == 0)
                return .TOK_KW_TYPEINFO
            else if (c == 'u' && memcmp(s, "unsigned", 8) == 0)
                return .TOK_KW_UNSIGNED
            else if (c == 'v' && memcmp(s, "volatile", 8) == 0)
                return .TOK_KW_VOLATILE
            return .TOK_IDENT
        case 9:
            if (memcmp(s, "_Noreturn", 9) == 0) return .TOK_KW_NORETURN
            return .TOK_IDENT
        case 12:
            if (memcmp(s, "thread_local", 12) == 0)
                return .TOK_KW_THREAD_LOCAL
            return .TOK_IDENT
        case 13:
            if (memcmp(s, "_Thread_local", 13) == 0)
                return .TOK_KW_THREAD_LOCAL_C
            if (memcmp(s, "static_assert", 13) == 0)
                return .TOK_KW_STATIC_ASSERT
            return .TOK_IDENT
        case 14:
            if (memcmp(s, "_Static_assert", 14) == 0)
                return .TOK_KW_STATIC_ASSERT_C
            return .TOK_IDENT
        default:
            return .TOK_IDENT
    }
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

void nc_lex_free_tokens(TokenList *out) {
    free(out->items)
    out->items = nil
    out->count = 0
    out->cap = 0
}

void nc_lex_push_tok(Lexer *l, TokenList *out, TokenKind kind,
                     SourceLoc loc, const char *text, usize len) {
    if (out->count == out->cap) {
        usize ncap = out->cap ? out->cap * 2 : 128
        Token *nt = (Token *)realloc(out->items, ncap * sizeof(Token))
        if (nt == nil) {
            fprintf(stderr, "neoc: fatal: out of memory in lexer\n")
            exit(1)
        }
        out->items = nt
        out->cap = ncap
    }
    out->items[out->count] = Token{ .text = text, .loc = loc,
                                    .len = (u32)len, .kind = kind }
    out->count += 1
    if (kind != .TOK_NEWLINE) l->prev_kind = kind
}

static bool nc_is_cont(TokenKind k) {
    switch (k) {
        case .TOK_PLUS: case .TOK_MINUS: case .TOK_STAR: case .TOK_SLASH:
        case .TOK_PERCENT: case .TOK_PLUS_PCT: case .TOK_MINUS_PCT:
        case .TOK_STAR_PCT: case .TOK_PLUS_PIPE: case .TOK_MINUS_PIPE:
        case .TOK_STAR_PIPE: case .TOK_AMP: case .TOK_PIPE: case .TOK_CARET:
        case .TOK_LSHIFT: case .TOK_RSHIFT: case .TOK_EQ: case .TOK_PLUSEQ:
        case .TOK_MINUSEQ: case .TOK_STAREQ: case .TOK_SLASHEQ:
        case .TOK_PERCENTEQ: case .TOK_AMPEQ: case .TOK_PIPEEQ:
        case .TOK_CARETEQ: case .TOK_LSHIFTEQ: case .TOK_RSHIFTEQ:
        case .TOK_EQEQ: case .TOK_BANGEQ: case .TOK_LT: case .TOK_LTEQ:
        case .TOK_GT: case .TOK_GTEQ: case .TOK_AMPAMP: case .TOK_PIPEPIPE:
        case .TOK_QQUESTION: case .TOK_COLON: case .TOK_COMMA:
        case .TOK_FATARROW: case .TOK_DOT: case .TOK_ARROW:
        case .TOK_KW_CATCH: case .TOK_KW_IN: case .TOK_KW_AS:
        case .TOK_LPAREN: case .TOK_LBRACKET: case .TOK_LBRACE:
        case .TOK_NEWLINE: case .TOK_SEMI: case .TOK_EOF:
            return true
        default:
            return false
    }
}

static void nc_skip_ws_comments(Lexer *l, TokenList *out) {
    const char *src = l->src
    usize len = l->len
    while (l->pos < len) {
        char c = src[l->pos]
        if (c == ' ' || c == '\t') {
            do {
                l->pos += 1
                l->col += 1
            } while (l->pos < len &&
                     (src[l->pos] == ' ' || src[l->pos] == '\t'))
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
        if (c == '/' && l->pos + 1 < len && src[l->pos + 1] == '/') {
            l->pos += 2
            l->col += 2
            while (l->pos < len && src[l->pos] != '\n' &&
                   src[l->pos] != '\r') {
                l->pos += 1
                l->col += 1
            }
            continue
        }
        if (c == '/' && l->pos + 1 < len && src[l->pos + 1] == '*') {
            l->pos += 2
            l->col += 2
            while (l->pos < len) {
                if (src[l->pos] == '*' && l->pos + 1 < len &&
                    src[l->pos + 1] == '/') {
                    l->pos += 2
                    l->col += 2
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

    usize init_cap = len / 4 + 16
    if (init_cap < 64) init_cap = 64
    out->items = (Token *)malloc(init_cap * sizeof(Token))
    if (out->items == nil) {
        fprintf(stderr, "neoc: fatal: out of memory in lexer\n")
        exit(1)
    }
    out->count = 0
    out->cap = init_cap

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
            usize pos = start + 1
            while (pos < l.len) {
                char ch = src[pos]
                if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
                    (ch >= '0' && ch <= '9') || ch == '_') {
                    pos += 1
                } else {
                    break
                }
            }
            usize wlen = pos - start
            l.pos = pos
            l.col += (u32)wlen
            l.at_line_start = false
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
            l.interp_top -= 1; nc_lex_advance(&l)
            nc_lex_scan_string(&l, out, is_w, false, false, true)
            continue
        }
        if (c == '.' && n == '.' && n2 == '.') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_ELLIPSIS, loc, nil, 3); continue
        }
        if (c == '.' && n == '.' && n2 == '<') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_DOTDOTLT, loc, nil, 3); continue
        }
        if (c == '<' && n == '<' && n2 == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_LSHIFTEQ, loc, nil, 3); continue
        }
        if (c == '>' && n == '>' && n2 == '=') {
            nc_lex_advance(&l); nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, .TOK_RSHIFTEQ, loc, nil, 3); continue
        }
        TokenKind tk2 = .TOK_EOF
        if (c == '=' && n == '>') tk2 = .TOK_FATARROW
        else if (c == '-' && n == '>') tk2 = .TOK_ARROW
        else if (c == '?' && n == '?') tk2 = .TOK_QQUESTION
        else if (c == '=' && n == '=') tk2 = .TOK_EQEQ
        else if (c == '!' && n == '=') tk2 = .TOK_BANGEQ
        else if (c == '<' && n == '=') tk2 = .TOK_LTEQ
        else if (c == '>' && n == '=') tk2 = .TOK_GTEQ
        else if (c == '&' && n == '&') tk2 = .TOK_AMPAMP
        else if (c == '|' && n == '|') tk2 = .TOK_PIPEPIPE
        else if (c == '+' && n == '%') tk2 = .TOK_PLUS_PCT
        else if (c == '+' && n == '|') tk2 = .TOK_PLUS_PIPE
        else if (c == '+' && n == '+') tk2 = .TOK_PLUSPLUS
        else if (c == '-' && n == '-') tk2 = .TOK_MINUSMINUS
        else if (c == '<' && n == '<') tk2 = .TOK_LSHIFT
        else if (c == '>' && n == '>') tk2 = .TOK_RSHIFT
        else if (c == '-' && n == '%') tk2 = .TOK_MINUS_PCT
        else if (c == '*' && n == '%') tk2 = .TOK_STAR_PCT
        else if (c == '-' && n == '|') tk2 = .TOK_MINUS_PIPE
        else if (c == '*' && n == '|') tk2 = .TOK_STAR_PIPE
        if (tk2 != .TOK_EOF) {
            nc_lex_advance(&l); nc_lex_advance(&l)
            nc_lex_push_tok(&l, out, tk2, loc, nil, 2); continue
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
        nc_lex_free_tokens(&tl)
        nc_diag_free(&d)
        nc_intern_free(&it)
        nc_arena_free(&a)
    }
    assert(sizeof(Token) == 32)
    assert(nc_lex_lookup_kw("in", 2) == .TOK_KW_IN)
    assert(nc_lex_lookup_kw("map", 3) == .TOK_KW_MAP)
    assert(nc_lex_lookup_kw("test", 4) == .TOK_KW_TEST)
    assert(nc_lex_lookup_kw("Error", 5) == .TOK_KW_ERROR_TYPE)
    assert(nc_lex_lookup_kw("static_assert", 13) == .TOK_KW_STATIC_ASSERT)
    assert(nc_lex_lookup_kw("_Static_assert", 14) == .TOK_KW_STATIC_ASSERT_C)
    assert(nc_lex_lookup_kw("not_a_kw", 8) == .TOK_IDENT)
    const char *src = "i32 x=1_000\r\nprintln(\"a=\${x}\")\r\nf64 e=1e-9\r\n"
    assert(nc_lex_file(&a, &it, &d, 0, src, strlen(src), &tl))
    assert(tl.items[0].kind == .TOK_KW_I32)
    assert(tl.items[1].kind == .TOK_IDENT)
    assert(tl.items[3].kind == .TOK_INT)
    bool saw_interp = false
    bool saw_exp = false
    for (usize i = 0; i < tl.count; ++i) {
        if (tl.items[i].kind == .TOK_INTERP_START) saw_interp = true
        if (tl.items[i].kind == .TOK_FLOAT &&
            strcmp(tl.items[i].text, "1e-9") == 0) saw_exp = true
    }
    assert(saw_interp && saw_exp)
}
