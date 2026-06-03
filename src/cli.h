#ifndef NEOC_CLI_H
#define NEOC_CLI_H

#include <stdbool.h>
#include <stddef.h>
#include <stdio.h>

#define NEOC_VERSION "0.24.0"
#define NEOC_MAX_EXTRA_ARGS 256

typedef enum CliCmd {
    CLI_CMD_NONE,
    CLI_CMD_RUN,
    CLI_CMD_BUILD,
    CLI_CMD_GEN,
    CLI_CMD_TEST,
    CLI_CMD_HELP,
    CLI_CMD_VERSION
} CliCmd;

typedef struct CliOptions {
    CliCmd cmd;
    const char *input_path;
    const char *output_path;
    const char *cc_path;
    bool gen_each;
    bool no_bounds_check;
    const char *test_filter;
    bool test_exact;
    const char *extra_args[NEOC_MAX_EXTRA_ARGS];
    size_t extra_count;
} CliOptions;

bool cli_parse(int argc, char **argv, CliOptions *out, FILE *err_out);
void cli_print_help(FILE *out);

#endif
