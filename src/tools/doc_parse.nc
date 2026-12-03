/* NeoC doc comment & @tag metadata parser */

include "../ast/ast"

struct DocParam {
    const char *name
    const char *desc
}

struct DocBlock {
    const char *summary
    DocParam *params
    usize param_count
    const char *returns
    const char **errors
    usize error_count
    const char **notes
    usize note_count
    const char **warnings
    usize warning_count
    const char *deprecated
    const char *since
    const char **sees
    usize see_count
    const char *example
}

void nc_doc_index_lines(Arena *a, const char *src, usize len,
                        usize **offs_out, usize *line_count_out) {
    usize cap = 64
    usize cnt = 0
    usize *offs = (usize *)nc_arena_alloc(a, cap * sizeof(usize))
    offs[cnt] = 0
    cnt += 1
    for (usize i = 0; i < len; ++i) {
        if (src[i] == '\n') {
            if (cnt == cap) {
                usize nc = cap * 2
                usize *no = (usize *)nc_arena_alloc(a, nc * sizeof(usize))
                memcpy(no, offs, cnt * sizeof(usize))
                offs = no
                cap = nc
            }
            offs[cnt] = i + 1
            cnt += 1
        }
    }
    *offs_out = offs
    *line_count_out = cnt
}

static void nc_doc_line_span(const char *src, usize len, const usize *offs,
                             usize line_count, usize idx,
                             const char **ptr, usize *slen) {
    if (idx >= line_count) { *ptr = ""; *slen = 0; return }
    usize s = offs[idx]
    usize e = (idx + 1 < line_count) ? offs[idx + 1] : len
    if (e > s && src[e - 1] == '\n') e -= 1
    if (e > s && src[e - 1] == '\r') e -= 1
    *ptr = src + s
    *slen = e - s
}

static void nc_doc_trim_span(const char **p, usize *n) {
    const char *s = *p
    usize len = *n
    while (len > 0 && (*s == ' ' || *s == '\t')) { s += 1; len -= 1 }
    while (len > 0 && (s[len - 1] == ' ' || s[len - 1] == '\t')) len -= 1
    *p = s
    *n = len
}

static bool nc_doc_strip_prefix(const char *line, usize len, const char *pfx,
                                const char **out_p, usize *out_n) {
    usize i = 0
    while (i < len && (line[i] == ' ' || line[i] == '\t')) i += 1
    usize plen = strlen(pfx)
    if (i + plen > len || memcmp(line + i, pfx, plen) != 0) return false
    usize start = i + plen
    if (start < len && line[start] == ' ') start += 1
    *out_p = line + start
    *out_n = len - start
    return true
}

const char *nc_doc_extract_module(Arena *a, const char *src, usize len,
                                  const usize *offs, usize line_count) {
    StrBuf sb
    nc_sb_init(&sb)
    bool found = false
    for (usize i = 0; i < line_count; ++i) {
        const char *lp = nil
        usize ln = 0
        nc_doc_line_span(src, len, offs, line_count, i, &lp, &ln)
        const char *cp = nil
        usize cn = 0
        if (nc_doc_strip_prefix(lp, ln, "//!", &cp, &cn)) {
            if (found) nc_sb_append_c(&sb, '\n')
            nc_sb_append_n(&sb, cp, cn)
            found = true
            continue
        }
        break
    }
    if (!found && line_count > 0) {
        const char *lp = nil
        usize ln = 0
        nc_doc_line_span(src, len, offs, line_count, 0, &lp, &ln)
        nc_doc_trim_span(&lp, &ln)
        if (ln >= 4 && lp[0] == '/' && lp[1] == '*') {
            usize end = 2
            while (end + 1 < ln && !(lp[end] == '*' && lp[end + 1] == '/')) {
                end += 1
            }
            const char *bp = lp + 2
            usize bn = end - 2
            nc_doc_trim_span(&bp, &bn)
            nc_sb_append_n(&sb, bp, bn)
        }
    }
    if (sb.len == 0) { nc_sb_free(&sb); return nil }
    const char *res = nc_arena_strdup(a, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
    return res
}

static void nc_doc_push_str(Arena *a, const char ***arr, usize *cnt,
                            usize *cap, const char *val) {
    if (*cnt == *cap) {
        usize nc = *cap ? *cap * 2 : 4
        const char **na = (const char **)nc_arena_alloc(
            a, nc * sizeof(const char *))
        if (*cnt > 0) memcpy(na, *arr, *cnt * sizeof(const char *))
        *arr = na
        *cap = nc
    }
    (*arr)[*cnt] = val
    *cnt += 1
}

static void nc_doc_push_param(Arena *a, DocParam **arr, usize *cnt,
                              usize *cap, const char *name, const char *desc) {
    if (*cnt == *cap) {
        usize nc = *cap ? *cap * 2 : 4
        DocParam *na = (DocParam *)nc_arena_alloc(a, nc * sizeof(DocParam))
        if (*cnt > 0) memcpy(na, *arr, *cnt * sizeof(DocParam))
        *arr = na
        *cap = nc
    }
    (*arr)[*cnt] = DocParam{ .name = name, .desc = desc }
    *cnt += 1
}

static bool nc_tag_eq(const char *t, usize tn, const char *lit) {
    usize ll = strlen(lit)
    return tn == ll && memcmp(t, lit, ll) == 0
}

static void nc_doc_flush_example(Arena *a, DocBlock *out, StrBuf *ex_buf,
                                 bool *in_ex) {
    if (!*in_ex) return
    while (ex_buf->len > 0) {
        const char *eb = nc_sb_cstr(ex_buf)
        if (eb[ex_buf->len - 1] != '\n') break
        ex_buf->len -= 1
        if (ex_buf->data != nil) ex_buf->data[ex_buf->len] = '\0'
        else ex_buf->sbo[ex_buf->len] = '\0'
    }
    if (ex_buf->len > 0) {
        out->example = nc_arena_strdup(a, nc_sb_cstr(ex_buf), ex_buf->len)
    }
    nc_sb_clear(ex_buf)
    *in_ex = false
}

bool nc_doc_extract_for_line(Arena *a, const char *src, usize len,
                             const usize *offs, usize line_count,
                             u32 decl_line, DocBlock *out) {
    memset(out, 0, sizeof(DocBlock))
    if (decl_line <= 1 || (usize)(decl_line - 1) > line_count) return false
    usize end_idx = (usize)(decl_line - 2)
    usize start_idx = end_idx + 1
    while (true) {
        const char *lp = nil
        usize ln = 0
        nc_doc_line_span(src, len, offs, line_count, start_idx - 1, &lp, &ln)
        const char *cp = nil
        usize cn = 0
        if (!nc_doc_strip_prefix(lp, ln, "///", &cp, &cn)) break
        start_idx -= 1
        if (start_idx == 0) break
    }
    if (start_idx > end_idx) return false

    StrBuf sum
    StrBuf ex_buf
    nc_sb_init(&sum)
    nc_sb_init(&ex_buf)
    bool in_ex = false
    bool saw_tag = false
    usize pcap = 0; usize ecap = 0; usize ncap = 0
    usize wcap = 0; usize scap = 0

    for (usize i = start_idx; i <= end_idx; ++i) {
        const char *lp = nil
        usize ln = 0
        nc_doc_line_span(src, len, offs, line_count, i, &lp, &ln)
        const char *cp = nil
        usize cn = 0
        if (!nc_doc_strip_prefix(lp, ln, "///", &cp, &cn)) break
        const char *tp = cp
        usize tn = cn
        nc_doc_trim_span(&tp, &tn)
        if (tn > 0 && tp[0] == '@') {
            nc_doc_flush_example(a, out, &ex_buf, &in_ex)
            saw_tag = true
            usize k = 1
            while (k < tn && tp[k] != ' ' && tp[k] != '\t' && tp[k] != ':') {
                k += 1
            }
            const char *tag = tp + 1
            usize tlen = k - 1
            const char *rest = tp + k
            usize rlen = tn - k
            if (rlen > 0 && *rest == ':') { rest += 1; rlen -= 1 }
            nc_doc_trim_span(&rest, &rlen)
            if (nc_tag_eq(tag, tlen, "param") ||
                nc_tag_eq(tag, tlen, "parameter")) {
                usize nm_len = 0
                while (nm_len < rlen && rest[nm_len] != ' ' &&
                       rest[nm_len] != '\t' && rest[nm_len] != '-') {
                    nm_len += 1
                }
                const char *pname = nc_arena_strdup(a, rest, nm_len)
                const char *dp = rest + nm_len
                usize dn = rlen - nm_len
                nc_doc_trim_span(&dp, &dn)
                if (dn > 0 && *dp == '-') { dp += 1; dn -= 1 }
                nc_doc_trim_span(&dp, &dn)
                const char *pdesc = nc_arena_strdup(a, dp, dn)
                nc_doc_push_param(a, &out->params, &out->param_count, &pcap,
                                  pname, pdesc)
            } else if (nc_tag_eq(tag, tlen, "return") ||
                       nc_tag_eq(tag, tlen, "returns")) {
                out->returns = nc_arena_strdup(a, rest, rlen)
            } else if (nc_tag_eq(tag, tlen, "error") ||
                       nc_tag_eq(tag, tlen, "errors")) {
                nc_doc_push_str(a, &out->errors, &out->error_count, &ecap,
                                nc_arena_strdup(a, rest, rlen))
            } else if (nc_tag_eq(tag, tlen, "note")) {
                nc_doc_push_str(a, &out->notes, &out->note_count, &ncap,
                                nc_arena_strdup(a, rest, rlen))
            } else if (nc_tag_eq(tag, tlen, "warning")) {
                nc_doc_push_str(a, &out->warnings, &out->warning_count, &wcap,
                                nc_arena_strdup(a, rest, rlen))
            } else if (nc_tag_eq(tag, tlen, "deprecated")) {
                if (rlen > 0) {
                    out->deprecated = nc_arena_strdup(a, rest, rlen)
                } else {
                    out->deprecated = "Deprecated."
                }
            } else if (nc_tag_eq(tag, tlen, "since")) {
                out->since = nc_arena_strdup(a, rest, rlen)
            } else if (nc_tag_eq(tag, tlen, "see")) {
                nc_doc_push_str(a, &out->sees, &out->see_count, &scap,
                                nc_arena_strdup(a, rest, rlen))
            } else if (nc_tag_eq(tag, tlen, "example")) {
                in_ex = true
                if (rlen > 0) {
                    nc_sb_append_n(&ex_buf, rest, rlen)
                    nc_sb_append_c(&ex_buf, '\n')
                }
            }
            continue
        }
        if (in_ex) {
            nc_sb_append_n(&ex_buf, cp, cn)
            nc_sb_append_c(&ex_buf, '\n')
        } else if (!saw_tag) {
            if (tn == 0) {
                if (sum.len > 0) nc_sb_append(&sum, "\n\n")
            } else {
                const char *sp = nc_sb_cstr(&sum)
                if (sum.len > 0 && sp[sum.len - 1] != '\n') {
                    nc_sb_append_c(&sum, ' ')
                }
                nc_sb_append_n(&sum, tp, tn)
            }
        }
    }
    nc_doc_flush_example(a, out, &ex_buf, &in_ex)
    if (sum.len > 0) {
        out->summary = nc_arena_strdup(a, nc_sb_cstr(&sum), sum.len)
    }
    nc_sb_free(&sum)
    nc_sb_free(&ex_buf)
    return true
}
