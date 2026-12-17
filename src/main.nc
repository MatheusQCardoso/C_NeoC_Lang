/* NeoC self-hosted compiler entry point */

include "driver/driver"

i32 main(i32 argc, char **argv) {
    CliOptions opts
    if (!nc_cli_parse_err(argc, (const char **)argv, &opts, stderr)) {
        return 1
    }

    switch (opts.cmd) {
        case .CMD_HELP:
            nc_cli_print_help(stdout)
            return 0
        case .CMD_VERSION:
            printf("neoc %s\n", NC_CLI_VERSION)
            return 0
        case .CMD_RUN:
            if (!nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_run(&opts)
        case .CMD_BUILD:
            if (!nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_build(&opts)
        case .CMD_OBJ:
            if (!nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_obj(&opts)
        case .CMD_GEN:
            if (!nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_gen(&opts)
        case .CMD_TEST:
            if (opts.input_path != nil &&
                !nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_test(&opts)
        case .CMD_DOC:
            if (!nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_doc(&opts)
        case .CMD_FMT:
            if (!nc_plat_file_exists(opts.input_path)) {
                fprintf(stderr, "neoc: error: file not found: %s\n",
                        opts.input_path)
                return 1
            }
            return nc_driver_fmt(&opts)
        case .CMD_LSP:
            return nc_driver_lsp(&opts)
        case .CMD_NONE:
            return 1
    }
    return 1
}
