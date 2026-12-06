/* NeoC canonical source code formatter (neoc fmt) */

include "fmt_cfg"
include "fmt_lex"

static void ft_emit_indent(StrBuf *out, const FmtConfig *cfg, i32 level) {
    if (level <= 0) return
    if (cfg->use_tabs) {
        for (i32 i = 0; i < level; ++i) nc_sb_append_c(out, '\t')
    } else {
        usize total = (usize)level * cfg->indent_width
        for (usize i = 0; i < total; ++i) nc_sb_append_c(out, ' ')
    }
}

bool nc_fmt_source(const char *src, usize len, const FmtConfig *cfg,
                   StrBuf *out) {
    nc_sb_clear(out)
    FmtTok *toks = nil
    usize tcnt = 0
    usize tcap = 0
    i32 brace_depth = 0
    i32 paren_depth = 0
    bool in_blk_comment = false
    bool in_triple = false
    bool prev_blank = false
    bool first_line = true
    i32 sw_depths[32]
    i32 sw_top = -1
    bool pending_sw = false
    usize pos = 0

    while (pos < len) {
        usize ls = pos
        while (pos < len && src[pos] != '\n' && src[pos] != '\r') pos += 1
        usize llen = pos - ls
        if (pos < len) {
            if (src[pos] == '\r' && pos + 1 < len && src[pos + 1] == '\n') {
                pos += 2
            } else {
                pos += 1
            }
        }
        const char *line = src + ls
        if (first_line && llen >= 2 && line[0] == '#' && line[1] == '!') {
            nc_sb_append_n(out, line, llen)
            nc_sb_append_c(out, '\n')
            first_line = false
            prev_blank = false
            continue
        }
        first_line = false
        if (in_blk_comment || in_triple) {
            nc_sb_append_n(out, line, llen)
            nc_sb_append_c(out, '\n')
            for (usize i = 0; i < llen; ++i) {
                if (in_blk_comment && i + 1 < llen &&
                    line[i] == '*' && line[i + 1] == '/') {
                    in_blk_comment = false; i += 1
                } else if (in_triple && i + 2 < llen &&
                           line[i] == '"' && line[i + 1] == '"' &&
                           line[i + 2] == '"') {
                    in_triple = false; i += 2
                }
            }
            prev_blank = false
            continue
        }
        usize ns = 0
        while (ns < llen && (line[ns] == ' ' || line[ns] == '\t')) ns += 1
        if (ns == llen) {
            if (!prev_blank && out->len > 0) nc_sb_append_c(out, '\n')
            prev_blank = true
            continue
        }
        if (line[ns] == '#') {
            usize end = llen
            while (end > ns && (line[end - 1] == ' ' ||
                                line[end - 1] == '\t')) end -= 1
            nc_sb_append_n(out, line + ns, end - ns)
            nc_sb_append_c(out, '\n')
            prev_blank = false
            continue
        }
        ft_lex_line(line + ns, llen - ns, &toks, &tcnt, &tcap)
        if (tcnt == 0) continue

        for (usize i = 0; i < tcnt; ++i) {
            if (toks[i].k == .FT_COMMENT && toks[i].n >= 2 &&
                toks[i].p[0] == '/' && toks[i].p[1] == '*' &&
                (toks[i].n < 4 || toks[i].p[toks[i].n - 2] != '*' ||
                 toks[i].p[toks[i].n - 1] != '/')) {
                in_blk_comment = true
            }
        }
        usize triple_hits = 0
        for (usize i = 0; i + 2 < llen; ++i) {
            if (line[i] == '"' && line[i + 1] == '"' && line[i + 2] == '"') {
                triple_hits += 1; i += 2
            }
        }
        if ((triple_hits & 1) != 0) in_triple = true

        usize code_cnt = tcnt
        while (code_cnt > 0 && toks[code_cnt - 1].k == .FT_COMMENT) {
            code_cnt -= 1
        }
        if (!cfg->semicolons && ft_should_strip_semi(toks, code_cnt)) {
            for (usize i = code_cnt - 1; i + 1 < tcnt; ++i) {
                toks[i] = toks[i + 1]
            }
            code_cnt -= 1
            tcnt -= 1
        }

        i32 lead_close = 0
        for (usize i = 0; i < code_cnt; ++i) {
            if (ft_eq(&toks[i], "}")) lead_close += 1
            else break
        }
        bool is_case = (code_cnt > 0 &&
                        (ft_eq(&toks[0], "case") ||
                         ft_eq(&toks[0], "default")))
        bool in_sw = (sw_top >= 0 && brace_depth == sw_depths[sw_top])
        i32 ind = brace_depth - lead_close
        if (paren_depth > 0 && !is_case) ind += 1
        if (in_sw && !is_case && lead_close == 0) ind += 1
        if (ind < 0) ind = 0

        bool is_inc = (code_cnt > 0 && ft_eq(&toks[0], "include"))
        bool split_brace = false
        if (cfg->brace_style == .FMT_BRACE_ALLMAN && code_cnt >= 2 &&
            ft_eq(&toks[code_cnt - 1], "{")) {
            bool is_lit = false
            for (usize i = 0; i + 1 < code_cnt; ++i) {
                if (ft_eq(&toks[i], "=") || ft_eq(&toks[i], "=>") ||
                    ft_eq(&toks[i], "return")) {
                    is_lit = true; break
                }
            }
            if (!is_lit && !ft_eq(&toks[code_cnt - 2], "{")) {
                split_brace = true
            }
        }
        bool fold_kr = (cfg->brace_style == .FMT_BRACE_KR && code_cnt == 1 &&
                        tcnt == 1 && ft_eq(&toks[0], "{") && out->len > 0 &&
                        !prev_blank)
        if (fold_kr) {
            const char *oc = nc_sb_cstr(out)
            if (out->len >= 2 && oc[out->len - 1] == '\n') {
                char prev_c = oc[out->len - 2]
                if (prev_c == ')' || prev_c == 'e' || prev_c == 'o' ||
                    (prev_c >= 'a' && prev_c <= 'z') ||
                    (prev_c >= 'A' && prev_c <= 'Z')) {
                    out->len -= 1
                    if (out->data != nil) out->data[out->len] = '\0'
                    else out->sbo[out->len] = '\0'
                    nc_sb_append(out, " {\n")
                    brace_depth += 1
                    if (pending_sw && sw_top < 31) {
                        sw_top += 1; sw_depths[sw_top] = brace_depth
                        pending_sw = false
                    }
                    prev_blank = false
                    continue
                }
            }
        }

        if (split_brace) {
            ft_emit_indent(out, cfg, ind)
            ft_emit_toks(out, toks, 0, code_cnt - 1, is_inc)
            nc_sb_append_c(out, '\n')
            ft_emit_indent(out, cfg, ind)
            ft_emit_toks(out, toks, code_cnt - 1, tcnt, false)
            nc_sb_append_c(out, '\n')
        } else {
            ft_emit_indent(out, cfg, ind)
            ft_emit_toks(out, toks, 0, tcnt, is_inc)
            nc_sb_append_c(out, '\n')
        }
        prev_blank = false

        for (usize i = 0; i < code_cnt; ++i) {
            if (ft_eq(&toks[i], "switch")) pending_sw = true
            else if (ft_eq(&toks[i], "{")) {
                brace_depth += 1
                if (pending_sw && sw_top < 31) {
                    sw_top += 1; sw_depths[sw_top] = brace_depth
                    pending_sw = false
                }
            } else if (ft_eq(&toks[i], "}")) {
                if (sw_top >= 0 && brace_depth == sw_depths[sw_top]) {
                    sw_top -= 1
                }
                if (brace_depth > 0) brace_depth -= 1
            } else if (ft_eq(&toks[i], "(") || ft_eq(&toks[i], "[")) {
                paren_depth += 1
            } else if (ft_eq(&toks[i], ")") || ft_eq(&toks[i], "]")) {
                if (paren_depth > 0) paren_depth -= 1
            }
        }
    }
    free(toks)
    if (!cfg->final_newline && out->len > 0 &&
        nc_sb_cstr(out)[out->len - 1] == '\n') {
        out->len -= 1
        if (out->data != nil) out->data[out->len] = '\0'
        else out->sbo[out->len] = '\0'
    }
    return true
}

static i32 nc_fmt_one(const char *path, const CliOptions *opts,
                      const FmtConfig *cfg, bool *any_diff) {
    usize len = 0
    char *src = nc_plat_read_file(path, &len)
    if (src == nil) {
        fprintf(stderr, "neoc fmt: error: cannot read '%s'\n", path)
        return 1
    }
    StrBuf out
    nc_sb_init(&out)
    bool ok = nc_fmt_source(src, len, cfg, &out)
    bool changed = (out.len != len || memcmp(src, nc_sb_cstr(&out), len) != 0)
    free(src)
    if (!ok) { nc_sb_free(&out); return 1 }
    if (opts->fmt_stdout) {
        fwrite(nc_sb_cstr(&out), 1, out.len, stdout)
        nc_sb_free(&out)
        return 0
    }
    if (opts->fmt_check) {
        if (changed) {
            printf("%s\n", path)
            *any_diff = true
        }
        nc_sb_free(&out)
        return 0
    }
    if (changed && !nc_plat_write_file(path, nc_sb_cstr(&out), out.len)) {
        fprintf(stderr, "neoc fmt: error: cannot write '%s'\n", path)
        nc_sb_free(&out)
        return 1
    }
    nc_sb_free(&out)
    return 0
}

i32 nc_driver_fmt(const CliOptions *opts) {
    FmtConfig cfg
    nc_fmt_config_load(opts->fmt_config, opts->input_path, &cfg)
    bool any_diff = false
    if (!nc_plat_is_dir(opts->input_path)) {
        i32 rc = nc_fmt_one(opts->input_path, opts, &cfg, &any_diff)
        if (rc != 0) return rc
        return (opts->fmt_check && any_diff) ? 1 : 0
    }
    PlatFileList files
    if (!nc_plat_find_nc_files(opts->input_path, &files)) {
        fprintf(stderr, "neoc fmt: error: cannot scan '%s'\n",
                opts->input_path)
        return 1
    }
    i32 rc = 0
    for (usize i = 0; i < files.count; ++i) {
        if (nc_fmt_one(files.items[i], opts, &cfg, &any_diff) != 0) rc = 1
    }
    nc_plat_file_list_free(&files)
    if (rc != 0) return rc
    return (opts->fmt_check && any_diff) ? 1 : 0
}

test "nc fmt canonical idempotent and config" {
    const char *messy = (
        "#include <stdio.h>\n"
        "include <neo::list>\n"
        "i32 main( ){\n"
        "i32 x=1+2;\n"
        "for(;;){break;}\n"
        "if(x==3){\n"
        "println(\"x=$" "{x}\");\n"
        "}\n"
        "return 0;\n"
        "}\n"
    )
    FmtConfig cfg
    nc_fmt_config_default(&cfg)
    StrBuf f1
    StrBuf f2
    nc_sb_init(&f1)
    nc_sb_init(&f2)
    assert(nc_fmt_source(messy, strlen(messy), &cfg, &f1))
    assert(nc_fmt_source(nc_sb_cstr(&f1), f1.len, &cfg, &f2))
    assert(f1.len == f2.len &&
           memcmp(nc_sb_cstr(&f1), nc_sb_cstr(&f2), f1.len) == 0)
    const char *out = nc_sb_cstr(&f1)
    assert(strstr(out, "#include <stdio.h>\n") != nil)
    assert(strstr(out, "include <neo::list>\n") != nil)
    assert(strstr(out, "    i32 x = 1 + 2\n") != nil)
    assert(strstr(out, "    for (;;) { break; }\n") != nil)
    assert(strstr(out, "    if (x == 3) {\n") != nil)
    assert(strstr(out, "        println(\"x=$" "{x}\")\n") != nil)

    FmtConfig acfg
    nc_fmt_config_default(&acfg)
    nc_fmt_config_parse("indent_width = 2\nbrace_style = allman\n"
                        "semicolons = true\n", &acfg)
    nc_fmt_source(messy, strlen(messy), &acfg, &f1)
    assert(strstr(nc_sb_cstr(&f1), "i32 main()\n{\n") != nil)
    assert(strstr(nc_sb_cstr(&f1), "  i32 x = 1 + 2;\n") != nil)
    nc_sb_free(&f1)
    nc_sb_free(&f2)
}
