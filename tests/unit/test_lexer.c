#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "lexer/lexer.h"

#include <assert.h>
#include <stdio.h>
#include <string.h>

static bool lex_str(const char *src, Arena *a, InternTable *it,
                    DiagEngine *d, TokenList *out)
{
    uint32_t fid = diag_add_file(d, "test.nc", src, strlen(src));
    return lex_file(a, it, d, fid, src, strlen(src), out);
}

static void test_shebang_crlf_and_newlines(void)
{
    Arena a; InternTable it; DiagEngine d; TokenList toks;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    const char *src =
        "#!/usr/bin/env neoc\r\n"
        "i32 a = 1 +\r\n"
        "    2\r\n"
        "*p = 5\r\n"
        "foo(\r\n"
        "  1,\r\n"
        "  2\r\n"
        ")\r\n"
        "return\r\n";

    assert(lex_str(src, &a, &it, &d, &toks));
    assert(toks.items[0].kind == TOK_KW_I32);
    assert(toks.items[0].loc.line == 2u);
    assert(toks.items[1].kind == TOK_IDENT);
    assert(toks.items[2].kind == TOK_EQ);
    assert(toks.items[3].kind == TOK_INT);
    assert(toks.items[4].kind == TOK_PLUS);
    /* Newline after `+` suppressed! */
    assert(toks.items[5].kind == TOK_INT);
    assert(toks.items[6].kind == TOK_NEWLINE);
    /* Leading `*` starts a new statement! */
    assert(toks.items[7].kind == TOK_STAR);
    assert(toks.items[8].kind == TOK_IDENT);
    assert(toks.items[9].kind == TOK_EQ);
    assert(toks.items[10].kind == TOK_INT);
    assert(toks.items[11].kind == TOK_NEWLINE);
    /* Inside parens newlines are suppressed */
    assert(toks.items[12].kind == TOK_IDENT);
    assert(toks.items[13].kind == TOK_LPAREN);
    assert(toks.items[14].kind == TOK_INT);
    assert(toks.items[15].kind == TOK_COMMA);
    assert(toks.items[16].kind == TOK_INT);
    assert(toks.items[17].kind == TOK_RPAREN);
    assert(toks.items[18].kind == TOK_NEWLINE);
    assert(toks.items[19].kind == TOK_KW_RETURN);
    assert(toks.items[20].kind == TOK_NEWLINE);
    assert(toks.items[21].kind == TOK_EOF);
    lex_free_tokens(&toks);

    diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_literals_and_ops(void)
{
    Arena a; InternTable it; DiagEngine d; TokenList toks;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    const char *src =
        "1_000_000 0b1010_0101_u8 0xFF_80_u32 0x1.8p1 "
        "r\"a\\b\" L\"wide\" L'\\n' "
        "0..<10 0...10 +% -% *% +| -| *| ?? => ->\n";

    assert(lex_str(src, &a, &it, &d, &toks));
    assert(toks.items[0].kind == TOK_INT);
    assert(strcmp(toks.items[0].text, "1000000") == 0);
    assert(toks.items[1].kind == TOK_INT);
    assert(strcmp(toks.items[1].text, "0b10100101u8") == 0);
    assert(toks.items[2].kind == TOK_INT);
    assert(strcmp(toks.items[2].text, "0xFF80u32") == 0);
    assert(toks.items[3].kind == TOK_FLOAT);
    assert(strcmp(toks.items[3].text, "0x1.8p1") == 0);
    assert(toks.items[4].kind == TOK_RAW_STRING);
    assert(strcmp(toks.items[4].text, "a\\b") == 0);
    assert(toks.items[5].kind == TOK_WSTRING);
    assert(strcmp(toks.items[5].text, "wide") == 0);
    assert(toks.items[6].kind == TOK_WCHAR);
    assert(toks.items[7].kind == TOK_INT);
    assert(toks.items[8].kind == TOK_DOTDOTLT);
    assert(toks.items[9].kind == TOK_INT);
    assert(toks.items[10].kind == TOK_INT);
    assert(toks.items[11].kind == TOK_ELLIPSIS);
    assert(toks.items[12].kind == TOK_INT);
    assert(toks.items[13].kind == TOK_PLUS_PCT);
    assert(toks.items[14].kind == TOK_MINUS_PCT);
    assert(toks.items[15].kind == TOK_STAR_PCT);
    assert(toks.items[16].kind == TOK_PLUS_PIPE);
    assert(toks.items[17].kind == TOK_MINUS_PIPE);
    assert(toks.items[18].kind == TOK_STAR_PIPE);
    assert(toks.items[19].kind == TOK_QQUESTION);
    assert(toks.items[20].kind == TOK_FATARROW);
    assert(toks.items[21].kind == TOK_ARROW);
    lex_free_tokens(&toks);

    diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_interpolation_and_multiline(void)
{
    Arena a; InternTable it; DiagEngine d; TokenList toks;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    const char *src =
        "\"hi ${x} and ${y + 1}!\" L\"w=${z}\" \"\\$lit\"\n"
        "\"\"\"\n    line1\n    line2\n    \"\"\"\n";

    assert(lex_str(src, &a, &it, &d, &toks));
    assert(toks.items[0].kind == TOK_INTERP_START);
    assert(strcmp(toks.items[0].text, "hi ") == 0);
    assert(toks.items[1].kind == TOK_IDENT);
    assert(toks.items[2].kind == TOK_INTERP_MID);
    assert(strcmp(toks.items[2].text, " and ") == 0);
    assert(toks.items[3].kind == TOK_IDENT);
    assert(toks.items[4].kind == TOK_PLUS);
    assert(toks.items[5].kind == TOK_INT);
    assert(toks.items[6].kind == TOK_INTERP_END);
    assert(strcmp(toks.items[6].text, "!") == 0);
    assert(toks.items[7].kind == TOK_WINTERP_START);
    assert(toks.items[8].kind == TOK_IDENT);
    assert(toks.items[9].kind == TOK_WINTERP_END);
    assert(toks.items[10].kind == TOK_STRING);
    assert(strcmp(toks.items[10].text, "$lit") == 0);
    assert(toks.items[11].kind == TOK_NEWLINE);
    assert(toks.items[12].kind == TOK_STRING);
    assert(strcmp(toks.items[12].text, "line1\nline2") == 0);
    lex_free_tokens(&toks);

    diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_preproc_and_errors(void)
{
    Arena a; InternTable it; DiagEngine d; TokenList toks;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    const char *src = "#define FOO 1 \\\n    + 2\nint nil = 0\n";
    assert(lex_str(src, &a, &it, &d, &toks));
    assert(toks.items[0].kind == TOK_PREPROC);
    /* `nil` stays TOK_IDENT for legacy C compatibility! */
    assert(toks.items[2].kind == TOK_KW_INT);
    assert(toks.items[3].kind == TOK_IDENT);
    assert(strcmp(toks.items[3].text, "nil") == 0);
    lex_free_tokens(&toks);

    FILE *sink = tmpfile();
    DiagEngine d2;
    diag_init(&d2, sink);
    d2.use_color = false;
    assert(!lex_str("\"unterminated\n", &a, &it, &d2, &toks));
    lex_free_tokens(&toks);
    assert(d2.error_count == 1u);
    diag_free(&d2);
    fclose(sink);

    diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_kw_buckets(void)
{
    assert(lex_lookup_kw("do", 2u) == TOK_KW_DO);
    assert(lex_lookup_kw("i32", 3u) == TOK_KW_I32);
    assert(lex_lookup_kw("void", 4u) == TOK_KW_VOID);
    assert(lex_lookup_kw("Error", 5u) == TOK_KW_ERROR_TYPE);
    assert(lex_lookup_kw("switch", 6u) == TOK_KW_SWITCH);
    assert(lex_lookup_kw("_Atomic", 7u) == TOK_KW_ATOMIC);
    assert(lex_lookup_kw("comptime", 8u) == TOK_KW_COMPTIME);
    assert(lex_lookup_kw("_Noreturn", 9u) == TOK_KW_NORETURN);
    assert(lex_lookup_kw("thread_local", 12u) == TOK_KW_THREAD_LOCAL);
    assert(lex_lookup_kw("_Thread_local", 13u) == TOK_KW_THREAD_LOCAL_C);
    assert(lex_lookup_kw("static_assert", 13u) == TOK_KW_STATIC_ASSERT);
    assert(lex_lookup_kw("_Static_assert", 14u) == TOK_KW_STATIC_ASSERT_C);
    assert(lex_lookup_kw("error", 5u) == TOK_IDENT);
    assert(lex_lookup_kw("nil", 3u) == TOK_IDENT);
    assert(lex_lookup_kw("i32x", 4u) == TOK_IDENT);
    assert(lex_lookup_kw("stat", 4u) == TOK_IDENT);

    /* Verify LitBuf heap spill for >256-byte string literal */
    char long_src[340];
    long_src[0] = '"';
    memset(long_src + 1, 'x', 320u);
    long_src[321] = '"';
    long_src[322] = '\n';
    long_src[323] = '\0';
    Arena a; InternTable it; DiagEngine d; TokenList toks;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;
    assert(lex_str(long_src, &a, &it, &d, &toks));
    assert(toks.items[0].kind == TOK_STRING && toks.items[0].len == 320u);
    lex_free_tokens(&toks);
    diag_free(&d); intern_free(&it); arena_free(&a);
}

int main(void)
{
    test_shebang_crlf_and_newlines();
    test_literals_and_ops();
    test_interpolation_and_multiline();
    test_preproc_and_errors();
    test_kw_buckets();
    printf("test_lexer: all 5 suites passed\n");
    return 0;
}
