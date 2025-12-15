#include "cli.h"
#include "platform.h"

#include <stdio.h>

int main(int argc, char **argv)
{
    CliOptions opts;
    if (!cli_parse(argc, argv, &opts, stderr)) {
        return 1;
    }

    switch (opts.cmd) {
        case CLI_CMD_HELP:
            cli_print_help(stdout);
            return 0;
        case CLI_CMD_VERSION:
            printf("neoc %s\n", NEOC_VERSION);
            return 0;
        case CLI_CMD_RUN:
        case CLI_CMD_BUILD:
        case CLI_CMD_GEN:
        case CLI_CMD_TEST:
            if (opts.input_path && !plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path);
                return 1;
            }
            fprintf(stderr,
                    "neoc: pipeline not implemented yet (Phase 1.1)\n");
            return 1;
        case CLI_CMD_NONE:
            return 1;
    }
    return 1;
}
