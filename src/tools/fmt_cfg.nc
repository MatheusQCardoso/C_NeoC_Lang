/* NeoC formatter configuration loader (.ncfmt) */

include "../platform"

enum FmtBraceStyle : u8 {
    FMT_BRACE_KR,
    FMT_BRACE_ALLMAN,
}

struct FmtConfig {
    usize indent_width
    bool use_tabs
    usize max_width
    bool semicolons
    FmtBraceStyle brace_style
    bool final_newline
}

void nc_fmt_config_default(FmtConfig *cfg) {
    cfg->indent_width = 4
    cfg->use_tabs = false
    cfg->max_width = 80
    cfg->semicolons = false
    cfg->brace_style = .FMT_BRACE_KR
    cfg->final_newline = true
}

static void nc_fmt_cfg_trim(const char **p, usize *n) {
    const char *s = *p
    usize len = *n
    while (len > 0 && (*s == ' ' || *s == '\t' || *s == '\r')) {
        s += 1; len -= 1
    }
    while (len > 0 && (s[len - 1] == ' ' || s[len - 1] == '\t' ||
                       s[len - 1] == '\r')) {
        len -= 1
    }
    *p = s
    *n = len
}

static bool nc_fmt_key_eq(const char *k, usize kn, const char *lit) {
    usize ll = strlen(lit)
    return kn == ll && memcmp(k, lit, ll) == 0
}

static bool nc_fmt_parse_bool(const char *v, usize vn, bool *out) {
    if (nc_fmt_key_eq(v, vn, "true") || nc_fmt_key_eq(v, vn, "1")) {
        *out = true
        return true
    }
    if (nc_fmt_key_eq(v, vn, "false") || nc_fmt_key_eq(v, vn, "0")) {
        *out = false
        return true
    }
    return false
}

static bool nc_fmt_parse_uint(const char *v, usize vn, usize *out) {
    if (vn == 0) return false
    usize acc = 0
    for (usize i = 0; i < vn; ++i) {
        if (v[i] < '0' || v[i] > '9') return false
        acc = acc * 10 + (usize)(v[i] - '0')
    }
    *out = acc
    return true
}

bool nc_fmt_config_parse(const char *text, FmtConfig *cfg) {
    const char *p = text
    while (*p != '\0') {
        const char *ls = p
        while (*p != '\0' && *p != '\n') p += 1
        usize ln = (usize)(p - ls)
        if (*p == '\n') p += 1
        nc_fmt_cfg_trim(&ls, &ln)
        if (ln == 0 || ls[0] == '#') continue
        if (ln >= 2 && ls[0] == '/' && ls[1] == '/') continue
        usize eq = 0
        while (eq < ln && ls[eq] != '=') eq += 1
        if (eq >= ln) continue
        const char *kp = ls
        usize kn = eq
        const char *vp = ls + eq + 1
        usize vn = ln - eq - 1
        nc_fmt_cfg_trim(&kp, &kn)
        nc_fmt_cfg_trim(&vp, &vn)
        if (nc_fmt_key_eq(kp, kn, "indent_width")) {
            usize iv = 0
            if (nc_fmt_parse_uint(vp, vn, &iv) && iv >= 1 && iv <= 8) {
                cfg->indent_width = iv
            }
        } else if (nc_fmt_key_eq(kp, kn, "use_tabs")) {
            nc_fmt_parse_bool(vp, vn, &cfg->use_tabs)
        } else if (nc_fmt_key_eq(kp, kn, "max_width")) {
            usize mw = 0
            if (nc_fmt_parse_uint(vp, vn, &mw) && mw >= 40 && mw <= 200) {
                cfg->max_width = mw
            }
        } else if (nc_fmt_key_eq(kp, kn, "semicolons")) {
            nc_fmt_parse_bool(vp, vn, &cfg->semicolons)
        } else if (nc_fmt_key_eq(kp, kn, "final_newline")) {
            nc_fmt_parse_bool(vp, vn, &cfg->final_newline)
        } else if (nc_fmt_key_eq(kp, kn, "brace_style")) {
            if (nc_fmt_key_eq(vp, vn, "allman")) {
                cfg->brace_style = .FMT_BRACE_ALLMAN
            } else if (nc_fmt_key_eq(vp, vn, "kr")) {
                cfg->brace_style = .FMT_BRACE_KR
            }
        }
    }
    return true
}

void nc_fmt_config_load(const char *explicit_path, const char *target_path,
                        FmtConfig *cfg) {
    nc_fmt_config_default(cfg)
    if (explicit_path != nil && explicit_path[0] != '\0') {
        usize len = 0
        char *txt = nc_plat_read_file(explicit_path, &len)
        if (txt != nil) {
            nc_fmt_config_parse(txt, cfg)
            free(txt)
        }
        return
    }
    if (target_path == nil) return
    StrBuf dir
    nc_sb_init(&dir)
    if (nc_plat_is_dir(target_path)) {
        nc_sb_append(&dir, target_path)
    } else {
        const char *s1 = strrchr(target_path, '/')
        const char *s2 = strrchr(target_path, '\\')
        const char *sep = s1
        if (s2 != nil && (s1 == nil || s2 > s1)) sep = s2
        if (sep != nil) {
            nc_sb_append_n(&dir, target_path, (usize)(sep - target_path))
        } else nc_sb_append_c(&dir, '.')
    }
    StrBuf cand
    nc_sb_init(&cand)
    for (i32 step = 0; step < 16; ++step) {
        nc_sb_clear(&cand)
        if (dir.len == 0) nc_sb_append(&cand, ".ncfmt")
        else if (nc_sb_cstr(&dir)[dir.len - 1] == '/') {
            nc_sb_printf(&cand, "%s.ncfmt", nc_sb_cstr(&dir))
        } else {
            nc_sb_printf(&cand, "%s/.ncfmt", nc_sb_cstr(&dir))
        }
        if (nc_plat_file_exists(nc_sb_cstr(&cand))) {
            usize len = 0
            char *txt = nc_plat_read_file(nc_sb_cstr(&cand), &len)
            if (txt != nil) {
                nc_fmt_config_parse(txt, cfg)
                free(txt)
            }
            break
        }
        const char *dc = nc_sb_cstr(&dir)
        if (strcmp(dc, ".") == 0 || strcmp(dc, "/") == 0) break
        const char *s1 = strrchr(dc, '/')
        const char *s2 = strrchr(dc, '\\')
        const char *sep = s1
        if (s2 != nil && (s1 == nil || s2 > s1)) sep = s2
        if (sep == nil) {
            nc_sb_clear(&dir)
            nc_sb_append_c(&dir, '.')
        } else if (sep == dc) {
            dir.len = 1
            if (dir.data != nil) dir.data[1] = '\0'
            else dir.sbo[1] = '\0'
        } else {
            dir.len = (usize)(sep - dc)
            if (dir.data != nil) dir.data[dir.len] = '\0'
            else dir.sbo[dir.len] = '\0'
        }
    }
    nc_sb_free(&cand)
    nc_sb_free(&dir)
}
