/* NeoC self-hosted unified include loader */

include "c_ingest"
include "../lexer/lex_core"
include "../parser/parse_common"
include "../parser/parse_type"
include "../parser/parse_expr_ext"
include "../parser/parse_expr"
include "../parser/parse_stmt"
include "../parser/parse_decl"

struct AutoNeoEntry {
    const char *sym
    const char *mod
}

void nc_loader_init(LoadedUnit *u) {
    memset(u, 0, sizeof(LoadedUnit))
}

void nc_loader_free(LoadedUnit *u) {
    for (usize i = 0; i < u->file_count; ++i) {
        free(u->owned_srcs[i])
    }
    free(u->owned_srcs)
    free(u->norm_paths)
    free(u->files)
    free(u->vfiles)
    free((void *)u->known_types)
    free((void *)u->kt_buckets)
    free((void *)u->ingested_hdrs)
    memset(u, 0, sizeof(LoadedUnit))
}

bool nc_ends_with(const char *s, const char *suffix) {
    usize sl = strlen(s)
    usize xl = strlen(suffix)
    if (sl < xl) return false
    return strcmp(s + sl - xl, suffix) == 0
}

static bool nc_is_c_include(const char *path) {
    return nc_ends_with(path, ".h") || nc_ends_with(path, ".c")
}

static void nc_dir_of(const char *path, StrBuf *out) {
    nc_sb_clear(out)
    const char *s1 = strrchr(path, '/')
    const char *s2 = strrchr(path, '\\')
    const char *sep = s1
    if (s2 != nil && (s1 == nil || s2 > s1)) sep = s2
    if (sep != nil) {
        nc_sb_append_n(out, path, (usize)(sep - path))
    } else {
        nc_sb_append_c(out, '.')
    }
}

static bool nc_path_exists_or_vf(const LoadedUnit *u, const char *path) {
    if (nc_plat_file_exists(path)) return true
    return nc_find_vfile(u, path) != nil
}

static bool nc_resolve_nc(const LoadedUnit *u, const char *from_path,
                          const char *inc_path, StrBuf *out) {
    StrBuf mapped
    nc_sb_init(&mapped)
    for (usize i = 0; inc_path[i] != '\0'; ++i) {
        if (inc_path[i] == ':' && inc_path[i + 1] == ':') {
            nc_sb_append_c(&mapped, '/')
            i += 1
        } else {
            nc_sb_append_c(&mapped, inc_path[i])
        }
    }
    const char *mp = nc_sb_cstr(&mapped)
    const char *ext = nc_ends_with(mp, ".nc") ? "" : ".nc"

    if (strncmp(inc_path, "neo::", 5) == 0) {
        const char *home = getenv("NEOC_HOME")
        if (home != nil && home[0] != '\0') {
            nc_sb_clear(out)
            nc_sb_printf(out, "%s/stdlib/%s%s", home, mp, ext)
            if (nc_plat_file_exists(nc_sb_cstr(out))) {
                nc_sb_free(&mapped)
                return true
            }
        }
        nc_sb_clear(out)
        nc_sb_printf(out, "stdlib/%s%s", mp, ext)
        if (nc_plat_file_exists(nc_sb_cstr(out))) {
            nc_sb_free(&mapped)
            return true
        }
        StrBuf ed
        nc_sb_init(&ed)
        if (nc_plat_exe_dir(&ed)) {
            nc_sb_clear(out)
            nc_sb_printf(out, "%s/../share/neoc/stdlib/%s%s",
                         nc_sb_cstr(&ed), mp, ext)
            if (nc_plat_file_exists(nc_sb_cstr(out))) {
                nc_sb_free(&ed)
                nc_sb_free(&mapped)
                return true
            }
            nc_sb_clear(out)
            nc_sb_printf(out, "%s/../stdlib/%s%s", nc_sb_cstr(&ed), mp, ext)
            if (nc_plat_file_exists(nc_sb_cstr(out))) {
                nc_sb_free(&ed)
                nc_sb_free(&mapped)
                return true
            }
        }
        nc_sb_free(&ed)
    }

    StrBuf dir
    nc_sb_init(&dir)
    nc_dir_of(from_path, &dir)

    nc_sb_clear(out)
    nc_sb_printf(out, "%s/%s%s", nc_sb_cstr(&dir), mp, ext)
    if (nc_path_exists_or_vf(u, nc_sb_cstr(out))) {
        nc_sb_free(&dir)
        nc_sb_free(&mapped)
        return true
    }

    for (usize i = 0; i < u->inc_dir_count; ++i) {
        nc_sb_clear(out)
        nc_sb_printf(out, "%s/%s%s", u->include_dirs[i], mp, ext)
        if (nc_path_exists_or_vf(u, nc_sb_cstr(out))) {
            nc_sb_free(&dir)
            nc_sb_free(&mapped)
            return true
        }
    }

    nc_sb_clear(out)
    nc_sb_printf(out, "%s%s", mp, ext)
    nc_sb_free(&dir)
    nc_sb_free(&mapped)
    return nc_path_exists_or_vf(u, nc_sb_cstr(out))
}

bool nc_loader_resolve_path(const LoadedUnit *u, const char *from_path,
                            const char *inc_path, StrBuf *out) {
    return nc_resolve_nc(u, from_path, inc_path, out)
}

static void nc_normalize_path(const char *path, StrBuf *out) {
    nc_sb_clear(out)
    const char *segs[64]
    usize slens[64]
    usize sc = 0
    bool is_abs = (path[0] == '/')
    const char *p = path
    while (*p != '\0') {
        while (*p == '/' || *p == '\\') p += 1
        if (*p == '\0') break
        const char *st = p
        while (*p != '\0' && *p != '/' && *p != '\\') p += 1
        usize n = (usize)(p - st)
        if (n == 1 && st[0] == '.') continue
        if (n == 2 && st[0] == '.' && st[1] == '.') {
            if (sc > 0) sc -= 1
            continue
        }
        if (sc < 64) {
            segs[sc] = st
            slens[sc] = n
            sc += 1
        }
    }
    if (is_abs) nc_sb_append_c(out, '/')
    for (usize i = 0; i < sc; ++i) {
        if (i > 0) nc_sb_append_c(out, '/')
        nc_sb_append_n(out, segs[i], slens[i])
    }
    if (out->len == 0) nc_sb_append_c(out, '.')
}

static const VirtualFile *nc_find_vfile(const LoadedUnit *u,
                                        const char *path) {
    if (u->vfile_count == 0) return nil
    StrBuf np
    nc_sb_init(&np)
    nc_normalize_path(path, &np)
    const char *nps = nc_sb_cstr(&np)
    const VirtualFile *found = nil
    for (usize i = 0; i < u->vfile_count; ++i) {
        if (strcmp(nps, u->vfiles[i].norm_path) == 0) {
            found = &u->vfiles[i]
            break
        }
    }
    nc_sb_free(&np)
    return found
}

void nc_loader_add_vfile(LoadedUnit *u, Arena *arena, const char *path,
                         const char *src, usize len) {
    StrBuf np
    nc_sb_init(&np)
    nc_normalize_path(path, &np)
    const char *nps = nc_sb_cstr(&np)
    for (usize i = 0; i < u->vfile_count; ++i) {
        if (strcmp(nps, u->vfiles[i].norm_path) == 0) {
            u->vfiles[i].src = src
            u->vfiles[i].len = len
            nc_sb_free(&np)
            return
        }
    }
    if (u->vfile_count == u->vfile_cap) {
        usize nc = u->vfile_cap ? u->vfile_cap * 2 : 8
        VirtualFile *nv =
            (VirtualFile *)realloc(u->vfiles, nc * sizeof(VirtualFile))
        if (nv == nil) {
            nc_sb_free(&np)
            return
        }
        u->vfiles = nv
        u->vfile_cap = nc
    }
    char *copy = nc_arena_strdup(arena, nps, np.len)
    nc_sb_free(&np)
    u->vfiles[u->vfile_count] = VirtualFile{
        .norm_path = copy,
        .src = src,
        .len = len,
    }
    u->vfile_count += 1
}

static bool nc_already_loaded(const LoadedUnit *u, const char *path) {
    StrBuf np
    nc_sb_init(&np)
    nc_normalize_path(path, &np)
    const char *nps = nc_sb_cstr(&np)
    bool found = false
    for (usize i = 0; i < u->file_count; ++i) {
        if (strcmp(nps, u->norm_paths[i]) == 0) {
            found = true
            break
        }
    }
    nc_sb_free(&np)
    return found
}

static void nc_prescan_tok_includes(LoadedUnit *u, Arena *arena,
                                    InternTable *intern, DiagEngine *diag,
                                    StdUsage *usage, const char *canon,
                                    const TokenList *toks) {
    for (usize i = 0; i + 1 < toks->count; ++i) {
        if (toks->items[i].kind != .TOK_KW_INCLUDE) continue
        SourceLoc loc = toks->items[i].loc
        const Token *nt = &toks->items[i + 1]
        char *inc_path = nil
        bool is_angle = false
        if (nt->kind == .TOK_STRING) {
            inc_path = nc_arena_strdup(arena, nt->text, nt->len)
        } else if (nt->kind == .TOK_LT) {
            is_angle = true
            StrBuf sb
            nc_sb_init(&sb)
            usize j = i + 2
            while (j < toks->count && toks->items[j].kind != .TOK_GT &&
                   toks->items[j].kind != .TOK_NEWLINE &&
                   toks->items[j].kind != .TOK_EOF) {
                const Token *t = &toks->items[j]
                j += 1
                if (t->text != nil) nc_sb_append_n(&sb, t->text, t->len)
                else if (t->kind == .TOK_SLASH) nc_sb_append_c(&sb, '/')
                else if (t->kind == .TOK_DOT) nc_sb_append_c(&sb, '.')
                else if (t->kind == .TOK_COLON) nc_sb_append_c(&sb, ':')
                else if (t->kind == .TOK_MINUS) nc_sb_append_c(&sb, '-')
            }
            inc_path = nc_arena_strdup(arena, nc_sb_cstr(&sb), sb.len)
            nc_sb_free(&sb)
        }
        if (inc_path == nil) continue
        if (nc_is_c_include(inc_path)) {
            nc_std_add_ext_include(usage, arena, inc_path, is_angle)
            if (nc_ends_with(inc_path, ".h")) {
                nc_loader_ingest_c_header(u, arena, intern, canon,
                                          inc_path, is_angle)
            }
        } else {
            StrBuf res
            nc_sb_init(&res)
            if (nc_resolve_nc(u, canon, inc_path, &res)) {
                nc_load_recursive(u, arena, intern, diag, usage,
                                  nc_sb_cstr(&res), loc, true)
            }
            nc_sb_free(&res)
        }
    }

    if (strstr(canon, "stdlib/neo/") == nil) {
        static const AutoNeoEntry auto_neo[9] = {
            { "arena_new", "stdlib/neo/arena.nc" },
            { "list_new", "stdlib/neo/list.nc" },
            { "time_mono_sec", "stdlib/neo/time.nc" },
            { "time_mono_ms", "stdlib/neo/time.nc" },
            { "time_mono_us", "stdlib/neo/time.nc" },
            { "time_now_unix", "stdlib/neo/time.nc" },
            { "file_open", "stdlib/neo/fs.nc" },
            { "mutex_new", "stdlib/neo/sync.nc" },
            { "thread_spawn", "stdlib/neo/thread.nc" },
        }
        const char *[9] auto_syms
        for (usize j = 0; j < 9; ++j) {
            auto_syms[j] = nc_intern_cstr(intern, auto_neo[j].sym)
        }
        u32 auto_mask = 0
        SourceLoc none = { .file_id = 0, .line = 0, .col = 0, .len = 0 }
        for (usize i = 0; i < toks->count; ++i) {
            if (toks->items[i].kind != .TOK_IDENT ||
                toks->items[i].text == nil) {
                continue
            }
            const char *id = toks->items[i].text
            for (usize j = 0; j < 9; ++j) {
                if ((auto_mask & (1u << j)) == 0 && id == auto_syms[j]) {
                    auto_mask |= (1u << j)
                    if (!nc_already_loaded(u, auto_neo[j].mod) &&
                        nc_plat_file_exists(auto_neo[j].mod)) {
                        nc_load_recursive(u, arena, intern, diag, usage,
                                          auto_neo[j].mod, none, false)
                    }
                    break
                }
            }
        }
    }
}

static bool nc_load_recursive(LoadedUnit *u, Arena *arena,
                              InternTable *intern, DiagEngine *diag,
                              StdUsage *usage, const char *path,
                              SourceLoc from_loc, bool has_from) {
    if (nc_already_loaded(u, path)) {
        return true
    }

    usize len = 0
    char *src = nil
    const VirtualFile *vf = nc_find_vfile(u, path)
    if (vf != nil) {
        src = (char *)malloc(vf->len + 1)
        if (src != nil) {
            if (vf->len > 0) memcpy(src, vf->src, vf->len)
            src[vf->len] = '\0'
            len = vf->len
        }
    } else {
        src = nc_plat_read_file(path, &len)
    }
    if (src == nil) {
        if (has_from) {
            StrBuf em
            nc_sb_init(&em)
            nc_sb_printf(&em, "cannot open included file '%s'", path)
            nc_diag_error(diag, from_loc, nc_sb_cstr(&em))
            nc_sb_free(&em)
        } else if (!diag->silent) {
            fprintf(stderr, "neoc: error: cannot open file '%s'\n", path)
        }
        return false
    }

    char *canon = nc_arena_strdup(arena, path, strlen(path))
    u32 fid = nc_diag_add_file(diag, canon, src, len)

    if (u->file_count == u->file_cap) {
        usize ncap = u->file_cap ? u->file_cap * 2 : 8
        AstFile *nf = (AstFile *)realloc(u->files, ncap * sizeof(AstFile))
        char **ns = (char **)realloc(u->owned_srcs, ncap * sizeof(char *))
        char **nn = (char **)realloc(u->norm_paths, ncap * sizeof(char *))
        if (nf == nil || ns == nil || nn == nil) {
            free(src)
            fprintf(stderr, "neoc: fatal: out of memory in loader\n")
            exit(1)
        }
        u->files = nf
        u->owned_srcs = ns
        u->norm_paths = nn
        u->file_cap = ncap
    }

    StrBuf np_buf
    nc_sb_init(&np_buf)
    nc_normalize_path(path, &np_buf)
    char *norm = nc_arena_strdup(arena, nc_sb_cstr(&np_buf), np_buf.len)
    nc_sb_free(&np_buf)

    usize slot = u->file_count
    u->file_count += 1
    memset(&u->files[slot], 0, sizeof(AstFile))
    u->files[slot].file_id = fid
    u->files[slot].path = canon
    u->owned_srcs[slot] = src
    u->norm_paths[slot] = norm

    TokenList toks
    if (!nc_lex_file(arena, intern, diag, fid, src, len, &toks)) {
        nc_lex_free_tokens(&toks)
        return false
    }
    nc_prescan_tok_includes(u, arena, intern, diag, usage, canon, &toks)
    bool pok = nc_parse_file_with_types(arena, intern, diag, fid, canon, &toks,
                                        u->known_types, u->known_type_count,
                                        &u->files[slot])
    nc_lex_free_tokens(&toks)
    if (!pok) return false

    AstFile *af = &u->files[slot]
    for (usize i = 0; i < af->decl_count; ++i) {
        AstDecl *d = af->decls[i]
        if ((d->kind == .DK_STRUCT || d->kind == .DK_UNION ||
             d->kind == .DK_TAGGED_UNION || d->kind == .DK_ENUM ||
             d->kind == .DK_ERROR || d->kind == .DK_TYPEDEF) &&
            d->name != nil) {
            nc_loader_add_known_type(u, arena, intern, d->name)
        }
        if (d->kind != .DK_INCLUDE || d->text == nil) {
            continue
        }
        if (nc_is_c_include(d->text)) {
            nc_std_add_ext_include(usage, arena, d->text, d->is_angle)
            continue
        }
        StrBuf res
        nc_sb_init(&res)
        if (!nc_resolve_nc(u, canon, d->text, &res)) {
            StrBuf em
            nc_sb_init(&em)
            nc_sb_printf(&em, "included NeoC file not found: '%s'", d->text)
            nc_diag_error(diag, d->loc, nc_sb_cstr(&em))
            nc_sb_free(&em)
            nc_sb_free(&res)
            return false
        }
        if (!nc_already_loaded(u, nc_sb_cstr(&res))) {
            bool ok = nc_load_recursive(u, arena, intern, diag, usage,
                                        nc_sb_cstr(&res), d->loc, true)
            nc_sb_free(&res)
            if (!ok) return false
        } else {
            nc_sb_free(&res)
        }
    }
    return true
}

bool nc_loader_load_file(LoadedUnit *u, Arena *arena, InternTable *intern,
                         DiagEngine *diag, StdUsage *usage,
                         const char *entry_path) {
    SourceLoc none = { .file_id = 0, .line = 0, .col = 0, .len = 0 }
    return nc_load_recursive(u, arena, intern, diag, usage,
                             entry_path, none, false)
}
