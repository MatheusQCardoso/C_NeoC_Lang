/* NeoC self-hosted semantic analyzer test */

include "sema"

static bool nc_analyze_file(const char *path, Arena *a, InternTable *it,
                            DiagEngine *d, StdUsage *u, LoadedUnit *lu,
                            Sema *s) {
    nc_std_usage_init(u)
    nc_loader_init(lu)
    if (!nc_loader_load_file(lu, a, it, d, u, path)) return false
    return nc_sema_check_unit(s, a, it, d, u, lu)
}

test "nc sema core and generics" {
    const char *hp = "/tmp/nc_sema_helpers.nc"
    const char *mp = "/tmp/nc_sema_main.nc"
    StrBuf hs
    StrBuf ms
    nc_sb_init(&hs)
    nc_sb_init(&ms)
    nc_sb_append(&hs, "static i32 secret() => 7\n")
    nc_sb_append(&hs, "i32 add_secret(i32 x) => x + secret()\n")
    nc_sb_append(&hs, "struct Rect { f64 w; f64 h }\n")
    nc_sb_append(&hs, "f64 Rect.area() => self.w * self.h\n")
    nc_sb_append(&hs, "void Rect.scale(f64 f) { self.w *= f }\n")
    nc_sb_append(&hs, "bool i32.is_even() => self % 2 == 0\n")
    nc_sb_append(&hs, "struct Cfg { i32 a = 1; i32 b = 2 }\n")
    nc_sb_append(&hs, "T id<T>(T x) => x\n")
    nc_sb_append(&ms, "include \"nc_sema_helpers\"\n")
    nc_sb_append(&ms, "i32 main() {\n")
    nc_sb_append(&ms, "    Cfg c = Cfg{ .b = 9 }\n")
    nc_sb_append(&ms, "    i32 v = id(add_secret(c.a))\n")
    nc_sb_append(&ms, "    return v.is_even() ? 0 : 1\n")
    nc_sb_append(&ms, "}\n")
    assert(nc_plat_write_file(hp, nc_sb_cstr(&hs), hs.len))
    assert(nc_plat_write_file(mp, nc_sb_cstr(&ms), ms.len))
    nc_sb_free(&hs)
    nc_sb_free(&ms)
    defer {
        remove(hp)
        remove(mp)
    }

    Arena a
    InternTable it
    DiagEngine d
    StdUsage u
    LoadedUnit lu
    Sema s
    nc_arena_init(&a, 0)
    nc_intern_init(&it, &a)
    nc_diag_init(&d, stderr)
    d.use_color = false
    defer {
        nc_loader_free(&lu)
        nc_diag_free(&d)
        nc_intern_free(&it)
        nc_arena_free(&a)
    }
    assert(nc_analyze_file(mp, &a, &it, &d, &u, &lu, &s))
    assert(lu.file_count == 2)
    assert((u.headers & NC_STD_STDINT) != 0)
    assert((u.headers & NC_STD_STDIO) == 0)
    assert((u.headers & NC_STD_MATH) == 0)
    Symbol *area = nc_s_lookup_method(&s, "Rect", "area")
    Symbol *scale = nc_s_lookup_method(&s, "Rect", "scale")
    assert(area != nil && area->decl->is_method_const)
    assert(scale != nil && !scale->decl->is_method_const)
    Symbol *sec = nc_s_lookup(&s, "secret")
    assert(sec != nil && strstr(sec->c_name, "__nc_f") != nil)
    assert(s.mono_func_count == 1)
    assert(s.scope_depth == 0)

    const char *bp = "/tmp/nc_sema_bad.nc"
    const char *bad_0 = "void f() { guard (1) else { i32 x = 0 } }\n"
    const char *bad_1 = "enum C { R }\nvoid f() { println(\"\${.R}\") }\n"
    const char *bad_2 = "struct R{f64 w}\nvoid R.a(){}\nvoid f(){R.a()}\n"
    const char *bad_3 = "struct R { f64 w }\nvoid f(R *p) { f64 x = p.w }\n"
    const char *bad_4 = "void f(i32 x) { const wstr s = L\"hi \${x}\" }\n"
    const char *bad_5 = "void f() { fail EmptyError }\n"
    const char *[6] bads = { bad_0, bad_1, bad_2, bad_3, bad_4, bad_5 }
    defer remove(bp)

    for (usize i = 0; i < 6; ++i) {
        assert(nc_plat_write_file(bp, bads[i], strlen(bads[i])))
        FILE *sink = fopen("/tmp/nc_sema_sink.tmp", "wb")
        assert(sink != nil)
        Arena ba
        InternTable bit
        DiagEngine bd
        StdUsage bu
        LoadedUnit blu
        Sema bs
        nc_arena_init(&ba, 0)
        nc_intern_init(&bit, &ba)
        nc_diag_init(&bd, sink)
        bd.use_color = false
        assert(!nc_analyze_file(bp, &ba, &bit, &bd, &bu, &blu, &bs))
        assert(bd.error_count > 0)
        nc_loader_free(&blu)
        nc_diag_free(&bd)
        nc_intern_free(&bit)
        nc_arena_free(&ba)
        fclose(sink)
        remove("/tmp/nc_sema_sink.tmp")
    }
}
