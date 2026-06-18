#include "loader/loader.h"
#include "platform.h"

#include <ctype.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static size_t kt_hash(const char *s)
{
    uint64_t h = ((uint64_t)(uintptr_t)s >> 3) * 11400714819323198485ULL;
    return (size_t)(h ^ (h >> 32));
}

static void kt_put(const char **buckets, size_t cap, const char *name)
{
    size_t mask = cap - 1u;
    size_t idx = kt_hash(name) & mask;
    while (buckets[idx] != NULL) {
        if (buckets[idx] == name) return;
        idx = (idx + 1u) & mask;
    }
    buckets[idx] = name;
}

void loader_add_known_type(LoadedUnit *u, Arena *arena, InternTable *intern,
                           const char *name)
{
    (void)arena;
    if (!name || !name[0]) return;
    const char *inm = intern_cstr(intern, name);
    if (u->kt_bcap > 0u) {
        size_t mask = u->kt_bcap - 1u;
        size_t idx = kt_hash(inm) & mask;
        while (u->kt_buckets[idx] != NULL) {
            if (u->kt_buckets[idx] == inm) return;
            idx = (idx + 1u) & mask;
        }
    }
    if (u->known_type_count == u->known_type_cap) {
        size_t nc = u->known_type_cap ? u->known_type_cap * 2u : 32u;
        const char **nt = (const char **)realloc(
            (void *)u->known_types, nc * sizeof(const char *));
        if (!nt) return;
        u->known_types = nt;
        u->known_type_cap = nc;
    }
    u->known_types[u->known_type_count++] = inm;
    if ((u->known_type_count + 1u) * 2u >= u->kt_bcap) {
        size_t nbc = u->kt_bcap ? u->kt_bcap * 2u : 64u;
        const char **nb = (const char **)calloc(nbc, sizeof(const char *));
        if (!nb) return;
        for (size_t i = 0; i < u->known_type_count; ++i) {
            kt_put(nb, nbc, u->known_types[i]);
        }
        free((void *)u->kt_buckets);
        u->kt_buckets = nb;
        u->kt_bcap = nbc;
    } else {
        kt_put(u->kt_buckets, u->kt_bcap, inm);
    }
}

static void dir_prefix(const char *path, StrBuf *out)
{
    const char *s1 = strrchr(path, '/');
    const char *s2 = strrchr(path, '\\');
    const char *sep = (s2 && (!s1 || s2 > s1)) ? s2 : s1;
    if (sep) {
        sb_append_n(out, path, (size_t)(sep - path));
    } else {
        sb_append_c(out, '.');
    }
}

static bool is_ident_ch(unsigned char c)
{
    return isalnum(c) || c == '_';
}

static void scan_c_header_types(LoadedUnit *u, Arena *a, InternTable *intern,
                                const char *src, size_t len)
{
    size_t i = 0u;
    int brace_depth = 0;
    while (i < len) {
        if (src[i] == '/' && i + 1u < len && src[i + 1u] == '/') {
            while (i < len && src[i] != '\n') i++;
            continue;
        }
        if (src[i] == '/' && i + 1u < len && src[i + 1u] == '*') {
            i += 2u;
            while (i + 1u < len && !(src[i] == '*' && src[i + 1u] == '/')) {
                i++;
            }
            if (i + 1u < len) i += 2u;
            continue;
        }
        if (src[i] == '{') { brace_depth++; i++; continue; }
        if (src[i] == '}') {
            if (brace_depth > 0) brace_depth--;
            i++;
            continue;
        }
        if (isalpha((unsigned char)src[i]) || src[i] == '_') {
            size_t st = i;
            while (i < len && is_ident_ch((unsigned char)src[i])) i++;
            size_t wlen = i - st;
            const char *w = src + st;
            if ((wlen == 6u && memcmp(w, "struct", 6) == 0) ||
                (wlen == 5u && memcmp(w, "union", 5) == 0) ||
                (wlen == 4u && memcmp(w, "enum", 4) == 0)) {
                size_t j = i;
                while (j < len && isspace((unsigned char)src[j])) j++;
                if (j < len && (isalpha((unsigned char)src[j]) ||
                                src[j] == '_')) {
                    size_t ns = j;
                    while (j < len && is_ident_ch((unsigned char)src[j])) j++;
                    char *nm = arena_strdup(a, src + ns, j - ns);
                    loader_add_known_type(u, a, intern, nm);
                }
                continue;
            }
            if (wlen == 7u && memcmp(w, "typedef", 7) == 0 &&
                brace_depth == 0) {
                size_t j = i;
                int bd = 0;
                const char *last_p = NULL;
                size_t last_n = 0u;
                while (j < len) {
                    if (src[j] == '{') { bd++; j++; continue; }
                    if (src[j] == '}') {
                        if (bd > 0) bd--;
                        j++;
                        continue;
                    }
                    if (src[j] == ';' && bd == 0) break;
                    if (bd == 0 && (isalpha((unsigned char)src[j]) ||
                                    src[j] == '_')) {
                        size_t ns = j;
                        while (j < len && is_ident_ch((unsigned char)src[j])) {
                            j++;
                        }
                        last_p = src + ns;
                        last_n = j - ns;
                        continue;
                    }
                    j++;
                }
                if (last_p && last_n > 0u) {
                    char *nm = arena_strdup(a, last_p, last_n);
                    loader_add_known_type(u, a, intern, nm);
                }
                i = j;
                continue;
            }
            continue;
        }
        i++;
    }
}

void loader_ingest_c_header(LoadedUnit *u, Arena *arena, InternTable *intern,
                            const char *from_path, const char *inc_path,
                            bool is_angle)
{
    StrBuf resolved;
    sb_init(&resolved);
    if (!is_angle) {
        dir_prefix(from_path, &resolved);
        sb_printf(&resolved, "/%s", inc_path);
        if (!plat_file_exists(sb_cstr(&resolved))) {
            sb_clear(&resolved);
            sb_append(&resolved, inc_path);
        }
    } else {
        sb_append(&resolved, inc_path);
    }

    char *raw = NULL;
    size_t rlen = 0u;
    if (plat_file_exists(sb_cstr(&resolved))) {
        const char *hdr_key = intern_n(intern, sb_cstr(&resolved),
                                       resolved.len);
        for (size_t i = 0; i < u->ingested_count; ++i) {
            if (u->ingested_hdrs[i] == hdr_key) {
                sb_free(&resolved);
                return;
            }
        }
        if (u->ingested_count == u->ingested_cap) {
            size_t nc = u->ingested_cap ? u->ingested_cap * 2u : 16u;
            const char **nh = (const char **)realloc(
                (void *)u->ingested_hdrs, nc * sizeof(const char *));
            if (nh) {
                u->ingested_hdrs = nh;
                u->ingested_cap = nc;
            }
        }
        if (u->ingested_count < u->ingested_cap) {
            u->ingested_hdrs[u->ingested_count++] = hdr_key;
        }
        StrBuf cmd, pre;
        sb_init(&cmd);
        sb_init(&pre);
        sb_printf(&cmd, "cc -E -P \"%s\" 2>/dev/null", sb_cstr(&resolved));
        if (plat_run_capture(sb_cstr(&cmd), &pre) && pre.len > 0u) {
            scan_c_header_types(u, arena, intern, sb_cstr(&pre), pre.len);
        } else {
            raw = plat_read_file(sb_cstr(&resolved), &rlen);
            if (raw) {
                scan_c_header_types(u, arena, intern, raw, rlen);
                free(raw);
            }
        }
        sb_free(&cmd);
        sb_free(&pre);
    }
    sb_free(&resolved);
}
