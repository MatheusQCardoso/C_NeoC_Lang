/* NeoC self-hosted compiler driver */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

include "../cli"
include "../emit/emit_unit"
include "../tools/doc_gen"
include "../tools/fmt"
include "../tools/lsp"

static bool nc_compile_to_c(const CliOptions *opts,
                            const char *const *entries, usize entry_count,
                            bool is_test_mode, StrBuf *c_out,
                            StdUsage *u_out) {
    Arena arena
    InternTable intern
    DiagEngine diag
    LoadedUnit unit
    Sema sema
    StdUsage usage

    nc_arena_init(&arena, 0)
    nc_intern_init(&intern, &arena)
    nc_diag_init(&diag, stderr)
    nc_loader_init(&unit)
    nc_std_usage_init(&usage)

    bool ok = (entry_count > 0)
    for (usize i = 0; i < entry_count && ok; ++i) {
        ok = nc_loader_load_file(&unit, &arena, &intern, &diag, &usage,
                                 entries[i])
    }
    if (ok) {
        ok = nc_sema_check_unit(&sema, &arena, &intern, &diag, &usage, &unit)
    }
    if (ok) {
        if (is_test_mode) {
            usage.headers |= NC_STD_STDIO | NC_STD_STRING | NC_STD_TIME
        }
        ok = nc_emit_unit_c(&arena, &diag, &usage, &unit, &sema, is_test_mode,
                            opts->no_bounds_check, c_out)
    }

    if (u_out != nil) {
        u_out->needs_libm = usage.needs_libm
        u_out->headers = usage.headers
    }

    nc_loader_free(&unit)
    nc_diag_free(&diag)
    nc_intern_free(&intern)
    nc_arena_free(&arena)
    return ok
}

static void nc_derive_default_out(const char *in_path, const char *new_ext,
                                  StrBuf *out) {
    nc_sb_clear(out)
    const char *slash = strrchr(in_path, '/')
    const char *base = (slash != nil) ? slash + 1 : in_path
    const char *dot = strrchr(base, '.')
    usize blen = (dot != nil) ? (usize)(dot - base) : strlen(base)
    nc_sb_append_n(out, base, blen)
    nc_sb_append(out, new_ext)
}

static i32 nc_invoke_cc(const CliOptions *opts, const char *c_path,
                        const char *out_path, bool needs_libm,
                        bool forward_extra, bool compile_only,
                        const char *src_path) {
    const char *argv[278]
    usize ac = 0
    argv[ac++] = (opts->cc_path != nil) ? opts->cc_path : "cc"
    argv[ac++] = "-std=c11"
    argv[ac++] = "-fwrapv"
    StrBuf inc_flag
    nc_sb_init(&inc_flag)
    if (src_path != nil) {
        const char *slash = strrchr(src_path, '/')
        if (slash != nil) {
            nc_sb_append(&inc_flag, "-I")
            nc_sb_append_n(&inc_flag, src_path, (usize)(slash - src_path))
            argv[ac++] = nc_sb_cstr(&inc_flag)
        }
    }
    argv[ac++] = "-I."
    if (opts->no_bounds_check) {
        argv[ac++] = "-DNEOC_NO_BOUNDS_CHECK"
    }
    if (compile_only) {
        argv[ac++] = "-c"
    }
    argv[ac++] = c_path
    argv[ac++] = "-o"
    argv[ac++] = out_path
    if (forward_extra) {
        for (usize i = 0; i < opts->extra_count && ac < 270; ++i) {
            argv[ac++] = opts->extra_args[i]
        }
    }
#ifndef _WIN32
    if (needs_libm && !compile_only) {
        argv[ac++] = "-lm"
    }
#endif
    argv[ac] = nil
    i32 rc = nc_plat_run_cmd(argv)
    nc_sb_free(&inc_flag)
    return rc
}

i32 nc_driver_gen(const CliOptions *opts) {
    if (opts->gen_each) {
        Arena arena
        InternTable intern
        DiagEngine diag
        LoadedUnit unit
        Sema sema
        StdUsage usage

        nc_arena_init(&arena, 0)
        nc_intern_init(&intern, &arena)
        nc_diag_init(&diag, stderr)
        nc_loader_init(&unit)
        nc_std_usage_init(&usage)

        bool ok = nc_loader_load_file(&unit, &arena, &intern, &diag, &usage,
                                      opts->input_path)
        if (ok) {
            ok = nc_sema_check_unit(&sema, &arena, &intern, &diag, &usage,
                                    &unit)
        }
        if (ok) {
            const char *dir = "."
            if (opts->output_path != nil) dir = opts->output_path
            ok = nc_emit_unit_each(&arena, &diag, &usage, &unit, &sema,
                                   opts->no_bounds_check, dir)
        }

        nc_loader_free(&unit)
        nc_diag_free(&diag)
        nc_intern_free(&intern)
        nc_arena_free(&arena)
        return ok ? 0 : 1
    }

    StrBuf c_out
    nc_sb_init(&c_out)
    if (!nc_compile_to_c(opts, &opts->input_path, 1, false, &c_out, nil)) {
        nc_sb_free(&c_out)
        return 1
    }

    StrBuf out_path
    nc_sb_init(&out_path)
    if (opts->output_path != nil) {
        nc_sb_append(&out_path, opts->output_path)
    } else {
        nc_derive_default_out(opts->input_path, ".c", &out_path)
    }

    bool ok = nc_plat_write_file(nc_sb_cstr(&out_path),
                                 nc_sb_cstr(&c_out), c_out.len)
    if (!ok) {
        fprintf(stderr, "neoc: error: cannot write '%s'\n",
                nc_sb_cstr(&out_path))
    }
    nc_sb_free(&out_path)
    nc_sb_free(&c_out)
    return ok ? 0 : 1
}

i32 nc_driver_build(const CliOptions *opts) {
    StrBuf c_out
    StdUsage usage
    nc_sb_init(&c_out)
    nc_std_usage_init(&usage)
    if (!nc_compile_to_c(opts, &opts->input_path, 1, false, &c_out, &usage)) {
        nc_sb_free(&c_out)
        return 1
    }

    StrBuf tmp_c
    StrBuf out_bin
    nc_sb_init(&tmp_c)
    nc_sb_init(&out_bin)
    nc_plat_temp_dir(&tmp_c)
    u64 h = nc_plat_hash64(nc_sb_cstr(&c_out), c_out.len)
    nc_sb_printf(&tmp_c, "/neoc_%016llx.c", (unsigned long long)h)

    if (opts->output_path != nil) {
        nc_sb_append(&out_bin, opts->output_path)
    } else {
        nc_derive_default_out(opts->input_path, nc_plat_exe_ext(), &out_bin)
    }

    i32 rc = 1
    if (nc_plat_write_file(nc_sb_cstr(&tmp_c), nc_sb_cstr(&c_out), c_out.len)) {
        rc = nc_invoke_cc(opts, nc_sb_cstr(&tmp_c), nc_sb_cstr(&out_bin),
                          usage.needs_libm, true, false, opts->input_path)
        remove(nc_sb_cstr(&tmp_c))
    }

    nc_sb_free(&tmp_c)
    nc_sb_free(&out_bin)
    nc_sb_free(&c_out)
    return rc
}

i32 nc_driver_obj(const CliOptions *opts) {
    StrBuf c_out
    nc_sb_init(&c_out)
    if (!nc_compile_to_c(opts, &opts->input_path, 1, false, &c_out, nil)) {
        nc_sb_free(&c_out)
        return 1
    }

    StrBuf tmp_c
    StrBuf out_obj
    nc_sb_init(&tmp_c)
    nc_sb_init(&out_obj)
    nc_plat_temp_dir(&tmp_c)
    u64 h = nc_plat_hash64(nc_sb_cstr(&c_out), c_out.len)
    nc_sb_printf(&tmp_c, "/neoc_obj_%016llx.c", (unsigned long long)h)

    if (opts->output_path != nil) {
        nc_sb_append(&out_obj, opts->output_path)
    } else {
        nc_derive_default_out(opts->input_path, ".o", &out_obj)
    }

    i32 rc = 1
    if (nc_plat_write_file(nc_sb_cstr(&tmp_c), nc_sb_cstr(&c_out), c_out.len)) {
        rc = nc_invoke_cc(opts, nc_sb_cstr(&tmp_c), nc_sb_cstr(&out_obj),
                          false, true, true, opts->input_path)
        remove(nc_sb_cstr(&tmp_c))
    }

    nc_sb_free(&tmp_c)
    nc_sb_free(&out_obj)
    nc_sb_free(&c_out)
    return rc
}

i32 nc_driver_run(const CliOptions *opts) {
    StrBuf c_out
    StdUsage usage
    nc_sb_init(&c_out)
    nc_std_usage_init(&usage)
    if (!nc_compile_to_c(opts, &opts->input_path, 1, false, &c_out, &usage)) {
        nc_sb_free(&c_out)
        return 1
    }

    StrBuf tmp_c
    StrBuf tmp_bin
    nc_sb_init(&tmp_c)
    nc_sb_init(&tmp_bin)
    nc_plat_temp_dir(&tmp_c)
    u64 h = nc_plat_hash64(nc_sb_cstr(&c_out), c_out.len)
    nc_sb_printf(&tmp_c, "/neoc_run_%016llx.c", (unsigned long long)h)
    nc_plat_temp_dir(&tmp_bin)
    nc_sb_printf(&tmp_bin, "/neoc_run_%016llx%s", (unsigned long long)h,
                 nc_plat_exe_ext())

    i32 rc = 1
    if (!nc_plat_file_exists(nc_sb_cstr(&tmp_bin))) {
        if (!nc_plat_write_file(nc_sb_cstr(&tmp_c),
                                nc_sb_cstr(&c_out), c_out.len)) {
            nc_sb_free(&tmp_c)
            nc_sb_free(&tmp_bin)
            nc_sb_free(&c_out)
            return 1
        }
        rc = nc_invoke_cc(opts, nc_sb_cstr(&tmp_c), nc_sb_cstr(&tmp_bin),
                          usage.needs_libm, false, false, opts->input_path)
        remove(nc_sb_cstr(&tmp_c))
        if (rc != 0) {
            nc_sb_free(&tmp_c)
            nc_sb_free(&tmp_bin)
            nc_sb_free(&c_out)
            return rc
        }
    }

    const char *run_argv[258]
    usize ac = 0
    run_argv[ac++] = nc_sb_cstr(&tmp_bin)
    for (usize i = 0; i < opts->extra_count; ++i) {
        run_argv[ac++] = opts->extra_args[i]
    }
    run_argv[ac] = nil
    rc = nc_plat_run_cmd(run_argv)

    nc_sb_free(&tmp_c)
    nc_sb_free(&tmp_bin)
    nc_sb_free(&c_out)
    return rc
}

i32 nc_driver_test(const CliOptions *opts) {
    const char *target = (opts->input_path != nil) ? opts->input_path : "."
    PlatFileList files = {0}

    const char *single = target
    const char *const *entries = &single
    usize entry_count = 1

    if (nc_plat_is_dir(target)) {
        if (!nc_plat_find_nc_tests(target, &files)) {
            fprintf(stderr, "neoc: error: cannot read directory '%s'\n", target)
            return 1
        }
        if (files.count == 0) {
            fprintf(stderr, "neoc test: no test files found in '%s'\n", target)
            nc_plat_file_list_free(&files)
            return 0
        }
        entries = (const char *const *)files.items
        entry_count = files.count
    }

    StrBuf c_out
    StdUsage usage
    nc_sb_init(&c_out)
    nc_std_usage_init(&usage)
    if (!nc_compile_to_c(opts, entries, entry_count, true, &c_out, &usage)) {
        nc_plat_file_list_free(&files)
        nc_sb_free(&c_out)
        return 1
    }
    nc_plat_file_list_free(&files)

    StrBuf tmp_c
    StrBuf tmp_bin
    nc_sb_init(&tmp_c)
    nc_sb_init(&tmp_bin)
    nc_plat_temp_dir(&tmp_c)
    u64 h = nc_plat_hash64(nc_sb_cstr(&c_out), c_out.len)
    nc_sb_printf(&tmp_c, "/neoc_test_%016llx.c", (unsigned long long)h)
    nc_plat_temp_dir(&tmp_bin)
    nc_sb_printf(&tmp_bin, "/neoc_test_%016llx%s", (unsigned long long)h,
                 nc_plat_exe_ext())

    i32 rc = 1
    bool use_cache = (opts->extra_count == 0)
    bool have_bin = (use_cache && nc_plat_file_exists(nc_sb_cstr(&tmp_bin)))
    if (!have_bin) {
        if (nc_plat_write_file(nc_sb_cstr(&tmp_c),
                               nc_sb_cstr(&c_out), c_out.len)) {
            rc = nc_invoke_cc(opts, nc_sb_cstr(&tmp_c), nc_sb_cstr(&tmp_bin),
                              usage.needs_libm, true, false, target)
            remove(nc_sb_cstr(&tmp_c))
            have_bin = (rc == 0)
        }
    }
    if (have_bin) {
        const char *targv[5]
        usize tc = 0
        targv[tc++] = nc_sb_cstr(&tmp_bin)
        if (opts->test_filter != nil) {
            targv[tc++] = "-f"
            targv[tc++] = opts->test_filter
        }
        if (opts->test_exact) {
            targv[tc++] = "--exact"
        }
        targv[tc] = nil
        rc = nc_plat_run_cmd(targv)
        if (!use_cache) {
            remove(nc_sb_cstr(&tmp_bin))
        }
    }

    nc_sb_free(&tmp_c)
    nc_sb_free(&tmp_bin)
    nc_sb_free(&c_out)
    return rc
}
