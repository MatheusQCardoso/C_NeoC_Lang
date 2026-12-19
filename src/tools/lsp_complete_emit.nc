/* Completion item emitter, snippet helpers, and built-in tables (neoc lsp) */

include "lsp_intel"

struct CompList {
    StrBuf *out
    const char *prefix
    usize plen
    char **seen
    usize seen_count
    usize seen_cap
    bool first
    bool has_range
    u32 rep_line
    u32 rep_start
    u32 rep_end
}

bool lc_is_id(char c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '_'
}

static char lc_lower(char c) {
    return (c >= 'A' && c <= 'Z') ? (char)(c + 32) : c
}

bool lc_starts_ci(const char *s, const char *pre, usize plen) {
    if (plen == 0) return true
    for (usize i = 0; i < plen; ++i) {
        if (s[i] == '\0' || lc_lower(s[i]) != lc_lower(pre[i])) return false
    }
    return true
}

static bool lc_seen_add(CompList *cl, const char *label) {
    for (usize i = 0; i < cl->seen_count; ++i) {
        if (strcmp(cl->seen[i], label) == 0) return false
    }
    if (cl->seen_count == cl->seen_cap) {
        usize nc = cl->seen_cap ? cl->seen_cap * 2 : 64
        char **ns = (char **)realloc((void *)cl->seen, nc * sizeof(char *))
        if (ns == nil) return false
        cl->seen = ns
        cl->seen_cap = nc
    }
    usize n = strlen(label)
    char *copy = (char *)malloc(n + 1)
    if (copy == nil) return false
    memcpy(copy, label, n + 1)
    cl->seen[cl->seen_count] = copy
    cl->seen_count += 1
    return true
}

void lc_list_init(CompList *cl, StrBuf *out, const char *prefix) {
    cl->out = out
    cl->prefix = prefix
    cl->plen = strlen(prefix)
    cl->seen = nil
    cl->seen_count = 0
    cl->seen_cap = 0
    cl->first = true
    cl->has_range = false
    cl->rep_line = 0
    cl->rep_start = 0
    cl->rep_end = 0
    nc_sb_clear(out)
    nc_sb_append_c(out, '[')
}

void lc_list_free(CompList *cl) {
    nc_sb_append_c(cl->out, ']')
    for (usize i = 0; i < cl->seen_count; ++i) free(cl->seen[i])
    free((void *)cl->seen)
    cl->seen = nil
    cl->seen_count = 0
    cl->seen_cap = 0
}

void lc_emit_item(CompList *cl, const char *label, i32 kind,
                  const char *detail, const char *ins, bool is_snip,
                  const char *doc_md) {
    if (label == nil || label[0] == '\0') return
    if (!lc_starts_ci(label, cl->prefix, cl->plen)) return
    if (!lc_seen_add(cl, label)) return
    if (!cl->first) nc_sb_append_c(cl->out, ',')
    cl->first = false
    nc_sb_append(cl->out, "{\"label\":")
    nc_lsp_json_str(cl->out, label)
    nc_sb_printf(cl->out, ",\"kind\":%d", kind)
    if (detail != nil && detail[0] != '\0') {
        nc_sb_append(cl->out, ",\"detail\":")
        nc_lsp_json_str(cl->out, detail)
    }
    if (ins != nil && ins[0] != '\0') {
        if (cl->has_range) {
            nc_sb_append(cl->out, ",\"filterText\":")
            nc_lsp_json_str(cl->out, label)
            nc_sb_printf(cl->out,
                         ",\"textEdit\":{\"range\":{\"start\":{\"line\":%u,"
                         "\"character\":%u},\"end\":{\"line\":%u,"
                         "\"character\":%u}},\"newText\":",
                         cl->rep_line, cl->rep_start,
                         cl->rep_line, cl->rep_end)
            nc_lsp_json_str(cl->out, ins)
            nc_sb_append_c(cl->out, '}')
        } else {
            nc_sb_append(cl->out, ",\"insertText\":")
            nc_lsp_json_str(cl->out, ins)
        }
        nc_sb_printf(cl->out, ",\"insertTextFormat\":%d", is_snip ? 2 : 1)
    }
    if (doc_md != nil && doc_md[0] != '\0') {
        nc_sb_append(cl->out, ",\"documentation\":{\"kind\":\"markdown\","
                              "\"value\":")
        nc_lsp_json_str(cl->out, doc_md)
        nc_sb_append_c(cl->out, '}')
    }
    nc_sb_append_c(cl->out, '}')
}

void lc_append_snip_esc(StrBuf *out, const char *s) {
    for (usize i = 0; s[i] != '\0'; ++i) {
        char c = s[i]
        if (c == '\\' || c == '$' || c == '}') nc_sb_append_c(out, '\\')
        nc_sb_append_c(out, c)
    }
}

void lc_append_placeholder(StrBuf *out, usize num, const char *text) {
    nc_sb_append_c(out, '$')
    nc_sb_printf(out, "{%zu:", num)
    lc_append_snip_esc(out, text)
    nc_sb_append_c(out, '}')
}

void lc_emit_snip_raw(CompList *cl, const char *label, i32 kind,
                      const char *detail, const char *args_csv,
                      bool has_paren, bool is_field) {
    if (is_field) {
        lc_emit_item(cl, label, kind, detail, label, false, nil)
        return
    }
    StrBuf snip
    nc_sb_init(&snip)
    nc_sb_append(&snip, label)
    if (!has_paren) {
        nc_sb_append_c(&snip, '(')
        if (args_csv != nil && args_csv[0] != '\0') {
            usize idx = 1
            const char *p = args_csv
            StrBuf tok
            nc_sb_init(&tok)
            while (*p != '\0') {
                if (idx > 1) nc_sb_append(&snip, ", ")
                nc_sb_clear(&tok)
                while (*p != '\0' && *p != '|') {
                    nc_sb_append_c(&tok, *p)
                    p += 1
                }
                if (*p == '|') p += 1
                lc_append_placeholder(&snip, idx, nc_sb_cstr(&tok))
                idx += 1
            }
            nc_sb_free(&tok)
        }
        nc_sb_append(&snip, ")$0")
    }
    lc_emit_item(cl, label, kind, detail, nc_sb_cstr(&snip), !has_paren, nil)
    nc_sb_free(&snip)
}

void lc_emit_str_methods(CompList *cl, bool hp) {
    lc_emit_snip_raw(cl, "len", 5, "usize", nil, hp, true)
    lc_emit_snip_raw(cl, "ptr", 5, "const char *", nil, hp, true)
    lc_emit_snip_raw(cl, "to_cstr", 2, "const char *to_cstr()", nil, hp, false)
    lc_emit_snip_raw(cl, "push_str", 2, "void push_str(str s)", "str s",
                     hp, false)
    lc_emit_snip_raw(cl, "push_char", 2, "void push_char(char c)", "char c",
                     hp, false)
    lc_emit_snip_raw(cl, "clear", 2, "void clear()", nil, hp, false)
    lc_emit_snip_raw(cl, "free", 2, "void free()", nil, hp, false)
    lc_emit_snip_raw(cl, "clone", 2, "str clone()", nil, hp, false)
    lc_emit_snip_raw(cl, "contains", 2, "bool contains(str sub)", "str sub",
                     hp, false)
    lc_emit_snip_raw(cl, "starts_with", 2, "bool starts_with(str prefix)",
                     "str prefix", hp, false)
    lc_emit_snip_raw(cl, "ends_with", 2, "bool ends_with(str suffix)",
                     "str suffix", hp, false)
    lc_emit_snip_raw(cl, "slice", 2, "str slice(usize start, usize end)",
                     "usize start|usize end", hp, false)
}

void lc_emit_builtins(CompList *cl, bool hp) {
    lc_emit_snip_raw(cl, "println", 3, "void println(str fmt)", "str msg",
                     hp, false)
    lc_emit_snip_raw(cl, "eprintln", 3, "void eprintln(str fmt)", "str msg",
                     hp, false)
    lc_emit_snip_raw(cl, "wprintln", 3, "void wprintln(wstr fmt)", "wstr msg",
                     hp, false)
    lc_emit_snip_raw(cl, "fmt_buf", 3, "str fmt_buf(char[] buf, str fmt)",
                     "char[] buf|str fmt", hp, false)
    lc_emit_snip_raw(cl, "assert", 3, "void assert(bool cond)", "bool cond",
                     hp, false)
    lc_emit_snip_raw(cl, "malloc", 3, "T*! malloc<T>(usize n)", "usize n",
                     hp, false)
    lc_emit_snip_raw(cl, "calloc", 3, "T*! calloc<T>(usize n)", "usize n",
                     hp, false)
    lc_emit_snip_raw(cl, "free", 3, "void free(void *ptr)", "void *ptr",
                     hp, false)
    lc_emit_snip_raw(cl, "sizeof", 14, "usize sizeof(T)", "T", hp, false)
    lc_emit_snip_raw(cl, "embed", 3, "str embed(str path)", "str path",
                     hp, false)
    lc_emit_snip_raw(cl, "todo", 3, "void todo()", nil, hp, false)
    lc_emit_snip_raw(cl, "nameof", 3, "str nameof(sym)", "sym", hp, false)
    lc_emit_snip_raw(cl, "typeinfo", 3, "TypeInfo typeinfo(T)", "T", hp, false)
    static const char *kws[29] = {
        "include", "struct", "union", "tagged", "enum", "typedef", "const",
        "static", "if", "else", "switch", "case", "default", "for", "while",
        "do", "guard", "defer", "return", "fail", "catch", "break",
        "continue", "test", "nil", "true", "false", "EmptyError", "comptime",
    }
    for (usize i = 0; i < 29; ++i) {
        lc_emit_item(cl, kws[i], 14, nil, kws[i], false, nil)
    }
    static const char *prims[17] = {
        "void", "bool", "char", "i8", "i16", "i32", "i64", "u8", "u16",
        "u32", "u64", "isize", "usize", "f32", "f64", "str", "wstr",
    }
    for (usize i = 0; i < 17; ++i) {
        lc_emit_item(cl, prims[i], 14, "type", prims[i], false, nil)
    }
}
