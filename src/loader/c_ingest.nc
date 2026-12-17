/* NeoC self-hosted external C header ingestion */

include "../platform"
include "../std_map/std_map"

struct VirtualFile {
    const char *norm_path
    const char *src
    usize len
}

struct LoadedUnit {
    AstFile *files
    usize file_count
    usize file_cap
    char **owned_srcs
    char **norm_paths
    usize src_cap
    VirtualFile *vfiles
    usize vfile_count
    usize vfile_cap
    const char **include_dirs
    usize inc_dir_count
    const char **known_types
    usize known_type_count
    usize known_type_cap
    const char **kt_buckets
    usize kt_cap
    const char **ingested_hdrs
    usize ingested_hdr_count
    usize ingested_hdr_cap
}

static usize nc_kt_hash(const char *p) {
    u64 h = (u64)(usize)p
    return (usize)((h ^ (h >> 16)) * 11400714819323198485ULL >> 32)
}

static bool nc_kt_grow(LoadedUnit *u) {
    usize ncap = u->kt_cap ? u->kt_cap * 2 : 64
    const char **nb = (const char **)calloc(ncap, sizeof(const char *))
    if (nb == nil) return false
    usize mask = ncap - 1
    for (usize i = 0; i < u->kt_cap; ++i) {
        const char *cur = u->kt_buckets[i]
        if (cur == nil) continue
        usize idx = nc_kt_hash(cur) & mask
        while (nb[idx] != nil) idx = (idx + 1) & mask
        nb[idx] = cur
    }
    free((void *)u->kt_buckets)
    u->kt_buckets = nb
    u->kt_cap = ncap
    return true
}

void nc_loader_add_known_type(LoadedUnit *u, Arena *_,
                              InternTable *intern, const char *name) {
    if (name == nil || name[0] == '\0') return
    const char *inm = nc_intern_cstr(intern, name)
    if ((u->known_type_count + 1) * 2 >= u->kt_cap) {
        if (!nc_kt_grow(u)) return
    }
    usize mask = u->kt_cap - 1
    usize idx = nc_kt_hash(inm) & mask
    while (u->kt_buckets[idx] != nil) {
        if (u->kt_buckets[idx] == inm) return
        idx = (idx + 1) & mask
    }
    u->kt_buckets[idx] = inm
    if (u->known_type_count == u->known_type_cap) {
        usize nc = u->known_type_cap ? u->known_type_cap * 2 : 32
        const char **nt = (const char **)realloc(
            (void *)u->known_types, nc * sizeof(const char *))
        if (nt == nil) return
        u->known_types = nt
        u->known_type_cap = nc
    }
    u->known_types[u->known_type_count] = inm
    u->known_type_count += 1
}

static void nc_dir_prefix(const char *path, StrBuf *out) {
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

static bool nc_is_ident_ch(u8 c) {
    return isalnum((i32)c) != 0 || c == '_'
}

static void nc_scan_c_header_types(LoadedUnit *u, Arena *a,
                                   InternTable *intern,
                                   const char *src, usize len) {
    usize i = 0
    i32 brace_depth = 0
    while (i < len) {
        if (src[i] == '/' && i + 1 < len && src[i + 1] == '/') {
            while (i < len && src[i] != '\n') i += 1
            continue
        }
        if (src[i] == '/' && i + 1 < len && src[i + 1] == '*') {
            i += 2
            while (i + 1 < len && !(src[i] == '*' && src[i + 1] == '/')) {
                i += 1
            }
            if (i + 1 < len) i += 2
            continue
        }
        if (src[i] == '{') { brace_depth += 1; i += 1; continue }
        if (src[i] == '}') {
            if (brace_depth > 0) brace_depth -= 1
            i += 1
            continue
        }
        if (isalpha((i32)(u8)src[i]) != 0 || src[i] == '_') {
            usize st = i
            while (i < len && nc_is_ident_ch((u8)src[i])) i += 1
            usize wlen = i - st
            const char *w = src + st
            if ((wlen == 6 && memcmp(w, "struct", 6) == 0) ||
                (wlen == 5 && memcmp(w, "union", 5) == 0) ||
                (wlen == 4 && memcmp(w, "enum", 4) == 0)) {
                usize j = i
                while (j < len && isspace((i32)(u8)src[j]) != 0) j += 1
                if (j < len && (isalpha((i32)(u8)src[j]) != 0 ||
                                src[j] == '_')) {
                    usize ns = j
                    while (j < len && nc_is_ident_ch((u8)src[j])) j += 1
                    char *nm = nc_arena_strdup(a, src + ns, j - ns)
                    nc_loader_add_known_type(u, a, intern, nm)
                }
                continue
            }
            if (wlen == 7 && memcmp(w, "typedef", 7) == 0 &&
                brace_depth == 0) {
                usize j = i
                i32 bd = 0
                const char *last_p = nil
                usize last_n = 0
                while (j < len) {
                    if (src[j] == '{') { bd += 1; j += 1; continue }
                    if (src[j] == '}') {
                        if (bd > 0) bd -= 1
                        j += 1
                        continue
                    }
                    if (src[j] == ';' && bd == 0) break
                    if (bd == 0 && (isalpha((i32)(u8)src[j]) != 0 ||
                                    src[j] == '_')) {
                        usize ns = j
                        while (j < len && nc_is_ident_ch((u8)src[j])) j += 1
                        last_p = src + ns
                        last_n = j - ns
                        continue
                    }
                    j += 1
                }
                if (last_p != nil && last_n > 0) {
                    char *nm = nc_arena_strdup(a, last_p, last_n)
                    nc_loader_add_known_type(u, a, intern, nm)
                }
                i = j
                continue
            }
            continue
        }
        i += 1
    }
}

void nc_loader_ingest_c_header(LoadedUnit *u, Arena *arena,
                               InternTable *intern, const char *from_path,
                               const char *inc_path, bool is_angle) {
    StrBuf resolved
    nc_sb_init(&resolved)
    if (!is_angle) {
        nc_dir_prefix(from_path, &resolved)
        nc_sb_printf(&resolved, "/%s", inc_path)
        if (!nc_plat_file_exists(nc_sb_cstr(&resolved))) {
            nc_sb_clear(&resolved)
            nc_sb_append(&resolved, inc_path)
        }
    } else {
        nc_sb_append(&resolved, inc_path)
    }

    if (nc_plat_file_exists(nc_sb_cstr(&resolved))) {
        const char *key = nc_intern_n(intern, nc_sb_cstr(&resolved),
                                      resolved.len)
        for (usize i = 0; i < u->ingested_hdr_count; ++i) {
            if (u->ingested_hdrs[i] == key) {
                nc_sb_free(&resolved)
                return
            }
        }
        if (u->ingested_hdr_count == u->ingested_hdr_cap) {
            usize nc = u->ingested_hdr_cap ? u->ingested_hdr_cap * 2 : 16
            const char **nh = (const char **)realloc(
                (void *)u->ingested_hdrs, nc * sizeof(const char *))
            if (nh != nil) {
                u->ingested_hdrs = nh
                u->ingested_hdr_cap = nc
            }
        }
        if (u->ingested_hdr_count < u->ingested_hdr_cap) {
            u->ingested_hdrs[u->ingested_hdr_count] = key
            u->ingested_hdr_count += 1
        }
        StrBuf cmd
        StrBuf pre
        nc_sb_init(&cmd)
        nc_sb_init(&pre)
        nc_sb_printf(&cmd, "cc -E -P \"%s\" 2>/dev/null",
                     nc_sb_cstr(&resolved))
        if (nc_plat_run_capture(nc_sb_cstr(&cmd), &pre) && pre.len > 0) {
            nc_scan_c_header_types(u, arena, intern,
                                   nc_sb_cstr(&pre), pre.len)
        } else {
            usize rlen = 0
            char *raw = nc_plat_read_file(nc_sb_cstr(&resolved), &rlen)
            if (raw != nil) {
                nc_scan_c_header_types(u, arena, intern, raw, rlen)
                free(raw)
            }
        }
        nc_sb_free(&cmd)
        nc_sb_free(&pre)
    }
    nc_sb_free(&resolved)
}
