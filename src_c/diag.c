#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "diag.h"

#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <io.h>
#define neoc_isatty(fd) _isatty(fd)
#define neoc_fileno(fp) _fileno(fp)
#else
#include <unistd.h>
#define neoc_isatty(fd) isatty(fd)
#define neoc_fileno(fp) fileno(fp)
#endif

static void oom(void)
{
    fprintf(stderr, "neoc: fatal: out of memory in diag\n");
    exit(EXIT_FAILURE);
}

static void push_offset(size_t **arr, size_t *count, size_t *cap, size_t val)
{
    if (*count == *cap) {
        size_t ncap = *cap ? (*cap * 2u) : 64u;
        size_t *na = (size_t *)realloc(*arr, ncap * sizeof(size_t));
        if (!na) {
            oom();
        }
        *arr = na;
        *cap = ncap;
    }
    (*arr)[(*count)++] = val;
}

void diag_init(DiagEngine *d, FILE *out)
{
    d->files = NULL;
    d->file_count = 0;
    d->file_cap = 0;
    d->error_count = 0;
    d->warn_count = 0;
    d->out = out ? out : stderr;
    d->use_color = neoc_isatty(neoc_fileno(d->out)) != 0;
}

void diag_free(DiagEngine *d)
{
    for (size_t i = 0; i < d->file_count; ++i) {
        free(d->files[i].line_offsets);
    }
    free(d->files);
    d->files = NULL;
    d->file_count = 0;
    d->file_cap = 0;
}

uint32_t diag_add_file(DiagEngine *d, const char *path,
                       const char *src, size_t len)
{
    if (d->file_count == d->file_cap) {
        size_t ncap = d->file_cap ? (d->file_cap * 2u) : 8u;
        SourceFile *nf =
            (SourceFile *)realloc(d->files, ncap * sizeof(SourceFile));
        if (!nf) {
            oom();
        }
        d->files = nf;
        d->file_cap = ncap;
    }

    uint32_t id = (uint32_t)d->file_count;
    d->files[id].path = path ? path : "<input>";
    d->files[id].src = src ? src : "";
    d->files[id].len = len;
    d->files[id].line_offsets = NULL;
    d->files[id].line_count = 0u;
    d->file_count++;
    return id;
}

static void ensure_line_offsets(SourceFile *f)
{
    if (f->line_offsets) return;
    size_t *offs = NULL;
    size_t count = 0u;
    size_t cap = 0u;
    push_offset(&offs, &count, &cap, 0u);
    for (size_t i = 0; i < f->len; ++i) {
        if (f->src[i] == '\r') {
            if (i + 1u < f->len && f->src[i + 1u] == '\n') ++i;
            push_offset(&offs, &count, &cap, i + 1u);
        } else if (f->src[i] == '\n') {
            push_offset(&offs, &count, &cap, i + 1u);
        }
    }
    f->line_offsets = offs;
    f->line_count = count;
}

static size_t line_end_offset(const SourceFile *f, size_t line_idx)
{
    size_t start = f->line_offsets[line_idx];
    size_t end = (line_idx + 1u < f->line_count)
                     ? f->line_offsets[line_idx + 1u]
                     : f->len;
    while (end > start &&
           (f->src[end - 1u] == '\n' || f->src[end - 1u] == '\r')) {
        --end;
    }
    return end;
}

static void print_snippet(DiagEngine *d, SourceLoc loc)
{
    if (loc.file_id >= d->file_count || loc.line == 0u) {
        return;
    }
    SourceFile *f = &d->files[loc.file_id];
    ensure_line_offsets(f);
    size_t lidx = (size_t)(loc.line - 1u);
    if (lidx >= f->line_count) {
        return;
    }

    size_t start = f->line_offsets[lidx];
    size_t end = line_end_offset(f, lidx);
    size_t line_len = end - start;

    fprintf(d->out, " %4u | ", loc.line);
    if (line_len > 0u) {
        fwrite(f->src + start, 1u, line_len, d->out);
    }
    fputc('\n', d->out);

    fprintf(d->out, "      | ");
    uint32_t pad = (loc.col > 0u) ? (loc.col - 1u) : 0u;
    for (uint32_t i = 0; i < pad; ++i) {
        char ch = (i < line_len && f->src[start + i] == '\t') ? '\t' : ' ';
        fputc(ch, d->out);
    }

    if (d->use_color) {
        fputs("\x1b[1;35m", d->out);
    }
    fputc('^', d->out);
    uint32_t span = (loc.len > 1u) ? (loc.len - 1u) : 0u;
    for (uint32_t i = 0; i < span; ++i) {
        fputc('~', d->out);
    }
    if (d->use_color) {
        fputs("\x1b[0m", d->out);
    }
    fputc('\n', d->out);
}

static void diag_vemit(DiagEngine *d, DiagLevel level, SourceLoc loc,
                       const char *hint, const char *fmt, va_list ap)
{
    const char *lbl = (level == DIAG_ERROR) ? "error" : "warning";
    const char *clr = (level == DIAG_ERROR) ? "\x1b[1;31m" : "\x1b[1;33m";
    if (level == DIAG_ERROR) {
        d->error_count++;
    } else {
        d->warn_count++;
    }

    if (loc.file_id < d->file_count && loc.line > 0u) {
        const char *path = d->files[loc.file_id].path;
        uint32_t col = loc.col > 0u ? loc.col : 1u;
        fprintf(d->out, "%s:%u:%u: ", path, loc.line, col);
    } else if (loc.file_id < d->file_count) {
        fprintf(d->out, "%s: ", d->files[loc.file_id].path);
    } else {
        fprintf(d->out, "neoc: ");
    }

    if (d->use_color) {
        fprintf(d->out, "%s%s:\x1b[0m ", clr, lbl);
    } else {
        fprintf(d->out, "%s: ", lbl);
    }

    vfprintf(d->out, fmt, ap);
    fputc('\n', d->out);
    print_snippet(d, loc);

    if (hint && hint[0]) {
        if (d->use_color) {
            fprintf(d->out, "  \x1b[1;36mhint:\x1b[0m %s\n", hint);
        } else {
            fprintf(d->out, "  hint: %s\n", hint);
        }
    }
}

void diag_error(DiagEngine *d, SourceLoc loc, const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    diag_vemit(d, DIAG_ERROR, loc, NULL, fmt, ap);
    va_end(ap);
}

void diag_error_hint(DiagEngine *d, SourceLoc loc,
                     const char *hint, const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    diag_vemit(d, DIAG_ERROR, loc, hint, fmt, ap);
    va_end(ap);
}

void diag_warn(DiagEngine *d, SourceLoc loc, const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    diag_vemit(d, DIAG_WARN, loc, NULL, fmt, ap);
    va_end(ap);
}
