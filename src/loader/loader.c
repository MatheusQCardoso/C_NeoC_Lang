#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "loader/loader.h"
#include "lexer/lexer.h"
#include "parser/parser.h"
#include "platform.h"

#include <stdlib.h>
#include <string.h>

void loader_init(LoadedUnit *u)
{
    memset(u, 0, sizeof(*u));
}

void loader_free(LoadedUnit *u)
{
    for (size_t i = 0; i < u->file_count; ++i) {
        free(u->owned_srcs[i]);
    }
    free(u->owned_srcs);
    free(u->files);
    memset(u, 0, sizeof(*u));
}

static bool ends_with(const char *s, const char *suffix)
{
    size_t sl = strlen(s);
    size_t xl = strlen(suffix);
    if (sl < xl) return false;
    return strcmp(s + sl - xl, suffix) == 0;
}

static bool is_c_include(const char *path)
{
    return ends_with(path, ".h") || ends_with(path, ".c");
}

static void dir_of(const char *path, StrBuf *out)
{
    sb_clear(out);
    const char *s1 = strrchr(path, '/');
    const char *s2 = strrchr(path, '\\');
    const char *sep = (s2 && (!s1 || s2 > s1)) ? s2 : s1;
    if (sep) {
        sb_append_n(out, path, (size_t)(sep - path));
    } else {
        sb_append_c(out, '.');
    }
}

static bool resolve_nc(const LoadedUnit *u, const char *from_path,
                       const char *inc_path, StrBuf *out)
{
    StrBuf dir;
    sb_init(&dir);
    dir_of(from_path, &dir);

    const char *ext = ends_with(inc_path, ".nc") ? "" : ".nc";
    sb_clear(out);
    sb_printf(out, "%s/%s%s", sb_cstr(&dir), inc_path, ext);
    if (plat_file_exists(sb_cstr(out))) {
        sb_free(&dir);
        return true;
    }

    for (size_t i = 0; i < u->inc_dir_count; ++i) {
        sb_clear(out);
        sb_printf(out, "%s/%s%s", u->include_dirs[i], inc_path, ext);
        if (plat_file_exists(sb_cstr(out))) {
            sb_free(&dir);
            return true;
        }
    }

    sb_clear(out);
    sb_printf(out, "%s%s", inc_path, ext);
    sb_free(&dir);
    return plat_file_exists(sb_cstr(out));
}

static bool already_loaded(const LoadedUnit *u, const char *path)
{
    for (size_t i = 0; i < u->file_count; ++i) {
        if (strcmp(u->files[i].path, path) == 0) {
            return true;
        }
    }
    return false;
}

static bool load_recursive(LoadedUnit *u, Arena *arena, InternTable *intern,
                           DiagEngine *diag, StdUsage *usage,
                           const char *path, SourceLoc from_loc, bool has_from)
{
    if (already_loaded(u, path)) {
        return true;
    }

    size_t len = 0u;
    char *src = plat_read_file(path, &len);
    if (!src) {
        if (has_from) {
            diag_error(diag, from_loc, "cannot open included file '%s'", path);
        } else {
            fprintf(stderr, "neoc: error: cannot open file '%s'\n", path);
        }
        return false;
    }

    char *canon = arena_strdup(arena, path, strlen(path));
    uint32_t fid = diag_add_file(diag, canon, src, len);

    if (u->file_count == u->file_cap) {
        size_t ncap = u->file_cap ? u->file_cap * 2u : 8u;
        AstFile *nf = (AstFile *)realloc(u->files, ncap * sizeof(AstFile));
        char **ns = (char **)realloc(u->owned_srcs, ncap * sizeof(char *));
        if (!nf || !ns) {
            free(src);
            fprintf(stderr, "neoc: fatal: out of memory in loader\n");
            exit(EXIT_FAILURE);
        }
        u->files = nf;
        u->owned_srcs = ns;
        u->file_cap = ncap;
    }

    size_t slot = u->file_count++;
    memset(&u->files[slot], 0, sizeof(AstFile));
    u->files[slot].file_id = fid;
    u->files[slot].path = canon;
    u->owned_srcs[slot] = src;

    TokenList toks;
    if (!lex_file(arena, intern, diag, fid, src, len, &toks)) {
        return false;
    }
    if (!parse_file(arena, intern, diag, fid, canon, &toks, &u->files[slot])) {
        return false;
    }

    AstFile *af = &u->files[slot];
    for (size_t i = 0; i < af->decl_count; ++i) {
        AstDecl *d = af->decls[i];
        if (d->kind != DK_INCLUDE || !d->text) {
            continue;
        }
        if (is_c_include(d->text)) {
            std_add_ext_include(usage, arena, d->text, d->is_angle);
            continue;
        }
        StrBuf res;
        sb_init(&res);
        if (!resolve_nc(u, canon, d->text, &res)) {
            diag_error(diag, d->loc,
                       "included NeoC file not found: '%s'", d->text);
            sb_free(&res);
            return false;
        }
        bool ok = load_recursive(u, arena, intern, diag, usage,
                                 sb_cstr(&res), d->loc, true);
        sb_free(&res);
        if (!ok) {
            return false;
        }
    }
    return true;
}

bool loader_load_file(LoadedUnit *u, Arena *arena, InternTable *intern,
                      DiagEngine *diag, StdUsage *usage,
                      const char *entry_path)
{
    SourceLoc none = { 0u, 0u, 0u, 0u };
    return load_recursive(u, arena, intern, diag, usage,
                          entry_path, none, false);
}
