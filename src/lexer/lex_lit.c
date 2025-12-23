#include "lexer/lexer.h"

#include <ctype.h>
#include <string.h>

void lex_scan_number(Lexer *l, TokenList *out)
{
    SourceLoc loc = { l->file_id, l->line, l->col, 1u };
    StrBuf sb;
    sb_init(&sb);
    bool is_float = false;
    bool is_hex = false;

    char c = lex_peek(l, 0);
    if (c == '0') {
        char n = lex_peek(l, 1);
        if (n == 'x' || n == 'X') {
            is_hex = true;
            sb_append_c(&sb, lex_advance(l));
            sb_append_c(&sb, lex_advance(l));
        } else if (n == 'b' || n == 'B') {
            sb_append_c(&sb, lex_advance(l));
            sb_append_c(&sb, lex_advance(l));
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
        if (isxdigit((unsigned char)c)) {
            sb_append_c(&sb, lex_advance(l));
            continue;
        }
        if (c == '.' && lex_peek(l, 1) != '.' && lex_peek(l, 1) != '<' &&
            !is_float) {
            is_float = true;
            sb_append_c(&sb, lex_advance(l));
            continue;
        }
        if (((!is_hex && (c == 'e' || c == 'E')) ||
             (is_hex && (c == 'p' || c == 'P')))) {
            is_float = true;
            sb_append_c(&sb, lex_advance(l));
            char sgn = lex_peek(l, 0);
            if (sgn == '+' || sgn == '-') {
                sb_append_c(&sb, lex_advance(l));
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
            sb_append_c(&sb, lex_advance(l));
        } else {
            break;
        }
    }

    char *copy = arena_strdup(l->arena, sb_cstr(&sb), sb.len);
    loc.len = (uint32_t)(sb.len ? sb.len : 1u);
    lex_push_tok(l, out, is_float ? TOK_FLOAT : TOK_INT, loc, copy, sb.len);
    sb_free(&sb);
}

static void trim_multiline(StrBuf *sb, Arena *arena,
                           char **out_ptr, size_t *out_len)
{
    const char *s = sb_cstr(sb);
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

    StrBuf out;
    sb_init(&out);
    i = 0u;
    while (i < len) {
        size_t skip = 0u;
        while (skip < min_indent && i + skip < len &&
               (s[i + skip] == ' ' || s[i + skip] == '\t')) {
            skip++;
        }
        i += skip;
        while (i < len && s[i] != '\n') {
            sb_append_c(&out, s[i++]);
        }
        if (i < len && s[i] == '\n') {
            sb_append_c(&out, s[i++]);
        }
    }

    size_t olen = out.len;
    if (olen > 0u && out.data[olen - 1u] == '\n') {
        olen--;
    }
    *out_ptr = arena_strdup(arena, sb_cstr(&out), olen);
    *out_len = olen;
    sb_free(&out);
}

static void scan_escape_into(Lexer *l, StrBuf *sb)
{
    sb_append_c(sb, lex_advance(l));
    if (l->pos < l->len) {
        sb_append_c(sb, lex_advance(l));
    }
}

void lex_scan_string(Lexer *l, TokenList *out, bool is_wide,
                     bool is_raw, bool is_multi, bool is_interp_cont)
{
    SourceLoc loc = { l->file_id, l->line, l->col, 1u };
    StrBuf sb;
    sb_init(&sb);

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
                sb_free(&sb);
                return;
            }
            sb_append_c(&sb, lex_advance(l));
            continue;
        }
        if (is_raw) {
            if (c == '"') {
                lex_advance(l);
                char *copy = arena_strdup(l->arena, sb_cstr(&sb), sb.len);
                loc.len = (uint32_t)(sb.len + 2u);
                lex_push_tok(l, out, TOK_RAW_STRING, loc, copy, sb.len);
                sb_free(&sb);
                return;
            }
            sb_append_c(&sb, lex_advance(l));
            continue;
        }
        if (c == '\\' && lex_peek(l, 1) == '$') {
            lex_advance(l);
            sb_append_c(&sb, lex_advance(l));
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
            char *copy = arena_strdup(l->arena, sb_cstr(&sb), sb.len);
            TokenKind k;
            if (is_wide) {
                k = is_interp_cont ? TOK_WINTERP_MID : TOK_WINTERP_START;
            } else {
                k = is_interp_cont ? TOK_INTERP_MID : TOK_INTERP_START;
            }
            lex_push_tok(l, out, k, loc, copy, sb.len);
            sb_free(&sb);
            return;
        }
        if (c == '"') {
            lex_advance(l);
            char *copy = arena_strdup(l->arena, sb_cstr(&sb), sb.len);
            TokenKind k;
            if (is_interp_cont) {
                k = is_wide ? TOK_WINTERP_END : TOK_INTERP_END;
            } else {
                k = is_wide ? TOK_WSTRING : TOK_STRING;
            }
            loc.len = (uint32_t)(sb.len + 2u);
            lex_push_tok(l, out, k, loc, copy, sb.len);
            sb_free(&sb);
            return;
        }
        if (c == '\n' || c == '\r') {
            break;
        }
        sb_append_c(&sb, lex_advance(l));
    }

    diag_error(l->diag, loc, "unterminated string literal");
    sb_free(&sb);
}

void lex_scan_char(Lexer *l, TokenList *out, bool is_wide)
{
    SourceLoc loc = { l->file_id, l->line, l->col, 1u };
    StrBuf sb;
    sb_init(&sb);
    lex_advance(l);

    while (l->pos < l->len) {
        char c = lex_peek(l, 0);
        if (c == '\\') {
            scan_escape_into(l, &sb);
            continue;
        }
        if (c == '\'') {
            lex_advance(l);
            char *copy = arena_strdup(l->arena, sb_cstr(&sb), sb.len);
            loc.len = (uint32_t)(sb.len + 2u);
            lex_push_tok(l, out, is_wide ? TOK_WCHAR : TOK_CHAR,
                         loc, copy, sb.len);
            sb_free(&sb);
            return;
        }
        if (c == '\n' || c == '\r') {
            break;
        }
        sb_append_c(&sb, lex_advance(l));
    }

    diag_error(l->diag, loc, "unterminated character literal");
    sb_free(&sb);
}
