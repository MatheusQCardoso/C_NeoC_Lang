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
    free((void *)u->norm_paths);
    free((void *)u->known_types);
    free((void *)u->kt_buckets);
    free((void *)u->ingested_hdrs);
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
    StrBuf mapped;
    sb_init(&mapped);
    for (size_t i = 0; inc_path[i]; ++i) {
        if (inc_path[i] == ':' && inc_path[i + 1] == ':') {
            sb_append_c(&mapped, '/');
            i++;
        } else {
            sb_append_c(&mapped, inc_path[i]);
        }
    }
    const char *mp = sb_cstr(&mapped);
    const char *ext = ends_with(mp, ".nc") ? "" : ".nc";

    if (strncmp(inc_path, "neo::", 5) == 0) {
        sb_clear(out);
        sb_printf(out, "stdlib/%s%s", mp, ext);
        if (plat_file_exists(sb_cstr(out))) {
            sb_free(&mapped);
            return true;
        }
    }

    StrBuf dir;
    sb_init(&dir);
    dir_of(from_path, &dir);

    sb_clear(out);
    sb_printf(out, "%s/%s%s", sb_cstr(&dir), mp, ext);
    if (plat_file_exists(sb_cstr(out))) {
        sb_free(&dir);
        sb_free(&mapped);
        return true;
    }

    for (size_t i = 0; i < u->inc_dir_count; ++i) {
        sb_clear(out);
        sb_printf(out, "%s/%s%s", u->include_dirs[i], mp, ext);
        if (plat_file_exists(sb_cstr(out))) {
            sb_free(&dir);
            sb_free(&mapped);
            return true;
        }
    }

    sb_clear(out);
    sb_printf(out, "%s%s", mp, ext);
    sb_free(&dir);
    sb_free(&mapped);
    return plat_file_exists(sb_cstr(out));
}

static void normalize_path(const char *path, StrBuf *out)
{
    sb_clear(out);
    const char *segs[64];
    size_t slens[64];
    size_t sc = 0u;
    bool abs = (path[0] == '/');
    const char *p = path;
    while (*p) {
        while (*p == '/' || *p == '\\') p++;
        if (!*p) break;
        const char *st = p;
        while (*p && *p != '/' && *p != '\\') p++;
        size_t n = (size_t)(p - st);
        if (n == 1u && st[0] == '.') continue;
        if (n == 2u && st[0] == '.' && st[1] == '.') {
            if (sc > 0u) sc--;
            continue;
        }
        if (sc < 64u) {
            segs[sc] = st;
            slens[sc] = n;
            sc++;
        }
    }
    if (abs) sb_append_c(out, '/');
    for (size_t i = 0; i < sc; ++i) {
        if (i > 0u) sb_append_c(out, '/');
        sb_append_n(out, segs[i], slens[i]);
    }
    if (out->len == 0u) sb_append_c(out, '.');
}

static bool already_loaded(const LoadedUnit *u, const char *path)
{
    StrBuf np;
    sb_init(&np);
    normalize_path(path, &np);
    const char *ns = sb_cstr(&np);
    bool found = false;
    for (size_t i = 0; i < u->file_count; ++i) {
        if (u->norm_paths && u->norm_paths[i] &&
            strcmp(ns, u->norm_paths[i]) == 0) {
            found = true;
            break;
        }
    }
    sb_free(&np);
    return found;
}

static bool load_recursive(LoadedUnit *u, Arena *arena, InternTable *intern,
                           DiagEngine *diag, StdUsage *usage,
                           const char *path, SourceLoc from_loc,
                           bool has_from);

static void prescan_tok_includes(LoadedUnit *u, Arena *arena,
                                 InternTable *intern, DiagEngine *diag,
                                 StdUsage *usage, const char *canon,
                                 const TokenList *toks)
{
    for (size_t i = 0; i + 1u < toks->count; ++i) {
        if (toks->items[i].kind != TOK_KW_INCLUDE) continue;
        SourceLoc loc = toks->items[i].loc;
        const Token *nt = &toks->items[i + 1u];
        char *inc_path = NULL;
        bool is_angle = false;
        if (nt->kind == TOK_STRING) {
            inc_path = arena_strdup(arena, nt->text, nt->len);
        } else if (nt->kind == TOK_LT) {
            is_angle = true;
            StrBuf sb;
            sb_init(&sb);
            size_t j = i + 2u;
            while (j < toks->count && toks->items[j].kind != TOK_GT &&
                   toks->items[j].kind != TOK_NEWLINE &&
                   toks->items[j].kind != TOK_EOF) {
                const Token *t = &toks->items[j++];
                if (t->text) sb_append_n(&sb, t->text, t->len);
                else if (t->kind == TOK_SLASH) sb_append_c(&sb, '/');
                else if (t->kind == TOK_DOT) sb_append_c(&sb, '.');
                else if (t->kind == TOK_COLON) sb_append_c(&sb, ':');
                else if (t->kind == TOK_MINUS) sb_append_c(&sb, '-');
            }
            inc_path = arena_strdup(arena, sb_cstr(&sb), sb.len);
            sb_free(&sb);
        }
        if (!inc_path) continue;
        if (is_c_include(inc_path)) {
            std_add_ext_include(usage, arena, inc_path, is_angle);
            if (ends_with(inc_path, ".h")) {
                loader_ingest_c_header(u, arena, intern, canon,
                                       inc_path, is_angle);
            }
        } else {
            StrBuf res;
            sb_init(&res);
            if (resolve_nc(u, canon, inc_path, &res)) {
                load_recursive(u, arena, intern, diag, usage,
                               sb_cstr(&res), loc, true);
            }
            sb_free(&res);
        }
    }

    /* Lazy auto-load stdlib/neo modules when referenced without include */
    if (!strstr(canon, "stdlib/neo/")) {
        static const struct {
            const char *sym;
            const char *mod;
        } AUTO_NEO[] = {
            { "arena_new", "stdlib/neo/arena.nc" },
            { "list_new", "stdlib/neo/list.nc" },
            { "time_mono_sec", "stdlib/neo/time.nc" },
            { "time_mono_ms", "stdlib/neo/time.nc" },
            { "time_mono_us", "stdlib/neo/time.nc" },
            { "time_now_unix", "stdlib/neo/time.nc" },
            { "file_open", "stdlib/neo/fs.nc" },
            { "mutex_new", "stdlib/neo/sync.nc" },
            { "thread_spawn", "stdlib/neo/thread.nc" },
        };
        size_t an = sizeof(AUTO_NEO) / sizeof(AUTO_NEO[0]);
        const char *auto_syms[sizeof(AUTO_NEO) / sizeof(AUTO_NEO[0])];
        for (size_t j = 0; j < an; ++j) {
            auto_syms[j] = intern_cstr(intern, AUTO_NEO[j].sym);
        }
        uint32_t auto_mask = 0u;
        SourceLoc none = { 0u, 0u, 0u, 0u };
        for (size_t i = 0; i < toks->count; ++i) {
            if (toks->items[i].kind != TOK_IDENT || !toks->items[i].text) {
                continue;
            }
            const char *id = toks->items[i].text;
            for (size_t j = 0; j < an; ++j) {
                if ((auto_mask & (1u << j)) == 0u && id == auto_syms[j]) {
                    auto_mask |= (1u << j);
                    if (!already_loaded(u, AUTO_NEO[j].mod) &&
                        plat_file_exists(AUTO_NEO[j].mod)) {
                        load_recursive(u, arena, intern, diag, usage,
                                       AUTO_NEO[j].mod, none, false);
                    }
                    break;
                }
            }
        }
    }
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
        const char **np = (const char **)realloc(
            (void *)u->norm_paths, ncap * sizeof(const char *));
        if (!nf || !ns || !np) {
            free(src);
            fprintf(stderr, "neoc: fatal: out of memory in loader\n");
            exit(EXIT_FAILURE);
        }
        u->files = nf;
        u->owned_srcs = ns;
        u->norm_paths = np;
        u->file_cap = ncap;
    }

    StrBuf nbuf;
    sb_init(&nbuf);
    normalize_path(path, &nbuf);
    const char *norm = arena_strdup(arena, sb_cstr(&nbuf), nbuf.len);
    sb_free(&nbuf);

    size_t slot = u->file_count++;
    memset(&u->files[slot], 0, sizeof(AstFile));
    u->files[slot].file_id = fid;
    u->files[slot].path = canon;
    u->owned_srcs[slot] = src;
    u->norm_paths[slot] = norm;

    TokenList toks;
    if (!lex_file(arena, intern, diag, fid, src, len, &toks)) {
        lex_free_tokens(&toks);
        return false;
    }
    prescan_tok_includes(u, arena, intern, diag, usage, canon, &toks);
    bool parsed = parse_file_with_types(arena, intern, diag, fid, canon, &toks,
                                        u->known_types, u->known_type_count,
                                        &u->files[slot]);
    lex_free_tokens(&toks);
    if (!parsed) {
        return false;
    }

    AstFile *af = &u->files[slot];
    for (size_t i = 0; i < af->decl_count; ++i) {
        AstDecl *d = af->decls[i];
        if ((d->kind == DK_STRUCT || d->kind == DK_UNION ||
             d->kind == DK_TAGGED_UNION || d->kind == DK_ENUM ||
             d->kind == DK_ERROR || d->kind == DK_TYPEDEF) && d->name) {
            loader_add_known_type(u, arena, intern, d->name);
        }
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
        if (!already_loaded(u, sb_cstr(&res))) {
            bool ok = load_recursive(u, arena, intern, diag, usage,
                                     sb_cstr(&res), d->loc, true);
            sb_free(&res);
            if (!ok) return false;
        } else {
            sb_free(&res);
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
