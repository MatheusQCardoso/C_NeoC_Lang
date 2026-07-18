/* NeoC self-hosted diagnostic engine */

include "str"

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

struct DiagEngine {
    SourceFile *files
    usize file_count
    usize file_cap
    usize error_count
    usize warn_count
    FILE *out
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
    d->error_count = 0
    d->warn_count = 0
    d->out = (out != nil) ? out : stderr
}

void nc_diag_free(DiagEngine *d) {
    for (usize i = 0; i < d->file_count; ++i) {
        free(d->files[i].line_offsets)
    }
    free(d->files)
    d->files = nil
    d->file_count = 0
    d->file_cap = 0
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
    fputc('^', d->out)
    u32 span = (loc.len > 1) ? (loc.len - 1) : 0
    for (u32 i = 0; i < span; ++i) fputc('~', d->out)
    fputc('\n', d->out)
}

void nc_diag_error_hint(DiagEngine *d, SourceLoc loc,
                        const char *hint, const char *msg) {
    d->error_count += 1
    if (loc.file_id < d->file_count && loc.line > 0) {
        const char *p = d->files[loc.file_id].path
        u32 col = (loc.col > 0) ? loc.col : 1
        fprintf(d->out, "%s:%u:%u: error: %s\n", p, loc.line, col, msg)
    } else {
        fprintf(d->out, "neoc: error: %s\n", msg)
    }
    nc_print_snippet(d, loc)
    if (hint != nil && hint[0] != '\0') {
        fprintf(d->out, "  hint: %s\n", hint)
    }
}

void nc_diag_error(DiagEngine *d, SourceLoc loc, const char *msg) {
    nc_diag_error_hint(d, loc, nil, msg)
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
}
