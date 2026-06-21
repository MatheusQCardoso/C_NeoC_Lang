/* NeoC self-hosted CLI parser */

const char *NC_CLI_VERSION = "0.29.0"
const usize NC_CLI_MAX_EXTRA = 256

enum CliCmd : u8 {
    CMD_NONE,
    CMD_RUN,
    CMD_BUILD,
    CMD_GEN,
    CMD_TEST,
    CMD_HELP,
    CMD_VERSION,
}

struct CliOptions {
    CliCmd cmd
    const char *input_path
    const char *output_path
    bool gen_each
    bool no_bounds_check
    const char *test_filter
    bool test_exact
}

bool nc_cli_parse(i32 argc, const char **argv, CliOptions *out) {
    out->cmd = .CMD_NONE
    out->input_path = nil
    out->output_path = nil
    out->gen_each = false
    out->no_bounds_check = false
    out->test_filter = nil
    out->test_exact = false

    if (argc < 2) {
        out->cmd = .CMD_HELP
        return true
    }
    const char *cmd = argv[1]
    if (strcmp(cmd, "help") == 0 || strcmp(cmd, "--help") == 0) {
        out->cmd = .CMD_HELP
        return true
    }
    if (strcmp(cmd, "version") == 0 || strcmp(cmd, "--version") == 0) {
        out->cmd = .CMD_VERSION
        return true
    }
    if (strcmp(cmd, "build") == 0) {
        out->cmd = .CMD_BUILD
    } else if (strcmp(cmd, "gen") == 0) {
        out->cmd = .CMD_GEN
    } else if (strcmp(cmd, "test") == 0) {
        out->cmd = .CMD_TEST
    } else {
        out->cmd = .CMD_RUN
        out->input_path = cmd
        return true
    }

    for (i32 i = 2; i < argc; ++i) {
        const char *a = argv[i]
        if (strcmp(a, "-o") == 0 && i + 1 < argc) {
            i += 1
            out->output_path = argv[i]
        } else if (strcmp(a, "--each") == 0) {
            out->gen_each = true
        } else if (strcmp(a, "-fno-bounds-check") == 0) {
            out->no_bounds_check = true
        } else if ((strcmp(a, "-f") == 0 || strcmp(a, "--filter") == 0) &&
                   i + 1 < argc) {
            i += 1
            out->test_filter = argv[i]
        } else if (strcmp(a, "--exact") == 0) {
            out->test_exact = true
        } else if (out->input_path == nil && a[0] != '-') {
            out->input_path = a
        }
    }
    return true
}

void nc_cli_print_help(FILE *out) {
    fprintf(out, "NeoC compiler (neoc) v%s\n", NC_CLI_VERSION)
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
}
