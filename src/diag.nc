/* NeoC self-hosted diagnostic engine */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

include "str"

#ifdef _WIN32
#include <io.h>
#else
#include <unistd.h>
#endif

struct SourceLoc {
    u32 file_id
    u32 line
    u32 col
    u32 len
}

struct SourceFile {
    const char *path
    const char *src
    usize len
    usize *line_offsets
    usize line_count
}

struct DiagItem {
    SourceLoc loc
    char *msg
    char *hint
}

struct DiagEngine {
    SourceFile *files
    usize file_count
    usize file_cap
    DiagItem *items
    usize item_count
    usize item_cap
    usize error_count
    usize warn_count
    FILE *out
    bool use_color
    bool capture
    bool silent
}

static void nc_push_offset(usize **arr, usize *count, usize *cap, usize val) {
    if (*count == *cap) {
        usize ncap = *cap ? (*cap * 2) : 64
        usize *na = (usize *)realloc(*arr, ncap * sizeof(usize))
        if (na == nil) {
            fprintf(stderr, "neoc: fatal: out of memory in diag\n")
            exit(1)
        }
        *arr = na
        *cap = ncap
    }
    (*arr)[*count] = val
    *count += 1
}

void nc_diag_init(DiagEngine *d, FILE *out) {
    d->files = nil
    d->file_count = 0
    d->file_cap = 0
    d->items = nil
    d->item_count = 0
    d->item_cap = 0
    d->error_count = 0
    d->warn_count = 0
    d->capture = false
    d->silent = false
    d->out = (out != nil) ? out : stderr
#ifdef _WIN32
    d->use_color = _isatty(_fileno(d->out)) != 0
#else
    d->use_color = isatty(fileno(d->out)) != 0
#endif
}

void nc_diag_free(DiagEngine *d) {
    for (usize i = 0; i < d->file_count; ++i) {
        free(d->files[i].line_offsets)
    }
    free(d->files)
    for (usize i = 0; i < d->item_count; ++i) {
        free(d->items[i].msg)
        free(d->items[i].hint)
    }
    free(d->items)
    d->files = nil
    d->file_count = 0
    d->file_cap = 0
    d->items = nil
    d->item_count = 0
    d->item_cap = 0
}

static char *nc_diag_strdup(const char *s) {
    if (s == nil) return nil
    usize n = strlen(s)
    char *copy = (char *)malloc(n + 1)
    if (copy == nil) return nil
    memcpy(copy, s, n + 1)
    return copy
}

u32 nc_diag_add_file(DiagEngine *d, const char *path,
                     const char *src, usize len) {
    if (d->file_count == d->file_cap) {
        usize ncap = d->file_cap ? (d->file_cap * 2) : 8
        SourceFile *nf =
            (SourceFile *)realloc(d->files, ncap * sizeof(SourceFile))
        if (nf == nil) {
            fprintf(stderr, "neoc: fatal: out of memory in diag\n")
            exit(1)
        }
        d->files = nf
        d->file_cap = ncap
    }
    u32 id = (u32)d->file_count
    d->files[id].path = (path != nil) ? path : "<input>"
    d->files[id].src = (src != nil) ? src : ""
    d->files[id].len = len
    d->files[id].line_offsets = nil
    d->files[id].line_count = 0
    d->file_count += 1
    return id
}

static void nc_ensure_line_offsets(SourceFile *f) {
    if (f->line_offsets != nil) return
    usize *offs = nil
    usize count = 0
    usize cap = 0
    nc_push_offset(&offs, &count, &cap, 0)
    for (usize i = 0; i < f->len; ++i) {
        if (f->src[i] == '\r') {
            if (i + 1 < f->len && f->src[i + 1] == '\n') i += 1
            nc_push_offset(&offs, &count, &cap, i + 1)
        } else if (f->src[i] == '\n') {
            nc_push_offset(&offs, &count, &cap, i + 1)
        }
    }
    f->line_offsets = offs
    f->line_count = count
}

static void nc_print_snippet(DiagEngine *d, SourceLoc loc) {
    if (loc.file_id >= d->file_count || loc.line == 0) return
    SourceFile *f = &d->files[loc.file_id]
    nc_ensure_line_offsets(f)
    usize lidx = (usize)(loc.line - 1)
    if (lidx >= f->line_count) return
    usize start = f->line_offsets[lidx]
    usize end = f->len
    if (lidx + 1 < f->line_count) {
        end = f->line_offsets[lidx + 1]
    }
    while (end > start &&
           (f->src[end - 1] == '\n' || f->src[end - 1] == '\r')) {
        end -= 1
    }
    usize line_len = end - start
    fprintf(d->out, " %4u | ", loc.line)
    if (line_len > 0) fwrite(f->src + start, 1, line_len, d->out)
    fputc('\n', d->out)
    fprintf(d->out, "      | ")
    u32 pad = (loc.col > 0) ? (loc.col - 1) : 0
    for (u32 i = 0; i < pad; ++i) {
        char ch = (i < line_len && f->src[start + i] == '\t') ? '\t' : ' '
        fputc(ch, d->out)
    }
    if (d->use_color) fputs("\x1b[1;35m", d->out)
    fputc('^', d->out)
    u32 span = (loc.len > 1) ? (loc.len - 1) : 0
    for (u32 i = 0; i < span; ++i) fputc('~', d->out)
    if (d->use_color) fputs("\x1b[0m", d->out)
    fputc('\n', d->out)
}

void nc_diag_error_hint(DiagEngine *d, SourceLoc loc,
                        const char *hint, const char *msg) {
    d->error_count += 1
    if (d->capture) {
        if (d->item_count == d->item_cap) {
            usize ncap = d->item_cap ? (d->item_cap * 2) : 16
            DiagItem *ni =
                (DiagItem *)realloc(d->items, ncap * sizeof(DiagItem))
            if (ni != nil) {
                d->items = ni
                d->item_cap = ncap
            }
        }
        if (d->item_count < d->item_cap) {
            char *hcopy = nil
            if (hint != nil && hint[0] != '\0') hcopy = nc_diag_strdup(hint)
            d->items[d->item_count] = DiagItem{
                .loc = loc,
                .msg = nc_diag_strdup(msg),
                .hint = hcopy,
            }
            d->item_count += 1
        }
    }
    if (d->silent) return
    if (loc.file_id < d->file_count && loc.line > 0) {
        const char *p = d->files[loc.file_id].path
        u32 col = (loc.col > 0) ? loc.col : 1
        fprintf(d->out, "%s:%u:%u: ", p, loc.line, col)
    } else if (loc.file_id < d->file_count) {
        fprintf(d->out, "%s: ", d->files[loc.file_id].path)
    } else {
        fprintf(d->out, "neoc: ")
    }
    if (d->use_color) fprintf(d->out, "\x1b[1;31merror:\x1b[0m %s\n", msg)
    else fprintf(d->out, "error: %s\n", msg)
    nc_print_snippet(d, loc)
    if (hint != nil && hint[0] != '\0') {
        if (d->use_color) {
            fprintf(d->out, "  \x1b[1;36mhint:\x1b[0m %s\n", hint)
        } else {
            fprintf(d->out, "  hint: %s\n", hint)
        }
    }
}

void nc_diag_error(DiagEngine *d, SourceLoc loc, const char *msg) {
    nc_diag_error_hint(d, loc, nil, msg)
}

static void nc_diag_vformat(StrBuf *out, const char *fmt, va_list ap) {
    va_list ap2
    va_copy(ap2, ap)
    char tmp[256]
    i32 need = vsnprintf(tmp, 256, fmt, ap)
    if (need > 0) {
        if ((usize)need < 256) {
            nc_sb_append_n(out, tmp, (usize)need)
        } else {
            nc_sb_reserve(out, (usize)need)
            char *dst = (out->data != nil) ? out->data : out->sbo
            vsnprintf(dst + out->len, (usize)need + 1, fmt, ap2)
            out->len += (usize)need
        }
    }
    va_end(ap2)
}

void nc_diag_errorf(DiagEngine *d, SourceLoc loc, const char *fmt, ...) {
    StrBuf sb
    nc_sb_init(&sb)
    va_list ap
    va_start(ap, fmt)
    nc_diag_vformat(&sb, fmt, ap)
    va_end(ap)
    nc_diag_error_hint(d, loc, nil, nc_sb_cstr(&sb))
    nc_sb_free(&sb)
}

void nc_diag_error_hintf(DiagEngine *d, SourceLoc loc,
                         const char *hint, const char *fmt, ...) {
    StrBuf sb
    nc_sb_init(&sb)
    va_list ap
    va_start(ap, fmt)
    nc_diag_vformat(&sb, fmt, ap)
    va_end(ap)
    nc_diag_error_hint(d, loc, hint, nc_sb_cstr(&sb))
    nc_sb_free(&sb)
}

test "nc diag crlf indexing" {
    DiagEngine d
    FILE *sink = fopen("/tmp/nc_diag_test.tmp", "wb")
    assert(sink != nil)
    nc_diag_init(&d, sink)
    defer {
        nc_diag_free(&d)
        fclose(sink)
        remove("/tmp/nc_diag_test.tmp")
    }
    const char *src = "a\r\nbad_token\r\n"
    u32 fid = nc_diag_add_file(&d, "t.nc", src, strlen(src))
    assert(d.files[fid].line_count == 0)
    assert(d.files[fid].line_offsets == nil)
    SourceLoc loc = { .file_id = fid, .line = 2, .col = 1, .len = 3 }
    nc_diag_error_hint(&d, loc, "fix it", "boom")
    assert(d.files[fid].line_count == 3)
    assert(d.error_count == 1)
    nc_diag_errorf(&d, loc, "bad %s=%d", "x", 9)
    assert(d.error_count == 2)
}
