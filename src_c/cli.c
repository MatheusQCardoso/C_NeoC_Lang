#include "cli.h"

#include <stdlib.h>
#include <string.h>

static bool push_extra(CliOptions *out, const char *arg, FILE *err_out)
{
    if (out->extra_count >= NEOC_MAX_EXTRA_ARGS) {
        fprintf(err_out, "neoc: error: too many forwarded arguments\n");
        return false;
    }
    out->extra_args[out->extra_count++] = arg;
    return true;
}

static bool need_value(int argc, int *i, const char *flag, FILE *err_out)
{
    if (*i + 1 >= argc) {
        fprintf(err_out, "neoc: error: missing value after '%s'\n", flag);
        return false;
    }
    (*i)++;
    return true;
}

static bool parse_common_flag(int argc, char **argv, int *i,
                              CliOptions *out, FILE *err_out, bool *matched)
{
    const char *a = argv[*i];
    *matched = true;

    if (strcmp(a, "-o") == 0) {
        if (!need_value(argc, i, a, err_out)) {
            return false;
        }
        out->output_path = argv[*i];
        return true;
    }
    if (strcmp(a, "--cc") == 0) {
        if (!need_value(argc, i, a, err_out)) {
            return false;
        }
        out->cc_path = argv[*i];
        return true;
    }
    if (strcmp(a, "-fno-bounds-check") == 0) {
        out->no_bounds_check = true;
        return true;
    }
    if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
        out->cmd = CLI_CMD_HELP;
        return true;
    }

    *matched = false;
    return true;
}

static bool parse_build(int argc, char **argv, CliOptions *out, FILE *err_out)
{
    out->cmd = CLI_CMD_BUILD;
    for (int i = 2; i < argc; ++i) {
        bool matched = false;
        if (!parse_common_flag(argc, argv, &i, out, err_out, &matched)) {
            return false;
        }
        if (out->cmd == CLI_CMD_HELP) {
            return true;
        }
        if (matched) {
            continue;
        }
        if (!out->input_path && argv[i][0] != '-') {
            out->input_path = argv[i];
        } else if (!push_extra(out, argv[i], err_out)) {
            return false;
        }
    }
    if (!out->input_path) {
        fprintf(err_out, "neoc: error: 'build' requires a .nc file\n");
        return false;
    }
    return true;
}

static bool parse_gen(int argc, char **argv, CliOptions *out, FILE *err_out)
{
    out->cmd = CLI_CMD_GEN;
    for (int i = 2; i < argc; ++i) {
        const char *a = argv[i];
        if (strcmp(a, "-o") == 0) {
            if (!need_value(argc, &i, a, err_out)) {
                return false;
            }
            out->output_path = argv[i];
        } else if (strcmp(a, "--each") == 0) {
            out->gen_each = true;
        } else if (strcmp(a, "-fno-bounds-check") == 0) {
            out->no_bounds_check = true;
        } else if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
            out->cmd = CLI_CMD_HELP;
            return true;
        } else if (a[0] == '-') {
            fprintf(err_out, "neoc: error: unknown 'gen' flag '%s'\n", a);
            return false;
        } else if (!out->input_path) {
            out->input_path = a;
        } else {
            fprintf(err_out, "neoc: error: unexpected argument '%s'\n", a);
            return false;
        }
    }
    if (!out->input_path) {
        fprintf(err_out, "neoc: error: 'gen' requires a .nc file\n");
        return false;
    }
    return true;
}

static bool parse_test(int argc, char **argv, CliOptions *out, FILE *err_out)
{
    out->cmd = CLI_CMD_TEST;
    for (int i = 2; i < argc; ++i) {
        const char *a = argv[i];
        bool matched = false;
        if (strcmp(a, "-f") == 0 || strcmp(a, "--filter") == 0) {
            if (!need_value(argc, &i, a, err_out)) {
                return false;
            }
            out->test_filter = argv[i];
            continue;
        }
        if (strcmp(a, "--exact") == 0) {
            out->test_exact = true;
            continue;
        }
        if (!parse_common_flag(argc, argv, &i, out, err_out, &matched)) {
            return false;
        }
        if (out->cmd == CLI_CMD_HELP) {
            return true;
        }
        if (matched) {
            continue;
        }
        if (!out->input_path && a[0] != '-') {
            out->input_path = a;
        } else if (!push_extra(out, a, err_out)) {
            return false;
        }
    }
    return true;
}

bool cli_parse(int argc, char **argv, CliOptions *out, FILE *err_out)
{
    memset(out, 0, sizeof(*out));
    if (!err_out) {
        err_out = stderr;
    }
    const char *cc_env = getenv("CC");
    out->cc_path = (cc_env && cc_env[0]) ? cc_env : "cc";

    if (argc < 2) {
        out->cmd = CLI_CMD_HELP;
        return true;
    }

    const char *cmd = argv[1];
    if (strcmp(cmd, "help") == 0 || strcmp(cmd, "-h") == 0 ||
        strcmp(cmd, "--help") == 0) {
        out->cmd = CLI_CMD_HELP;
        return true;
    }
    if (strcmp(cmd, "version") == 0 || strcmp(cmd, "--version") == 0 ||
        strcmp(cmd, "-V") == 0) {
        out->cmd = CLI_CMD_VERSION;
        return true;
    }
    if (strcmp(cmd, "build") == 0) {
        return parse_build(argc, argv, out, err_out);
    }
    if (strcmp(cmd, "gen") == 0) {
        return parse_gen(argc, argv, out, err_out);
    }
    if (strcmp(cmd, "test") == 0) {
        return parse_test(argc, argv, out, err_out);
    }
    if (cmd[0] == '-') {
        fprintf(err_out, "neoc: error: unknown flag '%s'\n", cmd);
        return false;
    }

    out->cmd = CLI_CMD_RUN;
    out->input_path = cmd;
    for (int i = 2; i < argc; ++i) {
        if (!push_extra(out, argv[i], err_out)) {
            return false;
        }
    }
    return true;
}

void cli_print_help(FILE *out)
{
    fputs("NeoC compiler (neoc) v" NEOC_VERSION "\n\n", out);
    fputs("Usage:\n", out);
    fputs("  neoc <file.nc> [program args...]                  "
          "Build in temp dir and run\n", out);
    fputs("  neoc build <file.nc> [-o <out>] [cc flags...]     "
          "Build native executable\n", out);
    fputs("  neoc gen <file.nc> [-o <out.c>] [--each]          "
          "Emit C11 source file(s)\n", out);
    fputs("  neoc test [file.nc|dir] [-f <substr>] [--exact]   "
          "Run built-in unit tests\n", out);
    fputs("  neoc version                                      "
          "Print compiler version\n", out);
    fputs("  neoc help                                         "
          "Show this help message\n\n", out);
    fputs("Options:\n", out);
    fputs("  -o <path>           Output binary, C file, or dir\n", out);
    fputs("  --cc <path>         C compiler to invoke (or $CC)\n", out);
    fputs("  -fno-bounds-check   Disable slice bounds checks\n", out);
    fputs("  --each              Emit one .c per .nc (gen)\n", out);
    fputs("  -f, --filter <s>    Filter tests by name substring\n", out);
    fputs("  --exact             Require exact match for -f\n", out);
}
