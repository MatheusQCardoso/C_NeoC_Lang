/* NeoC self-hosted parser test */

include "parse_common"
include "parse_type"
include "parse_expr_ext"
include "parse_expr"
include "parse_stmt"
include "parse_decl"

test "nc parser core" {
    Arena a
    InternTable it
    DiagEngine d
    StrBuf sb
    TokenList tl
    AstFile af
    nc_arena_init(&a, 0)
    nc_intern_init(&it, &a)
    nc_diag_init(&d, stderr)
    nc_sb_init(&sb)
    defer {
        nc_sb_free(&sb)
        nc_diag_free(&d)
        nc_intern_free(&it)
        nc_arena_free(&a)
    }

    nc_sb_append(&sb, "include \"foo\"\n")
    nc_sb_append(&sb, "struct Box<T> {\n")
    nc_sb_append(&sb, "    alignas(16) T val\n")
    nc_sb_append(&sb, "}\n")
    nc_sb_append(&sb, "tagged union Shape { Circle(f64), Dot }\n")
    nc_sb_append(&sb, "enum Color : u8 { Red, Blue }\n")
    nc_sb_append(&sb, "enum MyErr : Error { Bad }\n")
    nc_sb_append(&sb, "i32! run(i32 x) {\n")
    nc_sb_append(&sb, "    guard (x > 0) else { fail MyErr.Bad }\n")
    nc_sb_append(&sb, "    defer { x = 0 }\n")
    nc_sb_append(&sb, "    map<str, i32> m = { \"a\": 1 }\n")
    nc_sb_append(&sb, "    const i32 y = switch (x) {\n")
    nc_sb_append(&sb, "        1 => 10,\n")
    nc_sb_append(&sb, "        default => 20,\n")
    nc_sb_append(&sb, "    }\n")
    nc_sb_append(&sb, "    struct stat st\n")
    nc_sb_append(&sb, "    return y + m[\"a\"]\n")
    nc_sb_append(&sb, "}\n")
    nc_sb_append(&sb, "bool i32.is_even() => self % 2 == 0\n")
    nc_sb_append(&sb, "test \"inner\" { assert(1) }\n")

    const char *src = nc_sb_cstr(&sb)
    u32 fid = nc_diag_add_file(&d, "sample.nc", src, sb.len)
    bool lok = nc_lex_file(&a, &it, &d, fid, src, sb.len, &tl)
    assert(lok)
    bool pok = nc_parse_file(&a, &it, &d, fid, "sample.nc", &tl, &af)
    nc_lex_free_tokens(&tl)
    assert(pok)
    assert(d.error_count == 0)
    assert(af.decl_count == 8)
    assert(af.decls[0]->kind == .DK_INCLUDE)
    assert(af.decls[1]->kind == .DK_STRUCT)
    assert(af.decls[1]->type_param_count == 1)
    assert(af.decls[2]->kind == .DK_TAGGED_UNION)
    assert(af.decls[3]->kind == .DK_ENUM)
    assert(af.decls[4]->kind == .DK_ERROR)
    assert(af.decls[5]->kind == .DK_FUNC)
    assert(af.decls[5]->body->stmt_count == 6)
    assert(af.decls[5]->body->stmts[4]->var_type->c_tag == 1)
    assert(af.decls[6]->kind == .DK_FUNC)
    assert(strcmp(af.decls[6]->owner_type, "i32") == 0)
    assert(af.decls[7]->kind == .DK_TEST)
}
