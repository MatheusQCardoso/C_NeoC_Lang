/* Tokenizing and spacing rules for the NeoC formatter (neoc fmt) */

include "../cli"

enum FmtTokKind : u8 {
    FT_WORD = 0,
    FT_LIT,
    FT_COMMENT,
    FT_OP,
}

struct FmtTok {
    const char *p
    usize n
    FmtTokKind k
}

static bool ft_is_ident_start(char c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

static bool ft_is_ident_char(char c) {
    return ft_is_ident_start(c) || (c >= '0' && c <= '9')
}

bool ft_eq(const FmtTok *t, const char *s) {
    usize sl = strlen(s)
    return t->n == sl && memcmp(t->p, s, sl) == 0
}

static bool ft_is_ctrl_kw(const FmtTok *t) {
    return ft_eq(t, "if") || ft_eq(t, "else") || ft_eq(t, "for") ||
           ft_eq(t, "while") || ft_eq(t, "switch") || ft_eq(t, "guard") ||
           ft_eq(t, "catch") || ft_eq(t, "return") || ft_eq(t, "defer")
}

static bool ft_is_bin_op(const FmtTok *t) {
    if (t->k != .FT_OP) return false
    return ft_eq(t, "=") || ft_eq(t, "==") || ft_eq(t, "!=") ||
           ft_eq(t, "<=") || ft_eq(t, ">=") || ft_eq(t, "+=") ||
           ft_eq(t, "-=") || ft_eq(t, "*=") || ft_eq(t, "/=") ||
           ft_eq(t, "%=") || ft_eq(t, "&=") || ft_eq(t, "|=") ||
           ft_eq(t, "^=") || ft_eq(t, "<<=") || ft_eq(t, ">>=") ||
           ft_eq(t, "&&") || ft_eq(t, "||") || ft_eq(t, "=>") ||
           ft_eq(t, "??") || ft_eq(t, "+%") || ft_eq(t, "-%") ||
           ft_eq(t, "*%") || ft_eq(t, "+|") || ft_eq(t, "-|") ||
           ft_eq(t, "*|") || ft_eq(t, "<<") || ft_eq(t, ">>") ||
           ft_eq(t, "/") || ft_eq(t, "%") || ft_eq(t, "^") ||
           ft_eq(t, "|") || ft_eq(t, "+") || ft_eq(t, "-")
}

static bool ft_is_unary_kw(const FmtTok *t) {
    return t->k == .FT_WORD &&
           (ft_eq(t, "return") || ft_eq(t, "fail") ||
            ft_eq(t, "defer") || ft_eq(t, "else") ||
            ft_eq(t, "case") || ft_eq(t, "in"))
}

static bool ft_is_unary_prev(const FmtTok *prev) {
    if (prev == nil) return true
    if (ft_is_unary_kw(prev)) return true
    if (prev->k != .FT_OP) return false
    return ft_eq(prev, "(") || ft_eq(prev, "[") || ft_eq(prev, "{") ||
           ft_eq(prev, ",") || ft_eq(prev, ";") || ft_eq(prev, ":") ||
           ft_eq(prev, "?") || ft_is_bin_op(prev) || ft_eq(prev, "!") ||
           ft_eq(prev, "~") || ft_eq(prev, "<") || ft_eq(prev, ">") ||
           ft_eq(prev, "*") || ft_eq(prev, "&")
}

static void ft_push(FmtTok **arr, usize *cnt, usize *cap, FmtTok tok) {
    if (*cnt == *cap) {
        usize nc = *cap ? *cap * 2 : 32
        FmtTok *na = (FmtTok *)realloc(*arr, nc * sizeof(FmtTok))
        if (na == nil) return
        *arr = na
        *cap = nc
    }
    (*arr)[*cnt] = tok
    *cnt += 1
}

void ft_lex_line(const char *s, usize len, FmtTok **out, usize *cnt,
                 usize *cap) {
    *cnt = 0
    usize i = 0
    while (i < len) {
        char c = s[i]
        if (c == ' ' || c == '\t' || c == '\r') { i += 1; continue }
        if (c == '/' && i + 1 < len && s[i + 1] == '/') {
            usize end = len
            while (end > i && (s[end - 1] == ' ' || s[end - 1] == '\t' ||
                               s[end - 1] == '\r')) end -= 1
            ft_push(out, cnt, cap,
                    FmtTok{ .p = s + i, .n = end - i, .k = .FT_COMMENT })
            break
        }
        if (c == '/' && i + 1 < len && s[i + 1] == '*') {
            usize j = i + 2
            while (j + 1 < len && !(s[j] == '*' && s[j + 1] == '/')) j += 1
            if (j + 1 < len) j += 2
            else j = len
            ft_push(out, cnt, cap,
                    FmtTok{ .p = s + i, .n = j - i, .k = .FT_COMMENT })
            i = j
            continue
        }
        if ((c == 'r' || c == 'L') && i + 1 < len &&
            (s[i + 1] == '"' || (c == 'L' && s[i + 1] == '\''))) {
            char q = s[i + 1]
            bool raw = (c == 'r')
            usize j = i + 2
            while (j < len) {
                if (!raw && s[j] == '\\' && j + 1 < len) { j += 2; continue }
                if (s[j] == q) { j += 1; break }
                j += 1
            }
            ft_push(out, cnt, cap,
                    FmtTok{ .p = s + i, .n = j - i, .k = .FT_LIT })
            i = j
            continue
        }
        if (c == '"' || c == '\'') {
            char q = c
            usize j = i + 1
            i32 interp = 0
            while (j < len) {
                if (s[j] == '\\' && j + 1 < len) { j += 2; continue }
                if (q == '"' && s[j] == '$' && j + 1 < len &&
                    s[j + 1] == '{') {
                    interp += 1; j += 2; continue
                }
                if (interp > 0) {
                    if (s[j] == '{') interp += 1
                    else if (s[j] == '}') interp -= 1
                    j += 1
                    continue
                }
                if (s[j] == q) { j += 1; break }
                j += 1
            }
            ft_push(out, cnt, cap,
                    FmtTok{ .p = s + i, .n = j - i, .k = .FT_LIT })
            i = j
            continue
        }
        if (ft_is_ident_start(c) || (c >= '0' && c <= '9')) {
            usize j = i + 1
            while (j < len && (ft_is_ident_char(s[j]) ||
                               ((c >= '0' && c <= '9') && s[j] == '.' &&
                                j + 1 < len && s[j + 1] != '.'))) {
                j += 1
            }
            ft_push(out, cnt, cap,
                    FmtTok{ .p = s + i, .n = j - i, .k = .FT_WORD })
            i = j
            continue
        }
        usize opl = 1
        if (i + 2 < len) {
            const char *t3 = s + i
            if (memcmp(t3, "...", 3) == 0 || memcmp(t3, "..<", 3) == 0 ||
                memcmp(t3, "<<=", 3) == 0 || memcmp(t3, ">>=", 3) == 0) {
                opl = 3
            }
        }
        if (opl == 1 && i + 1 < len) {
            const char *t2 = s + i
            if (memcmp(t2, "==", 2) == 0 || memcmp(t2, "!=", 2) == 0 ||
                memcmp(t2, "<=", 2) == 0 || memcmp(t2, ">=", 2) == 0 ||
                memcmp(t2, "&&", 2) == 0 || memcmp(t2, "||", 2) == 0 ||
                memcmp(t2, "=>", 2) == 0 || memcmp(t2, "->", 2) == 0 ||
                memcmp(t2, "??", 2) == 0 || memcmp(t2, "::", 2) == 0 ||
                memcmp(t2, "<<", 2) == 0 || memcmp(t2, ">>", 2) == 0 ||
                memcmp(t2, "++", 2) == 0 || memcmp(t2, "--", 2) == 0 ||
                memcmp(t2, "+=", 2) == 0 || memcmp(t2, "-=", 2) == 0 ||
                memcmp(t2, "*=", 2) == 0 || memcmp(t2, "/=", 2) == 0 ||
                memcmp(t2, "%=", 2) == 0 || memcmp(t2, "&=", 2) == 0 ||
                memcmp(t2, "|=", 2) == 0 || memcmp(t2, "^=", 2) == 0 ||
                memcmp(t2, "+%", 2) == 0 || memcmp(t2, "-%", 2) == 0 ||
                memcmp(t2, "*%", 2) == 0 || memcmp(t2, "+|", 2) == 0 ||
                memcmp(t2, "-|", 2) == 0 || memcmp(t2, "*|", 2) == 0) {
                opl = 2
            }
        }
        ft_push(out, cnt, cap,
                FmtTok{ .p = s + i, .n = opl, .k = .FT_OP })
        i += opl
    }
}

static bool ft_is_generic_lt(const FmtTok *toks, usize cnt, usize idx) {
    if (idx == 0) return false
    const FmtTok *prev = &toks[idx - 1]
    if (prev->k != .FT_WORD && !ft_eq(prev, ">")) return false
    if (ft_eq(prev, "if") || ft_eq(prev, "while") || ft_eq(prev, "for") ||
        ft_eq(prev, "return") || ft_eq(prev, "guard") ||
        ft_eq(prev, "include")) return false
    i32 dep = 1
    for (usize j = idx + 1; j < cnt; ++j) {
        if (ft_eq(&toks[j], ";") || ft_eq(&toks[j], "&&") ||
            ft_eq(&toks[j], "||") || ft_eq(&toks[j], "{") ||
            ft_eq(&toks[j], "}") || toks[j].k == .FT_COMMENT) return false
        if (ft_eq(&toks[j], "<")) dep += 1
        else if (ft_eq(&toks[j], ">")) {
            dep -= 1
            if (dep == 0) return true
        }
    }
    return false
}

static i32 ft_match_generic_open(const FmtTok *toks, usize gt_idx) {
    if (gt_idx == 0 || !ft_eq(&toks[gt_idx], ">")) return -1
    i32 dep = 1
    for (i32 j = (i32)gt_idx - 1; j >= 0; --j) {
        if (ft_eq(&toks[j], ">")) dep += 1
        else if (ft_eq(&toks[j], "<")) {
            dep -= 1
            if (dep == 0) return j
        } else if (ft_eq(&toks[j], ";") || ft_eq(&toks[j], "{") ||
                   ft_eq(&toks[j], "}")) {
            return -1
        }
    }
    return -1
}

static bool ft_is_fn_type_gt(const FmtTok *toks, usize gt_idx) {
    i32 open = ft_match_generic_open(toks, gt_idx)
    return open >= 1 && ft_eq(&toks[open - 1], "fn")
}

static bool ft_is_generic_type_gt(const FmtTok *toks, usize gt_idx) {
    i32 open = ft_match_generic_open(toks, gt_idx)
    if (open < 1) return false
    if (open >= 2 && (ft_eq(&toks[open - 2], "struct") ||
                      ft_eq(&toks[open - 2], "union") ||
                      ft_eq(&toks[open - 2], "enum"))) {
        return false
    }
    const FmtTok *hd = &toks[open - 1]
    return hd->k == .FT_WORD && !ft_is_ctrl_kw(hd) && !ft_eq(hd, "fn")
}

static bool ft_is_decl_star(const FmtTok *toks, usize cnt, usize star_idx) {
    if (star_idx == 0) return false
    const FmtTok *prev = &toks[star_idx - 1]
    const FmtTok *next = (star_idx + 1 < cnt) ? &toks[star_idx + 1] : nil
    if (prev->k != .FT_WORD && !ft_eq(prev, ">") && !ft_eq(prev, "*")) {
        return false
    }
    if (next == nil || ft_eq(next, ")") || ft_eq(next, ",") ||
        ft_eq(next, ";") || ft_eq(next, ">") || ft_eq(next, "*")) {
        return true
    }
    if (next->k != .FT_WORD || ft_eq(next, "sizeof") ||
        ft_eq(next, "alignof")) return false
    if (star_idx == 1) return true
    const FmtTok *p2 = &toks[star_idx - 2]
    if (ft_eq(p2, "(") || ft_eq(p2, ",") || ft_eq(p2, ";") ||
        ft_eq(p2, "{") || ft_eq(p2, "*") || ft_eq(p2, "const") ||
        ft_eq(p2, "static") || ft_eq(p2, "struct") || ft_eq(p2, "union") ||
        ft_eq(p2, "enum") || ft_eq(p2, "extern") || ft_eq(p2, "volatile")) {
        return true
    }
    return false
}

static bool ft_is_postfix_qmark(const FmtTok *toks, usize cnt, usize idx) {
    if (idx == 0) return false
    const FmtTok *prev = &toks[idx - 1]
    if (!ft_eq(prev, ")") && !ft_eq(prev, "]") && prev->k != .FT_WORD) {
        return false
    }
    if (idx + 1 >= cnt) return true
    const FmtTok *nx = &toks[idx + 1]
    return ft_eq(nx, ";") || ft_eq(nx, ".") || ft_eq(nx, "->") ||
           ft_eq(nx, ",") || ft_eq(nx, ")") || ft_eq(nx, "}") ||
           nx->k == .FT_COMMENT
}

static bool ft_need_space(const FmtTok *toks, usize cnt, usize idx,
                          i32 angle_dep, bool is_inc) {
    if (idx == 0) return false
    const FmtTok *prev = &toks[idx - 1]
    const FmtTok *cur = &toks[idx]
    const FmtTok *p2 = (idx >= 2) ? &toks[idx - 2] : nil
    if (cur->k == .FT_COMMENT || prev->k == .FT_COMMENT) return true
    if (is_inc) return ft_eq(prev, "include")
    if (ft_eq(cur, ",") || ft_eq(cur, ";") || ft_eq(cur, ")") ||
        ft_eq(cur, "]") || ft_eq(cur, "->") || ft_eq(cur, "::") ||
        ft_eq(cur, "...") || ft_eq(cur, "..<")) return false
    if (ft_eq(prev, ",") || ft_eq(prev, ";")) return true
    if (ft_eq(cur, ".")) {
        return ft_eq(prev, "{") || ft_eq(prev, "=") || ft_eq(prev, "=>") ||
               ft_is_unary_kw(prev)
    }
    if (ft_eq(prev, "(") || ft_eq(prev, "[") || ft_eq(prev, ".") ||
        ft_eq(prev, "->") || ft_eq(prev, "::") || ft_eq(prev, "...") ||
        ft_eq(prev, "..<") || ft_eq(prev, "~")) return false
    if (ft_eq(prev, "!")) {
        if (p2 != nil && (p2->k == .FT_WORD || ft_eq(p2, "]") ||
                          ft_eq(p2, "*") ||
                          (ft_eq(p2, ">") &&
                           ft_is_generic_type_gt(toks, idx - 2)))) {
            return cur->k == .FT_WORD || ft_eq(cur, "{")
        }
        return false
    }
    if (angle_dep > 0 && (ft_eq(prev, "<") || ft_eq(cur, ">") ||
                          ft_eq(cur, "<"))) return false
    if (ft_eq(cur, "<") && ft_is_generic_lt(toks, cnt, idx)) return false
    if (ft_eq(prev, ">") && ft_is_fn_type_gt(toks, idx - 1) &&
        (cur->k == .FT_WORD || ft_eq(cur, "*"))) {
        if (cur->k == .FT_WORD &&
            (idx + 1 >= cnt || ft_eq(&toks[idx + 1], ",") ||
             ft_eq(&toks[idx + 1], ")") || ft_eq(&toks[idx + 1], ";") ||
             ft_eq(&toks[idx + 1], "="))) {
            return true
        }
        return false
    }
    if (ft_eq(cur, "{")) {
        if (prev->k == .FT_WORD && !ft_is_ctrl_kw(prev) &&
            !ft_eq(prev, "struct") && !ft_eq(prev, "union") &&
            !ft_eq(prev, "enum") && !ft_eq(prev, "do")) return false
        if (ft_eq(prev, ">") && ft_is_generic_type_gt(toks, idx - 1)) {
            return false
        }
        return true
    }
    if (ft_eq(prev, "}")) return true
    if (ft_eq(cur, "[")) return false
    if (ft_eq(prev, ":") && ft_eq(cur, ":")) return false
    if (ft_eq(prev, ":") || ft_eq(cur, ":")) return true
    if (ft_eq(prev, "?") && ft_eq(cur, "?")) return false
    if (ft_eq(cur, "?")) return !ft_is_postfix_qmark(toks, cnt, idx)
    if (ft_eq(cur, "!")) {
        return ft_is_bin_op(prev) || ft_is_unary_kw(prev) ||
               ft_eq(prev, ",") || ft_eq(prev, ";") ||
               ft_eq(prev, ":") || ft_eq(prev, "?")
    }
    if (ft_eq(cur, "++") || ft_eq(cur, "--")) return false
    if (ft_eq(prev, "++") || ft_eq(prev, "--")) {
        return p2 != nil && !ft_is_unary_prev(p2)
    }
    if (ft_eq(prev, "*") || ft_eq(prev, "&")) {
        if (ft_is_unary_prev(p2)) return false
        if (ft_eq(prev, "*") && ft_is_decl_star(toks, cnt, idx - 1) &&
            cur->k == .FT_WORD) return false
        return true
    }
    if (ft_eq(cur, "*")) return true
    if (ft_eq(cur, "&")) {
        return ft_is_unary_kw(prev) || !ft_is_unary_prev(prev)
    }
    if (ft_is_bin_op(cur) || ft_is_bin_op(prev)) {
        if ((ft_eq(prev, "-") || ft_eq(prev, "+")) && ft_is_unary_prev(p2) &&
            !ft_is_unary_kw(p2)) return false
        return true
    }
    if (ft_eq(cur, "(")) return prev->k == .FT_WORD && ft_is_ctrl_kw(prev)
    if (ft_eq(cur, "<") || ft_eq(cur, ">") ||
        ft_eq(prev, "<") || ft_eq(prev, ">")) return true
    if (ft_eq(prev, "=>") || ft_eq(cur, "=>")) return true
    return true
}

void ft_emit_toks(StrBuf *out, const FmtTok *toks, usize from, usize to,
                  bool is_inc) {
    i32 angle_dep = 0
    for (usize i = from; i < to; ++i) {
        if (i > from && ft_need_space(toks + from, to - from, i - from,
                                      angle_dep, is_inc)) {
            nc_sb_append_c(out, ' ')
        }
        nc_sb_append_n(out, toks[i].p, toks[i].n)
        if (!is_inc && ft_eq(&toks[i], "<") &&
            ft_is_generic_lt(toks, to, i)) {
            angle_dep += 1
        } else if (!is_inc && angle_dep > 0 && ft_eq(&toks[i], ">")) {
            angle_dep -= 1
        }
    }
}

bool ft_should_strip_semi(const FmtTok *toks, usize code_cnt) {
    if (code_cnt <= 1) return false
    if (!ft_eq(&toks[code_cnt - 1], ";")) return false
    for (usize i = 0; i + 1 < code_cnt; ++i) {
        if (ft_eq(&toks[i], ";")) return false
    }
    if (ft_eq(&toks[0], "for") || ft_eq(&toks[0], "do")) return false
    if (ft_eq(&toks[0], "while") && ft_eq(&toks[code_cnt - 2], ")")) {
        return false
    }
    return true
}
