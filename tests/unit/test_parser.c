#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "lexer/lexer.h"
#include "parser/parser.h"

#include <assert.h>
#include <stdio.h>
#include <string.h>

static bool parse_src(const char *src, Arena *a, InternTable *it,
                      DiagEngine *d, AstFile *out)
{
    uint32_t fid = diag_add_file(d, "test.nc", src, strlen(src));
    TokenList toks;
    if (!lex_file(a, it, d, fid, src, strlen(src), &toks)) {
        lex_free_tokens(&toks);
        return false;
    }
    bool ok = parse_file(a, it, d, fid, "test.nc", &toks, out);
    lex_free_tokens(&toks);
    return ok;
}

static void test_neoc_decls_and_methods(void)
{
    Arena a; InternTable it; DiagEngine d; AstFile af;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    const char *src =
        "include \"helpers.nc\"\n"
        "include <zlib.h>\n"
        "enum Color : u8 { Red, Green = 4, Blue }\n"
        "enum ParseError : Error { Empty, Bad }\n"
        "packed struct Flags { u8 r:1\n u8 w:1 }\n"
        "struct Rect { f64 w = 1.0\n f64 h = 1.0 }\n"
        "f64 Rect.area() => self.w * self.h\n"
        "typedef fn<i32, i32>i32 BinOp\n"
        "i64! parse(const str s) {\n"
        "    guard (s.len > 0) else { fail ParseError.Empty }\n"
        "    i32 *p = calloc<i32>(4) catch return 0\n"
        "    defer free(p)\n"
        "    return 42\n"
        "}\n"
        "test \"basic\" { assert(1 == 1) }\n";

    assert(parse_src(src, &a, &it, &d, &af));
    assert(af.decl_count == 10u);
    assert(af.decls[0]->kind == DK_INCLUDE);
    assert(!af.decls[0]->is_angle);
    assert(af.decls[1]->kind == DK_INCLUDE);
    assert(af.decls[1]->is_angle);
    assert(af.decls[2]->kind == DK_ENUM);
    assert(af.decls[2]->item_count == 3u);
    assert(af.decls[3]->kind == DK_ERROR);
    assert(af.decls[4]->kind == DK_STRUCT && af.decls[4]->is_packed);
    assert(af.decls[5]->kind == DK_STRUCT);
    assert(af.decls[6]->kind == DK_FUNC && af.decls[6]->owner_type != NULL);
    assert(af.decls[7]->kind == DK_TYPEDEF && af.decls[7]->ty->kind == TY_FN);
    assert(af.decls[8]->kind == DK_FUNC && af.decls[8]->ty->kind == TY_RESULT);
    assert(af.decls[9]->kind == DK_TEST);

    diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_control_flow_and_c11(void)
{
    Arena a; InternTable it; DiagEngine d; AstFile af;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    const char *src =
        "i32 main(const str[] args)\n"
        "{\n"
        "    i32[4] arr = {1, 2, 3, 4}\n"
        "    i32[] mid = arr[1..<3]\n"
        "    i32 x = switch (arr[0]) {\n"
        "        ..<0 => -1,\n"
        "        1 | 2 => 10,\n"
        "        default => 0,\n"
        "    }\n"
        "    for (i32 k in 0..<4) x += k\n"
        "    for (usize i, i32 v in mid) x += v + (i32)i\n"
        "    for (int j = 0; j < 2; j++) { x += j; }\n"
        "    switch (x) { case 0: break; default: x++; break; }\n"
        "    return (int)x\n"
        "}\n";

    assert(parse_src(src, &a, &it, &d, &af));
    assert(af.decl_count == 1u);
    assert(af.decls[0]->body->stmt_count == 8u);
    assert(af.decls[0]->body->stmts[3]->kind == ST_FOR_RANGE);
    assert(af.decls[0]->body->stmts[4]->kind == ST_FOR_SLICE);
    assert(af.decls[0]->body->stmts[5]->kind == ST_FOR_C);
    assert(af.decls[0]->body->stmts[6]->kind == ST_SWITCH_C);

    diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_syntax_errors(void)
{
    Arena a; InternTable it; DiagEngine d; AstFile af;
    FILE *sink = tmpfile();
    assert(sink != NULL);
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, sink);
    d.use_color = false;

    const char *bad = "i32 foo( { return 1 }\n";
    assert(!parse_src(bad, &a, &it, &d, &af));
    assert(d.error_count > 0u);

    diag_free(&d); intern_free(&it); arena_free(&a);
    fclose(sink);
}

int main(void)
{
    test_neoc_decls_and_methods();
    test_control_flow_and_c11();
    test_syntax_errors();
    printf("test_parser: all 3 suites passed\n");
    return 0;
}
