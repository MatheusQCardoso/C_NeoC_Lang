#ifndef NEOC_DRIVER_H
#define NEOC_DRIVER_H

#include "cli.h"

int driver_run(const CliOptions *opts);
int driver_build(const CliOptions *opts);
int driver_gen(const CliOptions *opts);
int driver_test(const CliOptions *opts);

#endif
