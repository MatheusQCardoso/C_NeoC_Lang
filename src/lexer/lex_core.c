#include "lexer/lexer.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

typedef struct KwPair {
    const char *name;
    TokenKind kind;
} KwPair;

static TokenKind kw_scan(const KwPair *tbl, size_t n, const char *s,
                         size_t len)
{
    char c0 = s[0];
    for (size_t i = 0; i < n; ++i) {
        if (tbl[i].name[0] == c0 && memcmp(tbl[i].name, s, len) == 0) {
            return tbl[i].kind;
        }
    }
    return TOK_IDENT;
}

#define KW_MATCH(tbl, s, len) \
    kw_scan((tbl), sizeof(tbl) / sizeof((tbl)[0]), (s), (len))

TokenKind lex_lookup_kw(const char *interned, size_t len)
{
    static const KwPair K2[] = {
        { "do", TOK_KW_DO }, { "if", TOK_KW_IF }, { "i8", TOK_KW_I8 },
        { "u8", TOK_KW_U8 }, { "fn", TOK_KW_FN }, { "in", TOK_KW_IN },
        { "as", TOK_KW_AS }
    };
    static const KwPair K3[] = {
        { "for", TOK_KW_FOR }, { "int", TOK_KW_INT }, { "i16", TOK_KW_I16 },
        { "i32", TOK_KW_I32 }, { "i64", TOK_KW_I64 }, { "u16", TOK_KW_U16 },
        { "u32", TOK_KW_U32 }, { "u64", TOK_KW_U64 }, { "f32", TOK_KW_F32 },
        { "f64", TOK_KW_F64 }, { "str", TOK_KW_STR }, { "map", TOK_KW_MAP },
        { "any", TOK_KW_ANY }
    };
    static const KwPair K4[] = {
        { "auto", TOK_KW_AUTO }, { "case", TOK_KW_CASE },
        { "char", TOK_KW_CHAR }, { "else", TOK_KW_ELSE },
        { "enum", TOK_KW_ENUM }, { "goto", TOK_KW_GOTO },
        { "long", TOK_KW_LONG }, { "void", TOK_KW_VOID },
        { "bool", TOK_KW_BOOL }, { "wstr", TOK_KW_WSTR },
        { "true", TOK_KW_TRUE }, { "fail", TOK_KW_FAIL },
        { "test", TOK_KW_TEST }, { "todo", TOK_KW_TODO }
    };
    static const KwPair K5[] = {
        { "break", TOK_KW_BREAK }, { "const", TOK_KW_CONST },
        { "float", TOK_KW_FLOAT }, { "short", TOK_KW_SHORT },
        { "union", TOK_KW_UNION }, { "while", TOK_KW_WHILE },
        { "_Bool", TOK_KW_BOOL_C }, { "isize", TOK_KW_ISIZE },
        { "usize", TOK_KW_USIZE }, { "wchar", TOK_KW_WCHAR },
        { "false", TOK_KW_FALSE }, { "catch", TOK_KW_CATCH },
        { "defer", TOK_KW_DEFER }, { "guard", TOK_KW_GUARD },
        { "embed", TOK_KW_EMBED }, { "Error", TOK_KW_ERROR_TYPE }
    };
    static const KwPair K6[] = {
        { "double", TOK_KW_DOUBLE }, { "extern", TOK_KW_EXTERN },
        { "inline", TOK_KW_INLINE }, { "return", TOK_KW_RETURN },
        { "signed", TOK_KW_SIGNED }, { "sizeof", TOK_KW_SIZEOF },
        { "static", TOK_KW_STATIC }, { "struct", TOK_KW_STRUCT },
        { "switch", TOK_KW_SWITCH }, { "tagged", TOK_KW_TAGGED },
        { "packed", TOK_KW_PACKED }, { "uninit", TOK_KW_UNINIT },
        { "typeof", TOK_KW_TYPEOF }, { "nameof", TOK_KW_NAMEOF }
    };
    static const KwPair K7[] = {
        { "default", TOK_KW_DEFAULT }, { "typedef", TOK_KW_TYPEDEF },
        { "_Atomic", TOK_KW_ATOMIC }, { "include", TOK_KW_INCLUDE },
        { "alignas", TOK_KW_ALIGNAS }, { "alignof", TOK_KW_ALIGNOF },
        { "bitcast", TOK_KW_BITCAST }
    };
    static const KwPair K8[] = {
        { "continue", TOK_KW_CONTINUE }, { "register", TOK_KW_REGISTER },
        { "restrict", TOK_KW_RESTRICT }, { "unsigned", TOK_KW_UNSIGNED },
        { "volatile", TOK_KW_VOLATILE }, { "_Complex", TOK_KW_COMPLEX },
        { "_Alignas", TOK_KW_ALIGNAS_C }, { "_Alignof", TOK_KW_ALIGNOF_C },
        { "comptime", TOK_KW_COMPTIME }, { "typeinfo", TOK_KW_TYPEINFO }
    };
    switch (len) {
        case 2: return KW_MATCH(K2, interned, 2u);
        case 3: return KW_MATCH(K3, interned, 3u);
        case 4: return KW_MATCH(K4, interned, 4u);
        case 5: return KW_MATCH(K5, interned, 5u);
        case 6: return KW_MATCH(K6, interned, 6u);
        case 7: return KW_MATCH(K7, interned, 7u);
        case 8: return KW_MATCH(K8, interned, 8u);
        case 9:
            return memcmp(interned, "_Noreturn", 9u) == 0
                       ? TOK_KW_NORETURN : TOK_IDENT;
        case 12:
            return memcmp(interned, "thread_local", 12u) == 0
                       ? TOK_KW_THREAD_LOCAL : TOK_IDENT;
        case 13:
            if (memcmp(interned, "_Thread_local", 13u) == 0) {
                return TOK_KW_THREAD_LOCAL_C;
            }
            if (memcmp(interned, "static_assert", 13u) == 0) {
                return TOK_KW_STATIC_ASSERT;
            }
            return TOK_IDENT;
        case 14:
            return memcmp(interned, "_Static_assert", 14u) == 0
                       ? TOK_KW_STATIC_ASSERT_C : TOK_IDENT;
        default:
            return TOK_IDENT;
    }
}

#undef KW_MATCH

char lex_peek(const Lexer *l, size_t ahead)
{
    size_t idx = l->pos + ahead;
    if (idx >= l->len) {
        return '\0';
    }
    return l->src[idx];
}

char lex_advance(Lexer *l)
{
    if (l->pos >= l->len) {
        return '\0';
    }
    char c = l->src[l->pos++];
    if (c == '\r') {
        if (l->pos < l->len && l->src[l->pos] == '\n') {
            l->pos++;
        }
        l->line++;
        l->col = 1u;
        l->at_line_start = true;
        return '\n';
    }
    if (c == '\n') {
        l->line++;
        l->col = 1u;
        l->at_line_start = true;
        return '\n';
    }
    l->col++;
    if (c != ' ' && c != '\t') {
        l->at_line_start = false;
    }
    return c;
}

static bool is_continuation(TokenKind k)
{
    switch (k) {
        case TOK_PLUS: case TOK_MINUS: case TOK_STAR: case TOK_SLASH:
        case TOK_PERCENT: case TOK_PLUS_PCT: case TOK_MINUS_PCT:
        case TOK_STAR_PCT: case TOK_PLUS_PIPE: case TOK_MINUS_PIPE:
        case TOK_STAR_PIPE: case TOK_AMP: case TOK_PIPE: case TOK_CARET:
        case TOK_LSHIFT: case TOK_RSHIFT: case TOK_EQ: case TOK_PLUSEQ:
        case TOK_MINUSEQ: case TOK_STAREQ: case TOK_SLASHEQ:
        case TOK_PERCENTEQ: case TOK_AMPEQ: case TOK_PIPEEQ:
        case TOK_CARETEQ: case TOK_LSHIFTEQ: case TOK_RSHIFTEQ:
        case TOK_EQEQ: case TOK_BANGEQ: case TOK_LT: case TOK_LTEQ:
        case TOK_GT: case TOK_GTEQ: case TOK_AMPAMP: case TOK_PIPEPIPE:
        case TOK_QQUESTION: case TOK_COLON: case TOK_COMMA:
        case TOK_FATARROW: case TOK_DOT: case TOK_ARROW:
        case TOK_KW_CATCH: case TOK_KW_IN: case TOK_KW_AS:
            return true;
        default:
            return false;
    }
}

void lex_push_tok(Lexer *l, TokenList *out, TokenKind kind,
                  SourceLoc loc, const char *text, size_t len)
{
    if (kind == TOK_NEWLINE) {
        if (l->paren_depth > 0 || l->bracket_depth > 0 ||
            l->prev_kind == TOK_EOF || l->prev_kind == TOK_NEWLINE ||
            l->prev_kind == TOK_SEMI || l->prev_kind == TOK_LBRACE ||
            is_continuation(l->prev_kind)) {
            return;
        }
    }

    if (out->count == out->cap) {
        size_t ncap = out->cap ? out->cap * 2u : 256u;
        Token *ni = (Token *)realloc(out->items, ncap * sizeof(Token));
        if (!ni) {
            fprintf(stderr, "neoc: fatal: out of memory in lexer\n");
            exit(EXIT_FAILURE);
        }
        out->items = ni;
        out->cap = ncap;
    }

    Token *t = &out->items[out->count++];
    t->kind = kind;
    t->loc = loc;
    t->text = text;
    t->len = (uint32_t)len;
    l->prev_kind = kind;
}

static void skip_line_comment(Lexer *l)
{
    while (l->pos < l->len) {
        char ch = l->src[l->pos];
        if (ch == '\n' || ch == '\r') break;
        l->pos++;
        l->col++;
    }
}

static void skip_block_comment(Lexer *l, SourceLoc start)
{
    lex_advance(l);
    lex_advance(l);
    while (l->pos < l->len) {
        if (lex_peek(l, 0) == '*' && lex_peek(l, 1) == '/') {
            lex_advance(l);
            lex_advance(l);
            return;
        }
        lex_advance(l);
    }
    diag_error(l->diag, start, "unterminated block comment");
}

static void scan_preproc(Lexer *l, TokenList *out, SourceLoc start)
{
    size_t begin = l->pos;
    while (l->pos < l->len) {
        char c = lex_peek(l, 0);
        if (c == '\\') {
            lex_advance(l);
            if (l->pos < l->len &&
                (lex_peek(l, 0) == '\n' || lex_peek(l, 0) == '\r')) {
                lex_advance(l);
                continue;
            }
        } else if (c == '\n' || c == '\r') {
            break;
        } else {
            lex_advance(l);
        }
    }
    size_t plen = l->pos - begin;
    char *copy = arena_strdup(l->arena, l->src + begin, plen);
    start.len = (uint32_t)(plen ? plen : 1u);
    lex_push_tok(l, out, TOK_PREPROC, start, copy, plen);
}

static void scan_ident(Lexer *l, TokenList *out, SourceLoc start)
{
    size_t begin = l->pos;
    while (l->pos < l->len) {
        unsigned char c = (unsigned char)l->src[l->pos];
        if (isalnum(c) || c == '_') {
            l->pos++;
            l->col++;
        } else {
            break;
        }
    }
    l->at_line_start = false;
    size_t ilen = l->pos - begin;
    const char *text = intern_n(l->intern, l->src + begin, ilen);
    TokenKind kind = lex_lookup_kw(text, ilen);
    start.len = (uint32_t)ilen;
    lex_push_tok(l, out, kind, start, text, ilen);
}

static void scan_op(Lexer *l, TokenList *out, SourceLoc start)
{
    char c = lex_advance(l);
    char n1 = lex_peek(l, 0);
    char n2 = lex_peek(l, 1);
    TokenKind k = TOK_EOF;
    uint32_t w = 1u;

    switch (c) {
        case '(': l->paren_depth++; k = TOK_LPAREN; break;
        case ')':
            if (l->paren_depth > 0) l->paren_depth--;
            k = TOK_RPAREN;
            break;
        case '[': l->bracket_depth++; k = TOK_LBRACKET; break;
        case ']':
            if (l->bracket_depth > 0) l->bracket_depth--;
            k = TOK_RBRACKET;
            break;
        case '{':
            if (l->interp_top >= 0) {
                l->interp_stack[l->interp_top].brace_depth++;
            }
            k = TOK_LBRACE;
            break;
        case '}':
            if (l->interp_top >= 0 &&
                l->interp_stack[l->interp_top].brace_depth == 0) {
                bool wide = l->interp_stack[l->interp_top--].is_wide;
                lex_scan_string(l, out, wide, false, false, true);
                return;
            }
            if (l->interp_top >= 0) {
                l->interp_stack[l->interp_top].brace_depth--;
            }
            k = TOK_RBRACE;
            break;
        case ';': k = TOK_SEMI; break;
        case ',': k = TOK_COMMA; break;
        case ':': k = TOK_COLON; break;
        case '~': k = TOK_TILDE; break;
        case '.':
            if (n1 == '.' && n2 == '<') {
                lex_advance(l); lex_advance(l); k = TOK_DOTDOTLT; w = 3u;
            } else if (n1 == '.' && n2 == '.') {
                lex_advance(l); lex_advance(l); k = TOK_ELLIPSIS; w = 3u;
            } else {
                k = TOK_DOT;
            }
            break;
        case '?':
            if (n1 == '?') {
                lex_advance(l); k = TOK_QQUESTION; w = 2u;
            } else {
                k = TOK_QUESTION;
            }
            break;
        case '!':
            if (n1 == '=') {
                lex_advance(l); k = TOK_BANGEQ; w = 2u;
            } else {
                k = TOK_BANG;
            }
            break;
        case '=':
            if (n1 == '=') {
                lex_advance(l); k = TOK_EQEQ; w = 2u;
            } else if (n1 == '>') {
                lex_advance(l); k = TOK_FATARROW; w = 2u;
            } else {
                k = TOK_EQ;
            }
            break;
        case '+':
            if (n1 == '+') { lex_advance(l); k = TOK_PLUSPLUS; w = 2u; }
            else if (n1 == '=') { lex_advance(l); k = TOK_PLUSEQ; w = 2u; }
            else if (n1 == '%') { lex_advance(l); k = TOK_PLUS_PCT; w = 2u; }
            else if (n1 == '|') { lex_advance(l); k = TOK_PLUS_PIPE; w = 2u; }
            else { k = TOK_PLUS; }
            break;
        case '-':
            if (n1 == '-') { lex_advance(l); k = TOK_MINUSMINUS; w = 2u; }
            else if (n1 == '>') { lex_advance(l); k = TOK_ARROW; w = 2u; }
            else if (n1 == '=') { lex_advance(l); k = TOK_MINUSEQ; w = 2u; }
            else if (n1 == '%') { lex_advance(l); k = TOK_MINUS_PCT; w = 2u; }
            else if (n1 == '|') { lex_advance(l); k = TOK_MINUS_PIPE; w = 2u; }
            else { k = TOK_MINUS; }
            break;
        case '*':
            if (n1 == '=') { lex_advance(l); k = TOK_STAREQ; w = 2u; }
            else if (n1 == '%') { lex_advance(l); k = TOK_STAR_PCT; w = 2u; }
            else if (n1 == '|') { lex_advance(l); k = TOK_STAR_PIPE; w = 2u; }
            else { k = TOK_STAR; }
            break;
        case '/':
            if (n1 == '=') { lex_advance(l); k = TOK_SLASHEQ; w = 2u; }
            else { k = TOK_SLASH; }
            break;
        case '%':
            if (n1 == '=') { lex_advance(l); k = TOK_PERCENTEQ; w = 2u; }
            else { k = TOK_PERCENT; }
            break;
        case '&':
            if (n1 == '&') { lex_advance(l); k = TOK_AMPAMP; w = 2u; }
            else if (n1 == '=') { lex_advance(l); k = TOK_AMPEQ; w = 2u; }
            else { k = TOK_AMP; }
            break;
        case '|':
            if (n1 == '|') { lex_advance(l); k = TOK_PIPEPIPE; w = 2u; }
            else if (n1 == '=') { lex_advance(l); k = TOK_PIPEEQ; w = 2u; }
            else { k = TOK_PIPE; }
            break;
        case '^':
            if (n1 == '=') { lex_advance(l); k = TOK_CARETEQ; w = 2u; }
            else { k = TOK_CARET; }
            break;
        case '<':
            if (n1 == '<' && n2 == '=') {
                lex_advance(l); lex_advance(l); k = TOK_LSHIFTEQ; w = 3u;
            } else if (n1 == '<') {
                lex_advance(l); k = TOK_LSHIFT; w = 2u;
            } else if (n1 == '=') {
                lex_advance(l); k = TOK_LTEQ; w = 2u;
            } else {
                k = TOK_LT;
            }
            break;
        case '>':
            if (n1 == '>' && n2 == '=') {
                lex_advance(l); lex_advance(l); k = TOK_RSHIFTEQ; w = 3u;
            } else if (n1 == '>') {
                lex_advance(l); k = TOK_RSHIFT; w = 2u;
            } else if (n1 == '=') {
                lex_advance(l); k = TOK_GTEQ; w = 2u;
            } else {
                k = TOK_GT;
            }
            break;
        default:
            diag_error(l->diag, start, "unexpected character '%c'", c);
            return;
    }

    start.len = w;
    lex_push_tok(l, out, k, start, NULL, w);
}

bool lex_file(Arena *arena, InternTable *intern, DiagEngine *diag,
              uint32_t file_id, const char *src, size_t len, TokenList *out)
{
    Lexer l;
    memset(&l, 0, sizeof(l));
    l.src = src ? src : "";
    l.len = len;
    l.file_id = file_id;
    l.line = 1u;
    l.col = 1u;
    l.at_line_start = true;
    l.interp_top = -1;
    l.arena = arena;
    l.intern = intern;
    l.diag = diag;
    size_t icap = len / 4u;
    if (icap < 64u) icap = 64u;
    out->items = (Token *)malloc(icap * sizeof(Token));
    if (!out->items) {
        fprintf(stderr, "neoc: fatal: out of memory in lexer\n");
        exit(EXIT_FAILURE);
    }
    out->count = 0u;
    out->cap = icap;

    size_t errs_before = diag->error_count;
    if (l.len >= 2u && l.src[0] == '#' && l.src[1] == '!') {
        skip_line_comment(&l);
    }

    while (l.pos < l.len) {
        char c = l.src[l.pos];
        if (c == ' ' || c == '\t' || c == '\f' || c == '\v') {
            do {
                l.pos++;
                l.col++;
            } while (l.pos < l.len &&
                     ((c = l.src[l.pos]) == ' ' || c == '\t' ||
                      c == '\f' || c == '\v'));
            continue;
        }
        SourceLoc loc = { l.file_id, l.line, l.col, 1u };
        if (c == '\n' || c == '\r') {
            lex_advance(&l);
            lex_push_tok(&l, out, TOK_NEWLINE, loc, "\n", 1u);
            continue;
        }
        if (c == '/' && lex_peek(&l, 1) == '/') {
            skip_line_comment(&l);
            continue;
        }
        if (c == '/' && lex_peek(&l, 1) == '*') {
            skip_block_comment(&l, loc);
            continue;
        }
        if (c == '#' && l.at_line_start) {
            scan_preproc(&l, out, loc);
            continue;
        }
        if (c == 'r' && lex_peek(&l, 1) == '"') {
            lex_advance(&l);
            lex_scan_string(&l, out, false, true, false, false);
            continue;
        }
        if (c == 'L' && lex_peek(&l, 1) == '"') {
            lex_advance(&l);
            lex_scan_string(&l, out, true, false, false, false);
            continue;
        }
        if (c == 'L' && lex_peek(&l, 1) == '\'') {
            lex_advance(&l);
            lex_scan_char(&l, out, true);
            continue;
        }
        if (c == '"') {
            bool multi = (lex_peek(&l, 1) == '"' && lex_peek(&l, 2) == '"');
            lex_scan_string(&l, out, false, false, multi, false);
            continue;
        }
        if (c == '\'') {
            lex_scan_char(&l, out, false);
            continue;
        }
        if (isdigit((unsigned char)c)) {
            lex_scan_number(&l, out);
            continue;
        }
        if (isalpha((unsigned char)c) || c == '_') {
            scan_ident(&l, out, loc);
            continue;
        }
        scan_op(&l, out, loc);
    }

    SourceLoc eof_loc = { l.file_id, l.line, l.col, 1u };
    lex_push_tok(&l, out, TOK_EOF, eof_loc, "", 0u);
    return diag->error_count == errs_before;
}

void lex_free_tokens(TokenList *out)
{
    free(out->items);
    out->items = NULL;
    out->count = 0u;
    out->cap = 0u;
}

const char *token_kind_name(TokenKind kind)
{
    switch (kind) {
        case TOK_EOF: return "EOF";
        case TOK_NEWLINE: return "NEWLINE";
        case TOK_PREPROC: return "PREPROC";
        case TOK_IDENT: return "IDENT";
        case TOK_INT: return "INT";
        case TOK_FLOAT: return "FLOAT";
        case TOK_STRING: return "STRING";
        case TOK_RAW_STRING: return "RAW_STRING";
        case TOK_WSTRING: return "WSTRING";
        case TOK_CHAR: return "CHAR";
        case TOK_WCHAR: return "WCHAR";
        case TOK_INTERP_START: return "INTERP_START";
        case TOK_INTERP_MID: return "INTERP_MID";
        case TOK_INTERP_END: return "INTERP_END";
        case TOK_WINTERP_START: return "WINTERP_START";
        case TOK_WINTERP_MID: return "WINTERP_MID";
        case TOK_WINTERP_END: return "WINTERP_END";
        case TOK_DOTDOTLT: return "..<";
        case TOK_ELLIPSIS: return "...";
        case TOK_QQUESTION: return "??";
        case TOK_FATARROW: return "=>";
        case TOK_ARROW: return "->";
        default: return "TOK";
    }
}
