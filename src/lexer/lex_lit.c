#include "lexer/lexer.h"

#include <ctype.h>
#include <string.h>

typedef struct LitBuf {
    char stack[256];
    StrBuf heap;
    size_t len;
    bool on_heap;
} LitBuf;

static void lb_init(LitBuf *b)
{
    b->len = 0u;
    b->on_heap = false;
    sb_init(&b->heap);
}

static void lb_push(LitBuf *b, char c)
{
    if (!b->on_heap) {
        if (b->len < sizeof(b->stack)) {
            b->stack[b->len++] = c;
            return;
        }
        sb_reserve(&b->heap, b->len + 64u);
        sb_append_n(&b->heap, b->stack, b->len);
        b->on_heap = true;
    }
    sb_append_c(&b->heap, c);
    b->len = b->heap.len;
}

static const char *lb_data(const LitBuf *b)
{
    return b->on_heap ? (b->heap.data ? b->heap.data : "") : b->stack;
}

static char *lb_finish(LitBuf *b, Arena *arena, size_t *out_len)
{
    size_t n = b->on_heap ? b->heap.len : b->len;
    char *copy = arena_strdup(arena, lb_data(b), n);
    if (out_len) *out_len = n;
    if (b->on_heap) sb_free(&b->heap);
    return copy;
}

static void lb_free(LitBuf *b)
{
    if (b->on_heap) sb_free(&b->heap);
}

void lex_scan_number(Lexer *l, TokenList *out)
{
    SourceLoc loc = { l->file_id, l->line, l->col, 1u };
    LitBuf sb;
    lb_init(&sb);
    bool is_float = false;
    bool is_hex = false;

    char c = lex_peek(l, 0);
    if (c == '0') {
        char n = lex_peek(l, 1);
        if (n == 'x' || n == 'X') {
            is_hex = true;
            lb_push(&sb, lex_advance(l));
            lb_push(&sb, lex_advance(l));
        } else if (n == 'b' || n == 'B') {
            lb_push(&sb, lex_advance(l));
            lb_push(&sb, lex_advance(l));
        }
    }

    while (l->pos < l->len) {
        c = lex_peek(l, 0);
        if (c == '_') {
            char n = lex_peek(l, 1);
            if (n == 'u' || n == 'i' || n == 'f') {
                lex_advance(l);
                break;
            }
            lex_advance(l);
            continue;
        }
        if (is_hex ? isxdigit((unsigned char)c)
                   : isdigit((unsigned char)c)) {
            lb_push(&sb, lex_advance(l));
            continue;
        }
        if (c == '.' && lex_peek(l, 1) != '.' && lex_peek(l, 1) != '<' &&
            !is_float) {
            is_float = true;
            lb_push(&sb, lex_advance(l));
            continue;
        }
        if (((!is_hex && (c == 'e' || c == 'E')) ||
             (is_hex && (c == 'p' || c == 'P')))) {
            is_float = true;
            lb_push(&sb, lex_advance(l));
            char sgn = lex_peek(l, 0);
            if (sgn == '+' || sgn == '-') {
                lb_push(&sb, lex_advance(l));
            }
            continue;
        }
        break;
    }

    while (l->pos < l->len) {
        char s = lex_peek(l, 0);
        if (isalnum((unsigned char)s)) {
            if (s == 'f' || s == 'F') {
                if (!is_hex) {
                    is_float = true;
                }
            }
            lb_push(&sb, lex_advance(l));
        } else {
            break;
        }
    }

    size_t nlen = 0u;
    char *copy = lb_finish(&sb, l->arena, &nlen);
    loc.len = (uint32_t)(nlen ? nlen : 1u);
    lex_push_tok(l, out, is_float ? TOK_FLOAT : TOK_INT, loc, copy, nlen);
}

static void trim_multiline(const LitBuf *sb, Arena *arena,
                           char **out_ptr, size_t *out_len)
{
    const char *s = lb_data(sb);
    size_t len = sb->len;
    if (len > 0u && s[0] == '\n') {
        s++;
        len--;
    }

    size_t min_indent = (size_t)-1;
    size_t i = 0u;
    while (i < len) {
        size_t ls = i;
        while (i < len && (s[i] == ' ' || s[i] == '\t')) {
            i++;
        }
        if (i < len && s[i] != '\n') {
            size_t ind = i - ls;
            if (ind < min_indent) {
                min_indent = ind;
            }
        }
        while (i < len && s[i] != '\n') {
            i++;
        }
        if (i < len && s[i] == '\n') {
            i++;
        }
    }
    if (min_indent == (size_t)-1) {
        min_indent = 0u;
    }

    LitBuf out;
    lb_init(&out);
    i = 0u;
    while (i < len) {
        size_t skip = 0u;
        while (skip < min_indent && i + skip < len &&
               (s[i + skip] == ' ' || s[i + skip] == '\t')) {
            skip++;
        }
        i += skip;
        while (i < len && s[i] != '\n') {
            lb_push(&out, s[i++]);
        }
        if (i < len && s[i] == '\n') {
            lb_push(&out, s[i++]);
        }
    }

    const char *odata = lb_data(&out);
    size_t olen = out.len;
    if (olen > 0u && odata[olen - 1u] == '\n') {
        olen--;
    }
    *out_ptr = arena_strdup(arena, odata, olen);
    *out_len = olen;
    lb_free(&out);
}

static void scan_escape_into(Lexer *l, LitBuf *sb)
{
    lb_push(sb, lex_advance(l));
    if (l->pos < l->len) {
        lb_push(sb, lex_advance(l));
    }
}

void lex_scan_string(Lexer *l, TokenList *out, bool is_wide,
                     bool is_raw, bool is_multi, bool is_interp_cont)
{
    SourceLoc loc = { l->file_id, l->line, l->col, 1u };
    LitBuf sb;
    lb_init(&sb);

    if (!is_interp_cont) {
        lex_advance(l);
        if (is_multi) {
            lex_advance(l);
            lex_advance(l);
        }
    }

    while (l->pos < l->len) {
        char c = lex_peek(l, 0);
        if (is_multi) {
            if (c == '"' && lex_peek(l, 1) == '"' && lex_peek(l, 2) == '"') {
                lex_advance(l);
                lex_advance(l);
                lex_advance(l);
                char *trimmed = NULL;
                size_t tlen = 0u;
                trim_multiline(&sb, l->arena, &trimmed, &tlen);
                lex_push_tok(l, out, TOK_STRING, loc, trimmed, tlen);
                lb_free(&sb);
                return;
            }
            lb_push(&sb, lex_advance(l));
            continue;
        }
        if (is_raw) {
            if (c == '"') {
                lex_advance(l);
                size_t slen = 0u;
                char *copy = lb_finish(&sb, l->arena, &slen);
                loc.len = (uint32_t)(slen + 2u);
                lex_push_tok(l, out, TOK_RAW_STRING, loc, copy, slen);
                return;
            }
            lb_push(&sb, lex_advance(l));
            continue;
        }
        if (c == '\\' && lex_peek(l, 1) == '$') {
            lex_advance(l);
            lb_push(&sb, lex_advance(l));
            continue;
        }
        if (c == '\\') {
            scan_escape_into(l, &sb);
            continue;
        }
        if (c == '$' && lex_peek(l, 1) == '{') {
            lex_advance(l);
            lex_advance(l);
            if (l->interp_top + 1 < 32) {
                l->interp_stack[++l->interp_top].is_wide = is_wide;
                l->interp_stack[l->interp_top].brace_depth = 0;
            } else {
                diag_error(l->diag, loc,
                           "string interpolation too deeply nested");
            }
            size_t slen = 0u;
            char *copy = lb_finish(&sb, l->arena, &slen);
            TokenKind k;
            if (is_wide) {
                k = is_interp_cont ? TOK_WINTERP_MID : TOK_WINTERP_START;
            } else {
                k = is_interp_cont ? TOK_INTERP_MID : TOK_INTERP_START;
            }
            lex_push_tok(l, out, k, loc, copy, slen);
            return;
        }
        if (c == '"') {
            lex_advance(l);
            size_t slen = 0u;
            char *copy = lb_finish(&sb, l->arena, &slen);
            TokenKind k;
            if (is_interp_cont) {
                k = is_wide ? TOK_WINTERP_END : TOK_INTERP_END;
            } else {
                k = is_wide ? TOK_WSTRING : TOK_STRING;
            }
            loc.len = (uint32_t)(slen + 2u);
            lex_push_tok(l, out, k, loc, copy, slen);
            return;
        }
        if (c == '\n' || c == '\r') {
            break;
        }
        lb_push(&sb, lex_advance(l));
    }

    diag_error(l->diag, loc, "unterminated string literal");
    lb_free(&sb);
}

void lex_scan_char(Lexer *l, TokenList *out, bool is_wide)
{
    SourceLoc loc = { l->file_id, l->line, l->col, 1u };
    LitBuf sb;
    lb_init(&sb);
    lex_advance(l);

    while (l->pos < l->len) {
        char c = lex_peek(l, 0);
        if (c == '\\') {
            scan_escape_into(l, &sb);
            continue;
        }
        if (c == '\'') {
            lex_advance(l);
            size_t clen = 0u;
            char *copy = lb_finish(&sb, l->arena, &clen);
            loc.len = (uint32_t)(clen + 2u);
            lex_push_tok(l, out, is_wide ? TOK_WCHAR : TOK_CHAR,
                         loc, copy, clen);
            return;
        }
        if (c == '\n' || c == '\r') {
            break;
        }
        lb_push(&sb, lex_advance(l));
    }

    diag_error(l->diag, loc, "unterminated character literal");
    lb_free(&sb);
}
