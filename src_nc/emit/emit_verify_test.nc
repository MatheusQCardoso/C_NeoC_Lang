/* NeoC self-hosted C11 emitter end-to-end test */

include "emit_unit"

static bool nc_emit_compile_src(const char *nc_path, const char *src,
                                StrBuf *out_c, StdUsage *out_u) {
    if (!nc_plat_write_file(nc_path, src, strlen(src))) return false
    Arena a
    InternTable it
    DiagEngine d
    LoadedUnit lu
    Sema s
    nc_arena_init(&a, 0)
    nc_intern_init(&it, &a)
    nc_diag_init(&d, stderr)
    d.use_color = false
    nc_std_usage_init(out_u)
    nc_loader_init(&lu)

    bool ok = nc_loader_load_file(&lu, &a, &it, &d, out_u, nc_path)
    if (ok) ok = nc_sema_check_unit(&s, &a, &it, &d, out_u, &lu)
    if (ok) ok = nc_emit_unit_c(&a, &d, out_u, &lu, &s, false, false, out_c)

    nc_loader_free(&lu)
    nc_diag_free(&d)
    nc_intern_free(&it)
    nc_arena_free(&a)
    return ok
}

test "nc emit end to end" {
    const char *ncp = "/tmp/nc_emit_e2e.nc"
    const char *cp = "/tmp/nc_emit_e2e.c"
    const char *bp = "/tmp/nc_emit_e2e.bin"
    defer {
        remove(ncp)
        remove(cp)
        remove(bp)
    }

    StrBuf src
    nc_sb_init(&src)
    nc_sb_append(&src, "enum E : Error { Bad }\n")
    nc_sb_append(&src, "struct Pt { i32 x; i32 y }\n")
    nc_sb_append(&src, "i32 Pt.sum() => self.x + self.y\n")
    nc_sb_append(&src, "T id<T>(T v) => v\n")
    nc_sb_append(&src, "i32! might(bool ok) {\n")
    nc_sb_append(&src, "    if (!ok) fail E.Bad\n")
    nc_sb_append(&src, "    return 7\n")
    nc_sb_append(&src, "}\n")
    nc_sb_append(&src, "i32 main() {\n")
    nc_sb_append(&src, "    i32 acc = 0\n")
    nc_sb_append(&src, "    defer acc += 1\n")
    nc_sb_append(&src, "    Pt p = Pt{ 3, 4 }\n")
    nc_sb_append(&src, "    i32 v = might(false) catch 10\n")
    nc_sb_append(&src, "    map<str, i32> m\n")
    nc_sb_append(&src, "    m[\"k\"] = id(p.sum()) + v\n")
    nc_sb_append(&src, "    str s = \"v=\${m[\"k\"]}\"\n")
    nc_sb_append(&src, "    println(\"\${s}\")\n")
    nc_sb_append(&src, "    if (m[\"k\"] != 17) return 1\n")
    nc_sb_append(&src, "    return acc\n")
    nc_sb_append(&src, "}\n")

    StrBuf cbuf
    StdUsage u
    nc_sb_init(&cbuf)
    bool ok = nc_emit_compile_src(ncp, nc_sb_cstr(&src), &cbuf, &u)
    nc_sb_free(&src)
    assert(ok)

    const char *cs = nc_sb_cstr(&cbuf)
    assert(strstr(cs, "#include <stdio.h>") != nil)
    assert(strstr(cs, "#include <math.h>") == nil)
    assert(strstr(cs, "#include <wchar.h>") == nil)
    assert(nc_plat_write_file(cp, cs, cbuf.len))
    nc_sb_free(&cbuf)

    const char *const cc_argv[7] = {
        "cc", "-std=c11", "-fwrapv", cp, "-o", bp, nil
    }
    i32 rc = nc_plat_run_cmd(cc_argv)
    assert(rc == 0)
    const char *const run_argv[2] = { bp, nil }
    rc = nc_plat_run_cmd(run_argv)
    assert(rc == 0)
}
