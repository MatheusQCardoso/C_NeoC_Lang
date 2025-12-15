#ifndef NEOC_DIAG_H
#define NEOC_DIAG_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

typedef enum DiagLevel {
    DIAG_ERROR,
    DIAG_WARN
} DiagLevel;

typedef struct SourceLoc {
    uint32_t file_id;
    uint32_t line;
    uint32_t col;
    uint32_t len;
} SourceLoc;

typedef struct SourceFile {
    const char *path;
    const char *src;
    size_t len;
    size_t *line_offsets;
    size_t line_count;
} SourceFile;

typedef struct DiagEngine {
    SourceFile *files;
    size_t file_count;
    size_t file_cap;
    size_t error_count;
    size_t warn_count;
    FILE *out;
    bool use_color;
} DiagEngine;

void diag_init(DiagEngine *d, FILE *out);
void diag_free(DiagEngine *d);
uint32_t diag_add_file(DiagEngine *d, const char *path,
                       const char *src, size_t len);

void diag_error(DiagEngine *d, SourceLoc loc, const char *fmt, ...);
void diag_error_hint(DiagEngine *d, SourceLoc loc,
                     const char *hint, const char *fmt, ...);
void diag_warn(DiagEngine *d, SourceLoc loc, const char *fmt, ...);

#endif
