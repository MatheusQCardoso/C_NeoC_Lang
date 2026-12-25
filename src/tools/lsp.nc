/* NeoC Tier 1 Language Server Protocol server (neoc lsp) */

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

include "../cli"
include "lsp_complete"

static bool lp_read_msg(FILE *fp, StrBuf *body) {
    nc_sb_clear(body)
    char line[512]
    usize content_len = 0
    bool saw_header = false
    while (fgets(line, 512, fp) != nil) {
        if (line[0] == '\r' || line[0] == '\n') {
            break
        }
        saw_header = true
        if (strncmp(line, "Content-Length:", 15) == 0 ||
            strncmp(line, "content-length:", 15) == 0) {
            const char *p = line + 15
            while (*p == ' ' || *p == '\t') p += 1
            content_len = (usize)strtoull(p, nil, 10)
        }
    }
    if (!saw_header || content_len == 0) return false
    char *buf = (char *)malloc(content_len + 1)
    if (buf == nil) return false
    usize got = fread(buf, 1, content_len, fp)
    if (got != content_len) {
        free(buf)
        return false
    }
    buf[content_len] = '\0'
    nc_sb_append_n(body, buf, content_len)
    free(buf)
    return true
}

static void lp_write_msg(FILE *out, const char *json, usize len) {
    fprintf(out, "Content-Length: %zu\r\n\r\n", len)
    if (len > 0) fwrite(json, 1, len, out)
    fflush(out)
}

static void lp_send_result(FILE *out, const char *raw_id,
                           const char *result_json) {
    StrBuf sb
    nc_sb_init(&sb)
    nc_sb_printf(&sb, "{\"jsonrpc\":\"2.0\",\"id\":%s,\"result\":%s}",
                 raw_id, result_json)
    lp_write_msg(out, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
}

static void lp_send_error(FILE *out, const char *raw_id,
                          i32 code, const char *msg) {
    StrBuf sb
    nc_sb_init(&sb)
    nc_sb_printf(&sb, "{\"jsonrpc\":\"2.0\",\"id\":%s,"
                      "\"error\":{\"code\":%d,\"message\":", raw_id, code)
    nc_lsp_json_str(&sb, msg)
    nc_sb_append(&sb, "}}")
    lp_write_msg(out, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
}

static void lp_publish_diags(const LspState *st, const LspDoc *doc,
                             FILE *out) {
    LspAnalysis an
    StrBuf notif
    nc_sb_init(&notif)
    nc_lsp_analyze(st, doc, &an)
    nc_lsp_build_diagnostics(doc, &an, &notif)
    lp_write_msg(out, nc_sb_cstr(&notif), notif.len)
    nc_lsp_analysis_free(&an)
    nc_sb_free(&notif)
}

static void lp_clear_diags(const char *uri, FILE *out) {
    StrBuf notif
    nc_sb_init(&notif)
    nc_sb_append(&notif,
                 "{\"jsonrpc\":\"2.0\","
                 "\"method\":\"textDocument/publishDiagnostics\","
                 "\"params\":{\"uri\":")
    nc_lsp_json_str(&notif, uri)
    nc_sb_append(&notif, ",\"diagnostics\":[]}}")
    lp_write_msg(out, nc_sb_cstr(&notif), notif.len)
    nc_sb_free(&notif)
}

static bool lp_extract_uri_pos(const char *msg, usize len, usize params_s,
                               StrBuf *uri_out, u32 *line0, u32 *col0) {
    usize tds = 0
    usize tde = 0
    if (!nc_lsp_json_find_key(msg, len, params_s, "textDocument",
                              &tds, &tde)) return false
    usize us = 0
    usize ue = 0
    if (!nc_lsp_json_find_key(msg, tde, tds, "uri", &us, &ue)) return false
    if (!nc_lsp_json_unquote(msg, us, ue, uri_out)) return false
    if (line0 != nil || col0 != nil) {
        usize ps = 0
        usize pe = 0
        if (!nc_lsp_json_find_key(msg, len, params_s, "position",
                                  &ps, &pe)) return false
        usize ls = 0
        usize le = 0
        usize cs = 0
        usize ce = 0
        i64 lv = 0
        i64 cv = 0
        if (!nc_lsp_json_find_key(msg, pe, ps, "line", &ls, &le) ||
            !nc_lsp_json_int(msg, ls, le, &lv)) return false
        if (!nc_lsp_json_find_key(msg, pe, ps, "character", &cs, &ce) ||
            !nc_lsp_json_int(msg, cs, ce, &cv)) return false
        if (line0 != nil) *line0 = (lv > 0) ? (u32)lv : 0
        if (col0 != nil) *col0 = (cv > 0) ? (u32)cv : 0
    }
    return true
}

bool nc_lsp_handle_message(LspState *st, const char *msg, usize len,
                           FILE *out) {
    usize ms = 0
    usize me = 0
    StrBuf method
    StrBuf id
    nc_sb_init(&method)
    nc_sb_init(&id)
    bool has_id = nc_lsp_json_raw_id(msg, len, &id)
    bool has_method = nc_lsp_json_find_key(msg, len, 0, "method", &ms, &me) &&
                      nc_lsp_json_unquote(msg, ms, me, &method)
    if (!has_method) {
        nc_sb_free(&method)
        nc_sb_free(&id)
        return true
    }
    const char *m = nc_sb_cstr(&method)
    usize params_s = 0
    usize params_e = 0
    bool has_params = nc_lsp_json_find_key(msg, len, 0, "params",
                                           &params_s, &params_e)

    if (strcmp(m, "exit") == 0) {
        nc_sb_free(&method)
        nc_sb_free(&id)
        return false
    }
    if (strcmp(m, "initialize") == 0) {
        if (has_id) {
            StrBuf res
            nc_sb_init(&res)
            nc_sb_printf(&res,
                         "{\"capabilities\":{"
                         "\"textDocumentSync\":{\"openClose\":true,"
                         "\"change\":1,\"save\":{\"includeText\":false}},"
                         "\"hoverProvider\":true,"
                         "\"definitionProvider\":true,"
                         "\"documentSymbolProvider\":true,"
                         "\"documentFormattingProvider\":true,"
                         "\"completionProvider\":{\"triggerCharacters\":"
                         "[\".\",\">\",\"<\",\":\"]}},"
                         "\"serverInfo\":{\"name\":\"neoc lsp\","
                         "\"version\":\"%s\"}}",
                         NC_CLI_VERSION)
            lp_send_result(out, nc_sb_cstr(&id), nc_sb_cstr(&res))
            nc_sb_free(&res)
        }
    } else if (strcmp(m, "initialized") == 0) {
        /* no-op */
    } else if (strcmp(m, "shutdown") == 0) {
        st->shutdown_requested = true
        if (has_id) lp_send_result(out, nc_sb_cstr(&id), "null")
    } else if (strcmp(m, "textDocument/didOpen") == 0 && has_params) {
        usize tds = 0
        usize tde = 0
        usize us = 0
        usize ue = 0
        usize ts = 0
        usize te = 0
        if (nc_lsp_json_find_key(msg, params_e, params_s, "textDocument",
                                 &tds, &tde) &&
            nc_lsp_json_find_key(msg, tde, tds, "uri", &us, &ue) &&
            nc_lsp_json_find_key(msg, tde, tds, "text", &ts, &te)) {
            StrBuf uri
            StrBuf text
            nc_sb_init(&uri)
            nc_sb_init(&text)
            nc_lsp_json_unquote(msg, us, ue, &uri)
            nc_lsp_json_unquote(msg, ts, te, &text)
            LspDoc *doc = nc_lsp_doc_upsert(st, nc_sb_cstr(&uri),
                                            nc_sb_cstr(&text), text.len)
            if (doc != nil) lp_publish_diags(st, doc, out)
            nc_sb_free(&uri)
            nc_sb_free(&text)
        }
    } else if (strcmp(m, "textDocument/didChange") == 0 && has_params) {
        StrBuf uri
        nc_sb_init(&uri)
        usize ccs = 0
        usize cce = 0
        usize f0s = 0
        usize f0e = 0
        usize ts = 0
        usize te = 0
        if (lp_extract_uri_pos(msg, params_e, params_s, &uri, nil, nil) &&
            nc_lsp_json_find_key(msg, params_e, params_s, "contentChanges",
                                 &ccs, &cce) &&
            nc_lsp_json_array_first(msg, ccs, cce, &f0s, &f0e) &&
            nc_lsp_json_find_key(msg, f0e, f0s, "text", &ts, &te)) {
            StrBuf text
            nc_sb_init(&text)
            nc_lsp_json_unquote(msg, ts, te, &text)
            LspDoc *doc = nc_lsp_doc_upsert(st, nc_sb_cstr(&uri),
                                            nc_sb_cstr(&text), text.len)
            if (doc != nil) lp_publish_diags(st, doc, out)
            nc_sb_free(&text)
        }
        nc_sb_free(&uri)
    } else if (strcmp(m, "textDocument/didSave") == 0 && has_params) {
        StrBuf uri
        nc_sb_init(&uri)
        if (lp_extract_uri_pos(msg, params_e, params_s, &uri, nil, nil)) {
            const LspDoc *doc = nc_lsp_doc_find_const(st, nc_sb_cstr(&uri))
            if (doc != nil) lp_publish_diags(st, doc, out)
        }
        nc_sb_free(&uri)
    } else if (strcmp(m, "textDocument/didClose") == 0 && has_params) {
        StrBuf uri
        nc_sb_init(&uri)
        if (lp_extract_uri_pos(msg, params_e, params_s, &uri, nil, nil)) {
            nc_lsp_doc_remove(st, nc_sb_cstr(&uri))
            lp_clear_diags(nc_sb_cstr(&uri), out)
        }
        nc_sb_free(&uri)
    } else if (strcmp(m, "textDocument/completion") == 0 && has_id) {
        StrBuf uri
        StrBuf res
        u32 ln = 0
        u32 ch = 0
        nc_sb_init(&uri)
        nc_sb_init(&res)
        if (has_params &&
            lp_extract_uri_pos(msg, params_e, params_s, &uri, &ln, &ch)) {
            const LspDoc *doc = nc_lsp_doc_find_const(st, nc_sb_cstr(&uri))
            if (doc != nil) {
                LspAnalysis an
                nc_lsp_analyze_for_completion(st, doc, ln, &an)
                nc_lsp_build_completion(doc, &an, ln, ch, &res)
                nc_lsp_analysis_free(&an)
            } else {
                nc_sb_append(&res, "[]")
            }
        } else {
            nc_sb_append(&res, "[]")
        }
        lp_send_result(out, nc_sb_cstr(&id), nc_sb_cstr(&res))
        nc_sb_free(&uri)
        nc_sb_free(&res)
    } else if (strcmp(m, "textDocument/hover") == 0 && has_id) {
        StrBuf uri
        StrBuf res
        u32 ln = 0
        u32 ch = 0
        nc_sb_init(&uri)
        nc_sb_init(&res)
        if (has_params &&
            lp_extract_uri_pos(msg, params_e, params_s, &uri, &ln, &ch)) {
            const LspDoc *doc = nc_lsp_doc_find_const(st, nc_sb_cstr(&uri))
            if (doc != nil) {
                LspAnalysis an
                nc_lsp_analyze(st, doc, &an)
                nc_lsp_build_hover(doc, &an, ln, ch, &res)
                nc_lsp_analysis_free(&an)
            } else {
                nc_sb_append(&res, "null")
            }
        } else {
            nc_sb_append(&res, "null")
        }
        lp_send_result(out, nc_sb_cstr(&id), nc_sb_cstr(&res))
        nc_sb_free(&uri)
        nc_sb_free(&res)
    } else if (strcmp(m, "textDocument/definition") == 0 && has_id) {
        StrBuf uri
        StrBuf res
        u32 ln = 0
        u32 ch = 0
        nc_sb_init(&uri)
        nc_sb_init(&res)
        if (has_params &&
            lp_extract_uri_pos(msg, params_e, params_s, &uri, &ln, &ch)) {
            const LspDoc *doc = nc_lsp_doc_find_const(st, nc_sb_cstr(&uri))
            if (doc != nil) {
                LspAnalysis an
                nc_lsp_analyze(st, doc, &an)
                nc_lsp_build_definition(doc, &an, ln, ch, &res)
                nc_lsp_analysis_free(&an)
            } else {
                nc_sb_append(&res, "null")
            }
        } else {
            nc_sb_append(&res, "null")
        }
        lp_send_result(out, nc_sb_cstr(&id), nc_sb_cstr(&res))
        nc_sb_free(&uri)
        nc_sb_free(&res)
    } else if (strcmp(m, "textDocument/documentSymbol") == 0 && has_id) {
        StrBuf uri
        StrBuf res
        nc_sb_init(&uri)
        nc_sb_init(&res)
        if (has_params &&
            lp_extract_uri_pos(msg, params_e, params_s, &uri, nil, nil)) {
            const LspDoc *doc = nc_lsp_doc_find_const(st, nc_sb_cstr(&uri))
            if (doc != nil) {
                LspAnalysis an
                nc_lsp_analyze(st, doc, &an)
                nc_lsp_build_doc_symbols(doc, &an, &res)
                nc_lsp_analysis_free(&an)
            } else {
                nc_sb_append(&res, "[]")
            }
        } else {
            nc_sb_append(&res, "[]")
        }
        lp_send_result(out, nc_sb_cstr(&id), nc_sb_cstr(&res))
        nc_sb_free(&uri)
        nc_sb_free(&res)
    } else if (strcmp(m, "textDocument/formatting") == 0 && has_id) {
        StrBuf uri
        StrBuf res
        nc_sb_init(&uri)
        nc_sb_init(&res)
        if (has_params &&
            lp_extract_uri_pos(msg, params_e, params_s, &uri, nil, nil)) {
            const LspDoc *doc = nc_lsp_doc_find_const(st, nc_sb_cstr(&uri))
            if (doc != nil) nc_lsp_build_formatting(doc, &res)
            else nc_sb_append(&res, "[]")
        } else {
            nc_sb_append(&res, "[]")
        }
        lp_send_result(out, nc_sb_cstr(&id), nc_sb_cstr(&res))
        nc_sb_free(&uri)
        nc_sb_free(&res)
    } else if (has_id) {
        lp_send_error(out, nc_sb_cstr(&id), -32601, "method not found")
    }
    nc_sb_free(&method)
    nc_sb_free(&id)
    return true
}

i32 nc_driver_lsp(const CliOptions *_) {
#ifdef _WIN32
    _setmode(_fileno(stdin), _O_BINARY)
    _setmode(_fileno(stdout), _O_BINARY)
#endif
    LspState st
    StrBuf body
    nc_lsp_state_init(&st)
    nc_sb_init(&body)
    while (lp_read_msg(stdin, &body)) {
        if (!nc_lsp_handle_message(&st, nc_sb_cstr(&body), body.len, stdout)) {
            break
        }
    }
    nc_sb_free(&body)
    i32 code = st.shutdown_requested ? 0 : 1
    nc_lsp_state_free(&st)
    return code
}

test "nc lsp protocol tier1" {
    LspState st
    nc_lsp_state_init(&st)
    FILE *sink = fopen("/tmp/nc_lsp_test.out", "w+b")
    assert(sink != nil)
    defer {
        nc_lsp_state_free(&st)
        fclose(sink)
        remove("/tmp/nc_lsp_test.out")
    }
    const char *m_init = (
        "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\","
        "\"params\":{}}"
    )
    assert(nc_lsp_handle_message(&st, m_init, strlen(m_init), sink))

    const char *m_open = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didOpen\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\","
        "\"text\":\"struct Pt {\\n    i32 x\\n}\\n"
        "/// Adds values.\\n/// @param a left\\n/// @return sum\\n"
        "i32 add(i32 a, i32 b){ return a+b }\\n"
        "i32 main(void) { return add(1, 2) }\\n\"}}}"
    )
    assert(nc_lsp_handle_message(&st, m_open, strlen(m_open), sink))

    const char *m_hov = (
        "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"textDocument/hover\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":7,\"character\":25}}}"
    )
    assert(nc_lsp_handle_message(&st, m_hov, strlen(m_hov), sink))

    const char *m_def = (
        "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"textDocument/definition\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":7,\"character\":25}}}"
    )
    assert(nc_lsp_handle_message(&st, m_def, strlen(m_def), sink))

    const char *m_sym = (
        "{\"jsonrpc\":\"2.0\",\"id\":4,"
        "\"method\":\"textDocument/documentSymbol\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"}}}"
    )
    assert(nc_lsp_handle_message(&st, m_sym, strlen(m_sym), sink))

    const char *m_fmt = (
        "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"textDocument/formatting\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"}}}"
    )
    assert(nc_lsp_handle_message(&st, m_fmt, strlen(m_fmt), sink))

    const char *m_cfn = (
        "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"textDocument/completion\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":7,\"character\":26}}}"
    )
    assert(nc_lsp_handle_message(&st, m_cfn, strlen(m_cfn), sink))

    const char *m_mem = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didChange\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"contentChanges\":[{\"text\":"
        "\"struct Pt {\\n    i32 x\\n}\\n"
        "i32 Pt.sum(i32 k) => self.x + k\\n"
        "i32 main(void) {\\n    Pt p = Pt{ .x = 1 }\\n"
        "    p.\\n    return 0\\n}\\n\"}]}}"
    )
    assert(nc_lsp_handle_message(&st, m_mem, strlen(m_mem), sink))
    const char *m_cmem = (
        "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":\"textDocument/completion\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":6,\"character\":6}}}"
    )
    assert(nc_lsp_handle_message(&st, m_cmem, strlen(m_cmem), sink))

    const char *m_inc = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didChange\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"contentChanges\":[{\"text\":\"include <neo::\\n\"}]}}"
    )
    assert(nc_lsp_handle_message(&st, m_inc, strlen(m_inc), sink))
    const char *m_cinc = (
        "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"textDocument/completion\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":0,\"character\":14}}}"
    )
    assert(nc_lsp_handle_message(&st, m_cinc, strlen(m_cinc), sink))

    const char *m_inc2 = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didChange\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"contentChanges\":[{\"text\":\"include <neo:\\n\"}]}}"
    )
    assert(nc_lsp_handle_message(&st, m_inc2, strlen(m_inc2), sink))
    const char *m_cinc2 = (
        "{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"textDocument/completion\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":0,\"character\":13}}}"
    )
    assert(nc_lsp_handle_message(&st, m_cinc2, strlen(m_cinc2), sink))

    const char *m_op = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didChange\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"contentChanges\":[{\"text\":"
        "\"enum Operation {\\n    ADD, SUB, MLT, DIV\\n}\\n"
        "T operate<T>(T a, T b, Operation op) => a\\n"
        "i32 main(void) {\\n"
        "    println(\\\"$" "{operate(3, 5, .)}\\\")\\n"
        "    Operation x = .\\n    return 0\\n}\\n\"}]}}"
    )
    assert(nc_lsp_handle_message(&st, m_op, strlen(m_op), sink))
    const char *m_cop = (
        "{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"textDocument/completion\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":5,\"character\":30}}}"
    )
    assert(nc_lsp_handle_message(&st, m_cop, strlen(m_cop), sink))
    const char *m_ceq = (
        "{\"jsonrpc\":\"2.0\",\"id\":12,\"method\":\"textDocument/completion\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"position\":{\"line\":6,\"character\":19}}}"
    )
    assert(nc_lsp_handle_message(&st, m_ceq, strlen(m_ceq), sink))

    const char *m_bad = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didChange\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"},"
        "\"contentChanges\":[{\"text\":"
        "\"i32 main(void) { fail EmptyError }\\n\"}]}}"
    )
    assert(nc_lsp_handle_message(&st, m_bad, strlen(m_bad), sink))

    const char *m_close = (
        "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didClose\","
        "\"params\":{\"textDocument\":{\"uri\":\"file:///tmp/t_lsp.nc\"}}}"
    )
    assert(nc_lsp_handle_message(&st, m_close, strlen(m_close), sink))

    const char *m_sd =
        "{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"shutdown\"}"
    assert(nc_lsp_handle_message(&st, m_sd, strlen(m_sd), sink))
    const char *m_ex = "{\"jsonrpc\":\"2.0\",\"method\":\"exit\"}"
    assert(!nc_lsp_handle_message(&st, m_ex, strlen(m_ex), sink))
    assert(st.shutdown_requested)

    fflush(sink)
    fseek(sink, 0, SEEK_END)
    long sz = ftell(sink)
    assert(sz > 0)
    fseek(sink, 0, SEEK_SET)
    char *all = (char *)malloc((usize)sz + 1)
    assert(all != nil)
    usize got = fread(all, 1, (usize)sz, sink)
    all[got] = '\0'
    assert(strstr(all, "\"hoverProvider\":true") != nil)
    assert(strstr(all, "\"completionProvider\":") != nil)
    assert(strstr(all, "add($" "{1:i32 a}, $" "{2:i32 b})$0") != nil)
    assert(strstr(all, "\"insertTextFormat\":2") != nil)
    assert(strstr(all, "sum($" "{1:i32 k})$0") != nil)
    assert(strstr(all, "\"label\":\"x\"") != nil)
    assert(strstr(all, "\"label\":\"neo::list\"") != nil)
    assert(strstr(all,
                  "\"textEdit\":{\"range\":{\"start\":{\"line\":0,"
                  "\"character\":9},\"end\":{\"line\":0,\"character\":14}},"
                  "\"newText\":\"neo::list\"}") != nil)
    assert(strstr(all,
                  "\"textEdit\":{\"range\":{\"start\":{\"line\":0,"
                  "\"character\":9},\"end\":{\"line\":0,\"character\":13}},"
                  "\"newText\":\"neo::list\"}") != nil)
    assert(strstr(all, "\"label\":\"ADD\"") != nil)
    assert(strstr(all, "\"label\":\"MLT\"") != nil)
    assert(strstr(all, "\"label\":\"SUB\"") != nil)
    assert(strstr(all, "\"label\":\"DIV\"") != nil)
    assert(strstr(all, "Adds values.") != nil)
    assert(strstr(all, "| `a` | left |") != nil)
    assert(strstr(all, "\"line\":6") != nil)
    assert(strstr(all, "\"name\":\"Pt\"") != nil)
    assert(strstr(all, "\"newText\":") != nil)
    assert(strstr(all, "only valid inside a T! function") != nil)
    assert(strstr(all, "\"diagnostics\":[]") != nil)
    free(all)
}
