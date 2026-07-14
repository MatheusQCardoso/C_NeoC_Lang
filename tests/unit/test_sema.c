#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "loader/loader.h"
#include "platform.h"
#include "sema/sema.h"

#include <assert.h>
#include <stdio.h>
#include <string.h>

#if defined(__LP64__) || defined(_WIN64)
_Static_assert(sizeof(Symbol) == 56u, "Symbol should be 56 bytes on 64-bit");
#endif

static bool analyze_file(const char *path, Arena *a, InternTable *it,
                         DiagEngine *d, StdUsage *u, LoadedUnit *lu, Sema *s)
{
    std_usage_init(u);
    loader_init(lu);
    if (!loader_load_file(lu, a, it, d, u, path)) {
        return false;
    }
    return sema_check_unit(s, a, it, d, u, lu);
}

static void test_multifile_and_std_minimality(void)
{
    const char *h = "tests/tmp/sema_helpers.nc";
    const char *m = "tests/tmp/sema_main.nc";
    const char *h_src =
        "static i32 secret() => 7\n"
        "i32 add_secret(i32 x) => x + secret()\n"
        "struct Rect { f64 w; f64 h }\n"
        "f64 Rect.area() => self.w * self.h\n"
        "void Rect.scale(f64 f) { self.w *= f }\n";
    const char *m_src =
        "include \"sema_helpers\"\n"
        "i32 main() { return add_secret(1) }\n";

    assert(plat_write_file(h, h_src, strlen(h_src)));
    assert(plat_write_file(m, m_src, strlen(m_src)));

    Arena a; InternTable it; DiagEngine d; StdUsage u; LoadedUnit lu; Sema s;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;

    assert(analyze_file(m, &a, &it, &d, &u, &lu, &s));
    assert(lu.file_count == 2u);
    /* Only stdint.h is referenced! No stdio/stdlib/math/wchar! */
    assert((u.headers & STD_STDINT) != 0u);
    assert((u.headers & STD_STDIO) == 0u);
    assert((u.headers & STD_STDLIB) == 0u);
    assert((u.headers & STD_MATH) == 0u);
    assert((u.headers & STD_WCHAR) == 0u);
    assert(!u.needs_libm);

    /* Verify implicit self const inference */
    Symbol *area = s_lookup_method(&s, "Rect", "area");
    Symbol *scale = s_lookup_method(&s, "Rect", "scale");
    assert(area && area->decl->is_method_const);
    assert(scale && !scale->decl->is_method_const);

    /* Verify unity static mangling */
    Symbol *sec = s_lookup(&s, "secret");
    assert(sec && strstr(sec->c_name, "__nc_f") != NULL);

    loader_free(&lu); diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_negative_diagnostics(void)
{
    const char *bad_files[] = {
        "void f() { guard (1) else { i32 x = 0 } }\n",
        "enum Color { Red }\nvoid f() { println(\"${.Red}\") }\n",
        "struct R { f64 w }\nvoid R.a() {}\nvoid f() { R.a() }\n",
        "struct R { f64 w }\nvoid f(R *p) { f64 x = p.w }\n",
        "void f(i32 x) { const wstr s = L\"hi ${x}\" }\n",
        "void f() { fail EmptyError }\n"
    };
    const char *path = "tests/tmp/sema_bad.nc";

    for (size_t i = 0; i < sizeof(bad_files) / sizeof(bad_files[0]); ++i) {
        assert(plat_write_file(path, bad_files[i], strlen(bad_files[i])));
        FILE *sink = tmpfile();
        Arena a; InternTable it; DiagEngine d; StdUsage u;
        LoadedUnit lu; Sema s;
        arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, sink);
        d.use_color = false;
        assert(!analyze_file(path, &a, &it, &d, &u, &lu, &s));
        assert(d.error_count > 0u);
        loader_free(&lu); diag_free(&d); intern_free(&it); arena_free(&a);
        fclose(sink);
    }
}

static void test_fast_lookups(void)
{
    /* Binary search over sorted STD_SYMS boundary & negative entries */
    StdUsage u;
    std_usage_init(&u);
    assert(std_mark_symbol(&u, "CHAR_BIT"));
    assert(std_mark_symbol(&u, "_popen"));
    assert(std_mark_symbol(&u, "assert"));
    assert(std_mark_symbol(&u, "printf"));
    assert(std_mark_symbol(&u, "sqrt"));
    assert(std_mark_symbol(&u, "va_list"));
    assert(std_mark_symbol(&u, "wprintf"));
    assert(!std_mark_symbol(&u, "not_a_std_sym"));
    assert(u.needs_libm);
    assert((u.headers & STD_LIMITS) != 0u);
    assert((u.headers & STD_STDIO) != 0u);
    assert((u.headers & STD_ASSERT) != 0u);
    assert((u.headers & STD_MATH) != 0u);
    assert((u.headers & STD_STDARG) != 0u);
    assert((u.headers & STD_WCHAR) != 0u);

    /* Duplicate static symbols across two files + hash table rehash (>64) */
    const char *f1 = "tests/tmp/sema_dup1.nc";
    const char *f2 = "tests/tmp/sema_dup2.nc";
    StrBuf b1, b2;
    sb_init(&b1);
    sb_init(&b2);
    sb_append(&b1, "static i32 shared_fn() => 1\n");
    for (int i = 0; i < 80; ++i) {
        sb_printf(&b1, "struct T%d { i32 v }\n", i);
        sb_printf(&b1, "i32 T%d.get() => self.v\n", i);
    }
    sb_append(&b2,
        "include \"sema_dup1\"\n"
        "static i32 shared_fn() => 2\n"
        "i32 main() { T79 t = { 79 }; return shared_fn() + t.get() }\n");
    assert(plat_write_file(f1, sb_cstr(&b1), b1.len));
    assert(plat_write_file(f2, sb_cstr(&b2), b2.len));
    sb_free(&b1);
    sb_free(&b2);

    Arena a; InternTable it; DiagEngine d; LoadedUnit lu; Sema s;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;
    assert(analyze_file(f2, &a, &it, &d, &u, &lu, &s));
    assert(s_lookup_type(&s, "T0") != NULL);
    assert(s_lookup_type(&s, "T79") != NULL);
    assert(s_lookup_method(&s, "T0", "get") != NULL);
    assert(s_lookup_method(&s, "T79", "get") != NULL);
    assert(s.g_types.cap >= 128u);
    assert(s.g_methods.cap >= 128u);
    s.cur_file_id = lu.files[0].file_id;
    Symbol *s0 = s_lookup(&s, "shared_fn");
    s.cur_file_id = lu.files[1].file_id;
    Symbol *s1 = s_lookup(&s, "shared_fn");
    assert(s0 && s1 && s0 != s1);
    loader_free(&lu); diag_free(&d); intern_free(&it); arena_free(&a);
}

static void test_scope_stack_and_defaults(void)
{
    const char *p = "tests/tmp/sema_scope_gen.nc";
    const char *src =
        "struct Cfg {\n"
        "    i32 a = 1; i32 b = 2; i32 c = 3; i32 d = 4;\n"
        "    i32 e = 5; i32 f = 6; i32 g = 7; i32 h = 8;\n"
        "}\n"
        "T id<T>(T x) => x\n"
        "i32 main() {\n"
        "    i32 outer = 10\n"
        "    { i32 inner = 20; outer += id(inner) }\n"
        "    Cfg cfg = Cfg{ .c = 30 }\n"
        "    return outer + cfg.a + cfg.c + cfg.h\n"
        "}\n";
    assert(plat_write_file(p, src, strlen(src)));
    Arena a; InternTable it; DiagEngine d; StdUsage u; LoadedUnit lu; Sema s;
    arena_init(&a, 0u); intern_init(&it, &a); diag_init(&d, stderr);
    d.use_color = false;
    assert(analyze_file(p, &a, &it, &d, &u, &lu, &s));
    assert(s.mono_func_count == 1u);
    assert(s.scope_depth == 0u);
    loader_free(&lu); diag_free(&d); intern_free(&it); arena_free(&a);
}

int main(void)
{
    test_multifile_and_std_minimality();
    test_negative_diagnostics();
    test_fast_lookups();
    test_scope_stack_and_defaults();
    printf("test_sema: all 4 suites passed\n");
    return 0;
}
