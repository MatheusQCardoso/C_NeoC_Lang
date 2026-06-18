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
    const char **norm_paths;
    const char **include_dirs;
    size_t inc_dir_count;
    const char **known_types;
    size_t known_type_count;
    size_t known_type_cap;
    const char **kt_buckets;
    size_t kt_bcap;
    const char **ingested_hdrs;
    size_t ingested_count;
    size_t ingested_cap;
} LoadedUnit;

void loader_init(LoadedUnit *u);
void loader_free(LoadedUnit *u);
void loader_add_known_type(LoadedUnit *u, Arena *arena, InternTable *intern,
                           const char *name);
void loader_ingest_c_header(LoadedUnit *u, Arena *arena, InternTable *intern,
                            const char *from_path, const char *inc_path,
                            bool is_angle);
bool loader_load_file(LoadedUnit *u, Arena *arena, InternTable *intern,
                      DiagEngine *diag, StdUsage *usage,
                      const char *entry_path);

#endif
