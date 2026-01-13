#ifndef NEOC_LOADER_H
#define NEOC_LOADER_H

#include "arena.h"
#include "ast/ast.h"
#include "diag.h"
#include "std_map/std_map.h"
#include "str.h"

#include <stdbool.h>
#include <stddef.h>

typedef struct LoadedUnit {
    AstFile *files;
    size_t file_count;
    size_t file_cap;
    char **owned_srcs;
    size_t src_cap;
    const char **include_dirs;
    size_t inc_dir_count;
} LoadedUnit;

void loader_init(LoadedUnit *u);
void loader_free(LoadedUnit *u);
bool loader_load_file(LoadedUnit *u, Arena *arena, InternTable *intern,
                      DiagEngine *diag, StdUsage *usage,
                      const char *entry_path);

#endif
