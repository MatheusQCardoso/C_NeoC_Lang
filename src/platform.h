#ifndef NEOC_PLATFORM_H
#define NEOC_PLATFORM_H

#include "str.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct PlatFileList {
    char **items;
    size_t count;
    size_t cap;
} PlatFileList;

char *plat_read_file(const char *path, size_t *out_len);
bool plat_write_file(const char *path, const char *data, size_t len);
bool plat_file_exists(const char *path);
bool plat_is_dir(const char *path);
void plat_temp_dir(StrBuf *out);
const char *plat_exe_ext(void);
double plat_now_sec(void);
int plat_run_cmd(const char *const *argv);
bool plat_run_capture(const char *cmd, StrBuf *out);
bool plat_mkdir(const char *path);
uint64_t plat_hash64(const void *data, size_t len);
bool plat_find_nc_tests(const char *dir, PlatFileList *out);
void plat_file_list_free(PlatFileList *list);

#endif
