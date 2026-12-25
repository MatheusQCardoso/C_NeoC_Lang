/* NeoC self-hosted CLI parser */

const char *NC_CLI_VERSION = "1.4.3"
const usize NC_CLI_MAX_EXTRA = 256

enum CliCmd : u8 {
    CMD_NONE,
    CMD_RUN,
    CMD_BUILD,
    CMD_OBJ,
    CMD_GEN,
    CMD_TEST,
    CMD_DOC,
    CMD_FMT,
    CMD_LSP,
    CMD_HELP,
    CMD_VERSION,
}

struct CliOptions {
    CliCmd cmd
    const char *input_path
    const char *output_path
    const char *cc_path
    bool gen_each
    bool no_bounds_check
    const char *test_filter
    bool test_exact
    bool fmt_check
    bool fmt_stdout
    const char *fmt_config
    const char *[256] extra_args
    usize extra_count
}

static bool nc_cli_push_extra(CliOptions *out, const char *arg, FILE *err) {
    if (out->extra_count >= NC_CLI_MAX_EXTRA) {
        fprintf(err, "neoc: error: too many forwarded arguments\n")
        return false
    }
    out->extra_args[out->extra_count] = arg
    out->extra_count += 1
    return true
}

static bool nc_cli_need_val(i32 argc, i32 *i, const char *flag, FILE *err) {
    if (*i + 1 >= argc) {
        fprintf(err, "neoc: error: missing value after '%s'\n", flag)
        return false
    }
    *i += 1
    return true
}

static bool nc_cli_common_flag(i32 argc, const char **argv, i32 *i,
                               CliOptions *out, FILE *err, bool *matched) {
    const char *a = argv[*i]
    *matched = true
    if (strcmp(a, "-o") == 0) {
        if (!nc_cli_need_val(argc, i, a, err)) return false
        out->output_path = argv[*i]
        return true
    }
    if (strcmp(a, "--cc") == 0) {
        if (!nc_cli_need_val(argc, i, a, err)) return false
        out->cc_path = argv[*i]
        return true
    }
    if (strcmp(a, "-fno-bounds-check") == 0) {
        out->no_bounds_check = true
        return true
    }
    if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
        out->cmd = .CMD_HELP
        return true
    }
    *matched = false
    return true
}

bool nc_cli_parse_err(i32 argc, const char **argv, CliOptions *out,
                      FILE *err) {
    memset(out, 0, sizeof(CliOptions))
    if (err == nil) err = stderr
    const char *cc_env = getenv("CC")
    out->cc_path = (cc_env != nil && cc_env[0] != '\0') ? cc_env : "cc"

    if (argc < 2) {
        out->cmd = .CMD_HELP
        return true
    }
    const char *cmd = argv[1]
    if (strcmp(cmd, "help") == 0 || strcmp(cmd, "-h") == 0 ||
        strcmp(cmd, "--help") == 0) {
        out->cmd = .CMD_HELP
        return true
    }
    if (strcmp(cmd, "version") == 0 || strcmp(cmd, "--version") == 0 ||
        strcmp(cmd, "-V") == 0) {
        out->cmd = .CMD_VERSION
        return true
    }
    if (strcmp(cmd, "build") == 0 || strcmp(cmd, "obj") == 0) {
        bool is_obj = (strcmp(cmd, "obj") == 0)
        out->cmd = is_obj ? .CMD_OBJ : .CMD_BUILD
        for (i32 i = 2; i < argc; ++i) {
            bool matched = false
            if (!nc_cli_common_flag(argc, argv, &i, out, err, &matched)) {
                return false
            }
            if (out->cmd == .CMD_HELP) return true
            if (matched) continue
            if (out->input_path == nil && argv[i][0] != '-') {
                out->input_path = argv[i]
            } else if (!nc_cli_push_extra(out, argv[i], err)) {
                return false
            }
        }
        if (out->input_path == nil) {
            fprintf(err, "neoc: error: '%s' requires a .nc file\n", cmd)
            return false
        }
        return true
    }
    if (strcmp(cmd, "gen") == 0) {
        out->cmd = .CMD_GEN
        for (i32 i = 2; i < argc; ++i) {
            const char *a = argv[i]
            if (strcmp(a, "-o") == 0) {
                if (!nc_cli_need_val(argc, &i, a, err)) return false
                out->output_path = argv[i]
            } else if (strcmp(a, "--each") == 0) {
                out->gen_each = true
            } else if (strcmp(a, "-fno-bounds-check") == 0) {
                out->no_bounds_check = true
            } else if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
                out->cmd = .CMD_HELP
                return true
            } else if (a[0] == '-') {
                fprintf(err, "neoc: error: unknown 'gen' flag '%s'\n", a)
                return false
            } else if (out->input_path == nil) {
                out->input_path = a
            } else {
                fprintf(err, "neoc: error: unexpected argument '%s'\n", a)
                return false
            }
        }
        if (out->input_path == nil) {
            fprintf(err, "neoc: error: 'gen' requires a .nc file\n")
            return false
        }
        return true
    }
    if (strcmp(cmd, "lsp") == 0) {
        out->cmd = .CMD_LSP
        for (i32 i = 2; i < argc; ++i) {
            const char *a = argv[i]
            if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
                out->cmd = .CMD_HELP
                return true
            }
            fprintf(err, "neoc: error: unknown 'lsp' flag '%s'\n", a)
            return false
        }
        return true
    }
    if (strcmp(cmd, "fmt") == 0) {
        out->cmd = .CMD_FMT
        for (i32 i = 2; i < argc; ++i) {
            const char *a = argv[i]
            if (strcmp(a, "--check") == 0) {
                out->fmt_check = true
            } else if (strcmp(a, "--stdout") == 0) {
                out->fmt_stdout = true
            } else if (strcmp(a, "--config") == 0) {
                if (!nc_cli_need_val(argc, &i, a, err)) return false
                out->fmt_config = argv[i]
            } else if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
                out->cmd = .CMD_HELP
                return true
            } else if (a[0] == '-') {
                fprintf(err, "neoc: error: unknown 'fmt' flag '%s'\n", a)
                return false
            } else if (out->input_path == nil) {
                out->input_path = a
            } else {
                fprintf(err, "neoc: error: unexpected argument '%s'\n", a)
                return false
            }
        }
        if (out->input_path == nil) {
            fprintf(err, "neoc: error: 'fmt' requires a .nc file or dir\n")
            return false
        }
        return true
    }
    if (strcmp(cmd, "doc") == 0) {
        out->cmd = .CMD_DOC
        for (i32 i = 2; i < argc; ++i) {
            const char *a = argv[i]
            if (strcmp(a, "-o") == 0) {
                if (!nc_cli_need_val(argc, &i, a, err)) return false
                out->output_path = argv[i]
            } else if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
                out->cmd = .CMD_HELP
                return true
            } else if (a[0] == '-') {
                fprintf(err, "neoc: error: unknown 'doc' flag '%s'\n", a)
                return false
            } else if (out->input_path == nil) {
                out->input_path = a
            } else {
                fprintf(err, "neoc: error: unexpected argument '%s'\n", a)
                return false
            }
        }
        if (out->input_path == nil) {
            fprintf(err, "neoc: error: 'doc' requires a .nc file or dir\n")
            return false
        }
        return true
    }
    if (strcmp(cmd, "test") == 0) {
        out->cmd = .CMD_TEST
        for (i32 i = 2; i < argc; ++i) {
            const char *a = argv[i]
            bool matched = false
            if (strcmp(a, "-f") == 0 || strcmp(a, "--filter") == 0) {
                if (!nc_cli_need_val(argc, &i, a, err)) return false
                out->test_filter = argv[i]
                continue
            }
            if (strcmp(a, "--exact") == 0) {
                out->test_exact = true
                continue
            }
            if (!nc_cli_common_flag(argc, argv, &i, out, err, &matched)) {
                return false
            }
            if (out->cmd == .CMD_HELP) return true
            if (matched) continue
            if (out->input_path == nil && a[0] != '-') {
                out->input_path = a
            } else if (!nc_cli_push_extra(out, a, err)) {
                return false
            }
        }
        return true
    }
    if (cmd[0] == '-') {
        fprintf(err, "neoc: error: unknown flag '%s'\n", cmd)
        return false
    }
    out->cmd = .CMD_RUN
    out->input_path = cmd
    for (i32 i = 2; i < argc; ++i) {
        if (!nc_cli_push_extra(out, argv[i], err)) return false
    }
    return true
}

bool nc_cli_parse(i32 argc, const char **argv, CliOptions *out) {
    return nc_cli_parse_err(argc, argv, out, stderr)
}

void nc_cli_print_help(FILE *out) {
    fprintf(out, "NeoC compiler (neoc) v%s\n\n", NC_CLI_VERSION)
    fprintf(out, "Usage:\n")
    fprintf(out, "  neoc <file.nc> [program args...]  Build and run\n")
    fprintf(out, "  neoc build <file.nc> [-o <out>]   Build executable\n")
    fprintf(out, "  neoc obj <file.nc> [-o <out.o>]   Compile to object file\n")
    fprintf(out, "  neoc gen <file.nc> [-o <out.c>]   Emit C11 source\n")
    fprintf(out, "  neoc test [file|dir] [-f <s>]     Run unit tests\n")
    fprintf(out, "  neoc doc <file|dir> [-o <out>]    Generate Markdown docs\n")
    fprintf(out, "  neoc fmt <file|dir> [flags]       Format .nc files\n")
    fprintf(out, "  neoc lsp                          Language Server\n")
    fprintf(out, "  neoc version                      Print version\n")
    fprintf(out, "  neoc help                         Show help\n\n")
    fprintf(out, "Options:\n")
    fprintf(out, "  -o <path>           Output binary, .o, .c, or dir\n")
    fprintf(out, "  --cc <path>         C compiler to invoke (or $CC)\n")
    fprintf(out, "  -fno-bounds-check   Disable slice bounds checks\n")
    fprintf(out, "  --each              Emit one .c per .nc (gen)\n")
    fprintf(out, "  -f, --filter <s>    Filter tests by name substring\n")
    fprintf(out, "  --exact             Require exact match for -f\n")
    fprintf(out, "  --check             Exit non-zero if unformatted (fmt)\n")
    fprintf(out, "  --stdout            Write formatted code to stdout (fmt)\n")
    fprintf(out, "  --config <path>     Path to .ncfmt config file (fmt)\n")
}

test "nc cli parse" {
    CliOptions o
    const char *a1[4] = { "neoc", "gen", "--each", "foo.nc" }
    assert(nc_cli_parse(4, a1, &o))
    assert(o.cmd == .CMD_GEN && o.gen_each)
    assert(strcmp(o.input_path, "foo.nc") == 0)

    const char *a2[5] = { "neoc", "test", "-f", "abc", "--exact" }
    assert(nc_cli_parse(5, a2, &o))
    assert(o.cmd == .CMD_TEST && o.test_exact)
    assert(strcmp(o.test_filter, "abc") == 0)

    const char *a3[6] = { "neoc", "build", "x.nc", "--cc", "clang", "-O2" }
    assert(nc_cli_parse(6, a3, &o))
    assert(o.cmd == .CMD_BUILD && strcmp(o.cc_path, "clang") == 0)
    assert(o.extra_count == 1 && strcmp(o.extra_args[0], "-O2") == 0)

    const char *a4[4] = { "neoc", "app.nc", "arg1", "arg2" }
    assert(nc_cli_parse(4, a4, &o))
    assert(o.cmd == .CMD_RUN && o.extra_count == 2)
    assert(strcmp(o.extra_args[1], "arg2") == 0)

    const char *a5[7] = { "neoc", "obj", "mod.nc", "-o", "mod.o", "-O2",
                          "-fPIC" }
    assert(nc_cli_parse(7, a5, &o))
    assert(o.cmd == .CMD_OBJ && strcmp(o.input_path, "mod.nc") == 0)
    assert(strcmp(o.output_path, "mod.o") == 0 && o.extra_count == 2)

    const char *a6[5] = { "neoc", "doc", "stdlib/neo/", "-o", "docs/out" }
    assert(nc_cli_parse(5, a6, &o))
    assert(o.cmd == .CMD_DOC && strcmp(o.input_path, "stdlib/neo/") == 0)
    assert(strcmp(o.output_path, "docs/out") == 0)

    const char *a7[6] = {
        "neoc", "fmt", "src/", "--check", "--config", ".ncfmt"
    }
    assert(nc_cli_parse(6, a7, &o))
    assert(o.cmd == .CMD_FMT && o.fmt_check)
    assert(strcmp(o.input_path, "src/") == 0)
    assert(strcmp(o.fmt_config, ".ncfmt") == 0)

    const char *a8[2] = { "neoc", "lsp" }
    assert(nc_cli_parse(2, a8, &o))
    assert(o.cmd == .CMD_LSP)

    FILE *sink = fopen("/tmp/nc_cli_err.tmp", "wb")
    assert(sink != nil)
    const char *bad[3] = { "neoc", "gen", "-o" }
    assert(!nc_cli_parse_err(3, bad, &o, sink))
    fclose(sink)
    remove("/tmp/nc_cli_err.tmp")
}
