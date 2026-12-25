/* Document store and compiler analysis wrapper for neoc lsp */

include "../sema/sema"
include "lsp_json"

struct LspDoc {
    char *uri
    char *path
    char *text
    usize len
}

struct LspState {
    LspDoc *docs
    usize doc_count
    usize doc_cap
    bool shutdown_requested
}

struct LspAnalysis {
    Arena arena
    InternTable intern
    DiagEngine diag
    LoadedUnit unit
    Sema sema
    StdUsage usage
    bool loaded
    bool checked
    u32 entry_fid
    usize entry_slot
}

static char *ls_strdup_n(const char *s, usize n) {
    char *copy = (char *)malloc(n + 1)
    if (copy == nil) return nil
    if (n > 0) memcpy(copy, s, n)
    copy[n] = '\0'
    return copy
}

void nc_lsp_state_init(LspState *st) {
    memset(st, 0, sizeof(LspState))
}

void nc_lsp_state_free(LspState *st) {
    for (usize i = 0; i < st->doc_count; ++i) {
        free(st->docs[i].uri)
        free(st->docs[i].path)
        free(st->docs[i].text)
    }
    free(st->docs)
    memset(st, 0, sizeof(LspState))
}

LspDoc *nc_lsp_doc_find(LspState *st, const char *uri) {
    for (usize i = 0; i < st->doc_count; ++i) {
        if (strcmp(st->docs[i].uri, uri) == 0) return &st->docs[i]
    }
    return nil
}

const LspDoc *nc_lsp_doc_find_const(const LspState *st, const char *uri) {
    for (usize i = 0; i < st->doc_count; ++i) {
        if (strcmp(st->docs[i].uri, uri) == 0) return &st->docs[i]
    }
    return nil
}

LspDoc *nc_lsp_doc_upsert(LspState *st, const char *uri,
                          const char *text, usize len) {
    LspDoc *existing = nc_lsp_doc_find(st, uri)
    if (existing != nil) {
        char *nt = ls_strdup_n(text, len)
        if (nt == nil) return existing
        free(existing->text)
        existing->text = nt
        existing->len = len
        return existing
    }
    if (st->doc_count == st->doc_cap) {
        usize nc = st->doc_cap ? st->doc_cap * 2 : 8
        LspDoc *nd = (LspDoc *)realloc(st->docs, nc * sizeof(LspDoc))
        if (nd == nil) return nil
        st->docs = nd
        st->doc_cap = nc
    }
    StrBuf pb
    nc_sb_init(&pb)
    nc_lsp_uri_to_path(uri, &pb)
    LspDoc *d = &st->docs[st->doc_count]
    d->uri = ls_strdup_n(uri, strlen(uri))
    d->path = ls_strdup_n(nc_sb_cstr(&pb), pb.len)
    d->text = ls_strdup_n(text, len)
    d->len = len
    nc_sb_free(&pb)
    st->doc_count += 1
    return d
}

void nc_lsp_doc_remove(LspState *st, const char *uri) {
    for (usize i = 0; i < st->doc_count; ++i) {
        if (strcmp(st->docs[i].uri, uri) != 0) continue
        free(st->docs[i].uri)
        free(st->docs[i].path)
        free(st->docs[i].text)
        for (usize j = i + 1; j < st->doc_count; ++j) {
            st->docs[j - 1] = st->docs[j]
        }
        st->doc_count -= 1
        return
    }
}

void nc_lsp_analyze(const LspState *st, const LspDoc *doc, LspAnalysis *an) {
    memset(an, 0, sizeof(LspAnalysis))
    nc_arena_init(&an->arena, 0)
    nc_intern_init(&an->intern, &an->arena)
    nc_diag_init(&an->diag, stderr)
    an->diag.capture = true
    an->diag.silent = true
    nc_loader_init(&an->unit)
    nc_std_usage_init(&an->usage)

    for (usize i = 0; i < st->doc_count; ++i) {
        const LspDoc *od = &st->docs[i]
        nc_loader_add_vfile(&an->unit, &an->arena, od->path, od->text, od->len)
    }

    an->loaded = nc_loader_load_file(&an->unit, &an->arena, &an->intern,
                                     &an->diag, &an->usage, doc->path)

    if (an->unit.file_count > 0) {
        StrBuf norm
        nc_sb_init(&norm)
        nc_lsp_norm_path(doc->path, &norm)
        const char *nps = nc_sb_cstr(&norm)
        an->entry_slot = an->unit.file_count - 1
        an->entry_fid = an->unit.files[an->entry_slot].file_id
        for (usize i = 0; i < an->unit.file_count; ++i) {
            if (an->unit.norm_paths[i] != nil &&
                strcmp(an->unit.norm_paths[i], nps) == 0) {
                an->entry_slot = i
                an->entry_fid = an->unit.files[i].file_id
                break
            }
        }
        nc_sb_free(&norm)
    }

    if (an->loaded) {
        an->checked = nc_sema_check_unit(&an->sema, &an->arena, &an->intern,
                                         &an->diag, &an->usage, &an->unit)
    }
}

void nc_lsp_analysis_free(LspAnalysis *an) {
    nc_loader_free(&an->unit)
    nc_diag_free(&an->diag)
    nc_intern_free(&an->intern)
    nc_arena_free(&an->arena)
    memset(an, 0, sizeof(LspAnalysis))
}

static char *ls_blank_line_copy(const char *src, usize len, u32 line0) {
    char *copy = ls_strdup_n(src, len)
    if (copy == nil) return nil
    u32 cur = 0
    usize i = 0
    while (cur < line0 && i < len) {
        if (copy[i] == '\r') {
            if (i + 1 < len && copy[i + 1] == '\n') i += 1
            cur += 1
        } else if (copy[i] == '\n') {
            cur += 1
        }
        i += 1
    }
    if (cur == line0) {
        bool in_str = false
        bool in_chr = false
        while (i < len && copy[i] != '\n' && copy[i] != '\r') {
            char ch = copy[i]
            if (in_str || in_chr) {
                if (ch == '\\' && i + 1 < len &&
                    copy[i + 1] != '\n' && copy[i + 1] != '\r') {
                    copy[i] = ' '
                    copy[i + 1] = ' '
                    i += 2
                    continue
                }
                if (in_str && ch == '"') in_str = false
                else if (in_chr && ch == '\'') in_chr = false
                copy[i] = ' '
                i += 1
                continue
            }
            if (ch == '"') {
                in_str = true
                copy[i] = ' '
            } else if (ch == '\'') {
                in_chr = true
                copy[i] = ' '
            } else if (ch != '{' && ch != '}') {
                copy[i] = ' '
            }
            i += 1
        }
    }
    return copy
}

void nc_lsp_analyze_for_completion(const LspState *st, const LspDoc *doc,
                                   u32 line0, LspAnalysis *an) {
    nc_lsp_analyze(st, doc, an)
    if (an->loaded) return
    nc_lsp_analysis_free(an)

    char *clean = ls_blank_line_copy(doc->text, doc->len, line0)
    if (clean == nil) {
        nc_lsp_analyze(st, doc, an)
        return
    }
    memset(an, 0, sizeof(LspAnalysis))
    nc_arena_init(&an->arena, 0)
    nc_intern_init(&an->intern, &an->arena)
    nc_diag_init(&an->diag, stderr)
    an->diag.capture = true
    an->diag.silent = true
    nc_loader_init(&an->unit)
    nc_std_usage_init(&an->usage)

    for (usize i = 0; i < st->doc_count; ++i) {
        const LspDoc *od = &st->docs[i]
        if (od == doc) {
            nc_loader_add_vfile(&an->unit, &an->arena, od->path,
                                clean, doc->len)
        } else {
            nc_loader_add_vfile(&an->unit, &an->arena, od->path,
                                od->text, od->len)
        }
    }

    an->loaded = nc_loader_load_file(&an->unit, &an->arena, &an->intern,
                                     &an->diag, &an->usage, doc->path)
    if (an->unit.file_count > 0) {
        StrBuf norm
        nc_sb_init(&norm)
        nc_lsp_norm_path(doc->path, &norm)
        const char *nps = nc_sb_cstr(&norm)
        an->entry_slot = an->unit.file_count - 1
        an->entry_fid = an->unit.files[an->entry_slot].file_id
        for (usize i = 0; i < an->unit.file_count; ++i) {
            if (an->unit.norm_paths[i] != nil &&
                strcmp(an->unit.norm_paths[i], nps) == 0) {
                an->entry_slot = i
                an->entry_fid = an->unit.files[i].file_id
                break
            }
        }
        nc_sb_free(&norm)
    }
    if (an->loaded) {
        an->checked = nc_sema_check_unit(&an->sema, &an->arena, &an->intern,
                                         &an->diag, &an->usage, &an->unit)
    }
    free(clean)
}
