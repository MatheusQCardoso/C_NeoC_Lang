/* NeoC self-hosted std_map and loader test */

include "loader"

test "nc std_map and loader" {
    Arena a
    InternTable it
    DiagEngine d
    StdUsage u
    LoadedUnit lu
    nc_arena_init(&a, 0)
    nc_intern_init(&it, &a)
    nc_diag_init(&d, stderr)
    nc_std_usage_init(&u)
    nc_loader_init(&lu)
    defer {
        nc_loader_free(&lu)
        nc_diag_free(&d)
        nc_intern_free(&it)
        nc_arena_free(&a)
    }

    assert(nc_std_mark_symbol(&u, "CHAR_BIT"))
    assert(nc_std_mark_symbol(&u, "I"))
    assert(nc_std_mark_symbol(&u, "_pclose"))
    assert(nc_std_mark_symbol(&u, "atomic_load"))
    assert(nc_std_mark_symbol(&u, "isdigit"))
    assert(nc_std_mark_symbol(&u, "pthread_create"))
    assert(nc_std_mark_symbol(&u, "va_copy"))
    assert(nc_std_mark_symbol(&u, "wprintf"))
    assert(nc_std_mark_symbol(&u, "printf"))
    assert((u.headers & NC_STD_STDIO) != 0)
    assert(!u.needs_libm)
    assert(nc_std_mark_symbol(&u, "sin"))
    assert((u.headers & NC_STD_MATH) != 0)
    assert(u.needs_libm)
    assert(nc_std_mark_symbol(&u, "malloc"))
    assert((u.headers & NC_STD_STDLIB) != 0)
    assert(!nc_std_mark_symbol(&u, "not_a_real_std_symbol"))
    assert(strcmp(nc_std_header_name(NC_STD_STDIO), "stdio.h") == 0)

    AstType i32_t = { .kind = .TY_I32 }
    AstType str_t = { .kind = .TY_STR }
    const char *sk1 = nc_std_req_slice(&u, &a, &i32_t)
    const char *sk2 = nc_std_req_slice_cname(&u, &a, &i32_t)
    assert(strcmp(sk1, "i32") == 0 && strcmp(sk2, "nc_slice_i32") == 0)
    assert(u.slice_count == 1)

    const char *rk1 = nc_std_req_result(&u, &a, &i32_t)
    const char *rk2 = nc_std_req_result_cname(&u, &a, &i32_t)
    assert(strcmp(rk1, "i32") == 0 && strcmp(rk2, "nc_res_i32") == 0)
    assert(u.res_count == 1)

    const char *mk1 = nc_std_req_map(&u, &a, &str_t, &i32_t)
    const char *mk2 = nc_std_req_map_cname(&u, &a, &str_t, &i32_t)
    assert(strcmp(mk1, "str_i32") == 0)
    assert(strcmp(mk2, "nc_map_str_i32") == 0 && u.map_count == 1)

    /* Load real NeoC file that includes another and verify dedup */
    assert(nc_loader_load_file(&lu, &a, &it, &d, &u, "src_nc/diag.nc"))
    assert(lu.file_count == 3)
    assert(nc_loader_load_file(&lu, &a, &it, &d, &u, "src_nc/diag.nc"))
    assert(lu.file_count == 3)
    assert(d.error_count == 0)
}
