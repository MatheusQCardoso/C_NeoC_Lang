#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "driver/driver.h"
#include "arena.h"
#include "diag.h"
#include "emit/emit.h"
#include "loader/loader.h"
#include "platform.h"
#include "sema/sema.h"
#include "std_map/std_map.h"
#include "str.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static bool compile_to_c(const CliOptions *opts,
                         const char *const *entries, size_t entry_count,
                         bool is_test_mode, StrBuf *c_out, StdUsage *u_out)
{
    Arena arena;
    InternTable intern;
    DiagEngine diag;
    LoadedUnit unit;
    Sema sema;
    StdUsage usage;

    arena_init(&arena, 0u);
    intern_init(&intern, &arena);
    diag_init(&diag, stderr);
    loader_init(&unit);
    std_usage_init(&usage);

    bool ok = (entry_count > 0u);
    for (size_t i = 0; i < entry_count && ok; ++i) {
        ok = loader_load_file(&unit, &arena, &intern, &diag, &usage,
                              entries[i]);
    }
    if (ok) {
        ok = sema_check_unit(&sema, &arena, &intern, &diag, &usage, &unit);
    }
    if (ok) {
        if (is_test_mode) {
            usage.headers |= STD_STDIO | STD_STRING | STD_TIME;
        }
        ok = emit_unit_c(&arena, &diag, &usage, &unit, &sema, is_test_mode,
                         opts->no_bounds_check, c_out);
        if (ok && is_test_mode) {
            StrBuf wrapped;
            sb_init(&wrapped);
            sb_append(&wrapped,
                "#ifndef _WIN32\n"
                "#define _POSIX_C_SOURCE 200809L\n"
                "#include <sys/wait.h>\n"
                "#include <unistd.h>\n"
                "#else\n"
                "#include <windows.h>\n"
                "#endif\n");
            sb_append_n(&wrapped, sb_cstr(c_out), c_out->len);
            sb_free(c_out);
            *c_out = wrapped;
        }
    }

    if (u_out) {
        u_out->needs_libm = usage.needs_libm;
        u_out->headers = usage.headers;
    }

    loader_free(&unit);
    diag_free(&diag);
    intern_free(&intern);
    arena_free(&arena);
    return ok;
}

static void derive_default_out(const char *in_path, const char *new_ext,
                               StrBuf *out)
{
    sb_clear(out);
    const char *slash = strrchr(in_path, '/');
    const char *base = slash ? slash + 1 : in_path;
    const char *dot = strrchr(base, '.');
    size_t blen = dot ? (size_t)(dot - base) : strlen(base);
    sb_append_n(out, base, blen);
    sb_append(out, new_ext);
}

static int invoke_cc(const CliOptions *opts, const char *c_path,
                     const char *bin_path, bool needs_libm,
                     bool forward_extra, const char *src_path)
{
    const char *argv[NEOC_MAX_EXTRA_ARGS + 20];
    size_t ac = 0u;
    argv[ac++] = opts->cc_path ? opts->cc_path : "cc";
    argv[ac++] = "-std=c11";
    argv[ac++] = "-fwrapv";
    StrBuf inc_flag;
    sb_init(&inc_flag);
    if (src_path) {
        const char *slash = strrchr(src_path, '/');
        if (slash) {
            sb_append(&inc_flag, "-I");
            sb_append_n(&inc_flag, src_path, (size_t)(slash - src_path));
            argv[ac++] = sb_cstr(&inc_flag);
        }
    }
    argv[ac++] = "-I.";
    if (opts->no_bounds_check) {
        argv[ac++] = "-DNEOC_NO_BOUNDS_CHECK";
    }
    argv[ac++] = c_path;
    argv[ac++] = "-o";
    argv[ac++] = bin_path;
    if (forward_extra) {
        for (size_t i = 0; i < opts->extra_count &&
             ac < NEOC_MAX_EXTRA_ARGS + 12u; ++i) {
            argv[ac++] = opts->extra_args[i];
        }
    }
#ifndef _WIN32
    if (needs_libm) {
        argv[ac++] = "-lm";
    }
#endif
    argv[ac] = NULL;
    int rc = plat_run_cmd(argv);
    sb_free(&inc_flag);
    return rc;
}

int driver_gen(const CliOptions *opts)
{
    if (opts->gen_each) {
        Arena arena;
        InternTable intern;
        DiagEngine diag;
        LoadedUnit unit;
        Sema sema;
        StdUsage usage;

        arena_init(&arena, 0u);
        intern_init(&intern, &arena);
        diag_init(&diag, stderr);
        loader_init(&unit);
        std_usage_init(&usage);

        bool ok = loader_load_file(&unit, &arena, &intern, &diag, &usage,
                                   opts->input_path);
        if (ok) {
            ok = sema_check_unit(&sema, &arena, &intern, &diag, &usage, &unit);
        }
        if (ok) {
            const char *dir = opts->output_path ? opts->output_path : ".";
            ok = emit_unit_each(&arena, &diag, &usage, &unit, &sema,
                                opts->no_bounds_check, dir);
        }

        loader_free(&unit);
        diag_free(&diag);
        intern_free(&intern);
        arena_free(&arena);
        return ok ? 0 : 1;
    }
    StrBuf c_out;
    sb_init(&c_out);
    if (!compile_to_c(opts, &opts->input_path, 1u, false, &c_out, NULL)) {
        sb_free(&c_out);
        return 1;
    }

    StrBuf out_path;
    sb_init(&out_path);
    if (opts->output_path) {
        sb_append(&out_path, opts->output_path);
    } else {
        derive_default_out(opts->input_path, ".c", &out_path);
    }

    bool ok = plat_write_file(sb_cstr(&out_path), sb_cstr(&c_out), c_out.len);
    if (!ok) {
        fprintf(stderr, "neoc: error: cannot write '%s'\n", sb_cstr(&out_path));
    }
    sb_free(&out_path);
    sb_free(&c_out);
    return ok ? 0 : 1;
}

int driver_build(const CliOptions *opts)
{
    StrBuf c_out;
    StdUsage usage;
    sb_init(&c_out);
    std_usage_init(&usage);
    if (!compile_to_c(opts, &opts->input_path, 1u, false, &c_out, &usage)) {
        sb_free(&c_out);
        return 1;
    }

    StrBuf tmp_c, out_bin;
    sb_init(&tmp_c);
    sb_init(&out_bin);
    plat_temp_dir(&tmp_c);
    uint64_t h = plat_hash64(sb_cstr(&c_out), c_out.len);
    sb_printf(&tmp_c, "/neoc_%016llx.c", (unsigned long long)h);

    if (opts->output_path) {
        sb_append(&out_bin, opts->output_path);
    } else {
        derive_default_out(opts->input_path, plat_exe_ext(), &out_bin);
    }

    int rc = 1;
    if (plat_write_file(sb_cstr(&tmp_c), sb_cstr(&c_out), c_out.len)) {
        rc = invoke_cc(opts, sb_cstr(&tmp_c), sb_cstr(&out_bin),
                       usage.needs_libm, true, opts->input_path);
        remove(sb_cstr(&tmp_c));
    }

    sb_free(&tmp_c);
    sb_free(&out_bin);
    sb_free(&c_out);
    return rc;
}

int driver_run(const CliOptions *opts)
{
    StrBuf c_out;
    StdUsage usage;
    sb_init(&c_out);
    std_usage_init(&usage);
    if (!compile_to_c(opts, &opts->input_path, 1u, false, &c_out, &usage)) {
        sb_free(&c_out);
        return 1;
    }

    StrBuf tmp_c, tmp_bin;
    sb_init(&tmp_c);
    sb_init(&tmp_bin);
    plat_temp_dir(&tmp_c);
    uint64_t h = plat_hash64(sb_cstr(&c_out), c_out.len);
    sb_printf(&tmp_c, "/neoc_run_%016llx.c", (unsigned long long)h);
    plat_temp_dir(&tmp_bin);
    sb_printf(&tmp_bin, "/neoc_run_%016llx%s", (unsigned long long)h,
              plat_exe_ext());

    int rc = 1;
    if (!plat_file_exists(sb_cstr(&tmp_bin))) {
        if (!plat_write_file(sb_cstr(&tmp_c), sb_cstr(&c_out), c_out.len)) {
            sb_free(&tmp_c); sb_free(&tmp_bin); sb_free(&c_out);
            return 1;
        }
        rc = invoke_cc(opts, sb_cstr(&tmp_c), sb_cstr(&tmp_bin),
                       usage.needs_libm, false, opts->input_path);
        remove(sb_cstr(&tmp_c));
        if (rc != 0) {
            sb_free(&tmp_c); sb_free(&tmp_bin); sb_free(&c_out);
            return rc;
        }
    }

    const char *run_argv[NEOC_MAX_EXTRA_ARGS + 2];
    size_t ac = 0u;
    run_argv[ac++] = sb_cstr(&tmp_bin);
    for (size_t i = 0; i < opts->extra_count; ++i) {
        run_argv[ac++] = opts->extra_args[i];
    }
    run_argv[ac] = NULL;
    rc = plat_run_cmd(run_argv);

    sb_free(&tmp_c);
    sb_free(&tmp_bin);
    sb_free(&c_out);
    return rc;
}

int driver_test(const CliOptions *opts)
{
    const char *target = opts->input_path ? opts->input_path : ".";
    PlatFileList files;
    memset(&files, 0, sizeof(files));

    const char *single = target;
    const char *const *entries = &single;
    size_t entry_count = 1u;

    if (plat_is_dir(target)) {
        if (!plat_find_nc_tests(target, &files)) {
            fprintf(stderr, "neoc: error: cannot read directory '%s'\n",
                    target);
            return 1;
        }
        if (files.count == 0u) {
            fprintf(stderr, "neoc test: no test files found in '%s'\n",
                    target);
            plat_file_list_free(&files);
            return 0;
        }
        entries = (const char *const *)files.items;
        entry_count = files.count;
    }

    StrBuf c_out;
    StdUsage usage;
    sb_init(&c_out);
    std_usage_init(&usage);
    if (!compile_to_c(opts, entries, entry_count, true, &c_out, &usage)) {
        plat_file_list_free(&files);
        sb_free(&c_out);
        return 1;
    }
    plat_file_list_free(&files);

    StrBuf tmp_c, tmp_bin;
    sb_init(&tmp_c);
    sb_init(&tmp_bin);
    plat_temp_dir(&tmp_c);
    uint64_t h = plat_hash64(sb_cstr(&c_out), c_out.len);
    sb_printf(&tmp_c, "/neoc_test_%016llx.c", (unsigned long long)h);
    plat_temp_dir(&tmp_bin);
    sb_printf(&tmp_bin, "/neoc_test_%016llx%s", (unsigned long long)h,
              plat_exe_ext());

    int rc = 1;
    if (plat_write_file(sb_cstr(&tmp_c), sb_cstr(&c_out), c_out.len)) {
        rc = invoke_cc(opts, sb_cstr(&tmp_c), sb_cstr(&tmp_bin),
                       usage.needs_libm, true, target);
        remove(sb_cstr(&tmp_c));
        if (rc == 0) {
            const char *targv[5];
            size_t tc = 0u;
            targv[tc++] = sb_cstr(&tmp_bin);
            if (opts->test_filter) {
                targv[tc++] = "-f";
                targv[tc++] = opts->test_filter;
            }
            if (opts->test_exact) {
                targv[tc++] = "--exact";
            }
            targv[tc] = NULL;
            rc = plat_run_cmd(targv);
            remove(sb_cstr(&tmp_bin));
        }
    }

    sb_free(&tmp_c);
    sb_free(&tmp_bin);
    sb_free(&c_out);
    return rc;
}
