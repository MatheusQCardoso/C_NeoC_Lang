/* Tier 1 LSP intelligence builders: diagnostics, symbols, hover, def, fmt */

include "lsp_resolve"
include "doc_gen"
include "fmt"

static void li_emit_range(StrBuf *out, SourceLoc loc) {
    u32 ln = (loc.line > 0) ? (loc.line - 1) : 0
    u32 ch = (loc.col > 0) ? (loc.col - 1) : 0
    u32 span = (loc.len > 0) ? loc.len : 1
    nc_sb_printf(out,
                 "{\"start\":{\"line\":%u,\"character\":%u},"
                 "\"end\":{\"line\":%u,\"character\":%u}}",
                 ln, ch, ln, ch + span)
}

void nc_lsp_build_diagnostics(const LspDoc *doc, const LspAnalysis *an,
                              StrBuf *out) {
    nc_sb_clear(out)
    nc_sb_append(out,
                 "{\"jsonrpc\":\"2.0\","
                 "\"method\":\"textDocument/publishDiagnostics\","
                 "\"params\":{\"uri\":")
    nc_lsp_json_str(out, doc->uri)
    nc_sb_append(out, ",\"diagnostics\":[")
    bool first = true
    if (an != nil) {
        for (usize i = 0; i < an->diag.item_count; ++i) {
            const DiagItem *it = &an->diag.items[i]
            if (an->unit.file_count > 0 &&
                it->loc.file_id != an->entry_fid) {
                continue
            }
            if (!first) nc_sb_append_c(out, ',')
            first = false
            nc_sb_append(out, "{\"range\":")
            li_emit_range(out, it->loc)
            nc_sb_append(out,
                         ",\"severity\":1,\"source\":\"neoc\",\"message\":")
            StrBuf msg
            nc_sb_init(&msg)
            if (it->msg != nil) nc_sb_append(&msg, it->msg)
            if (it->hint != nil && it->hint[0] != '\0') {
                nc_sb_printf(&msg, "\nhint: %s", it->hint)
            }
            nc_lsp_json_escape(out, nc_sb_cstr(&msg), msg.len)
            nc_sb_free(&msg)
            nc_sb_append_c(out, '}')
        }
    }
    nc_sb_append(out, "]}}")
}

static i32 li_sym_kind(DeclKind k, bool is_method) {
    switch (k) {
        case .DK_STRUCT:
        case .DK_UNION:
        case .DK_TAGGED_UNION: return 23
        case .DK_ENUM:
        case .DK_ERROR: return 10
        case .DK_TYPEDEF: return 26
        case .DK_VAR: return 13
        case .DK_FUNC: return is_method ? 6 : 12
        case .DK_TEST: return 12
        default: return 13
    }
}

void nc_lsp_build_doc_symbols(const LspDoc *_, const LspAnalysis *an,
                              StrBuf *out) {
    nc_sb_clear(out)
    nc_sb_append_c(out, '[')
    if (an != nil && an->unit.file_count > 0) {
        const AstFile *af = &an->unit.files[an->entry_slot]
        bool first = true
        StrBuf nm
        nc_sb_init(&nm)
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->kind == .DK_INCLUDE || d->kind == .DK_PREPROC ||
                d->kind == .DK_STATIC_ASSERT) continue
            nc_sb_clear(&nm)
            if (d->kind == .DK_TEST) {
                nc_sb_printf(&nm, "test %s", d->name != nil ? d->name : "")
            } else if (d->owner_type != nil && d->name != nil) {
                nc_sb_printf(&nm, "%s.%s", d->owner_type, d->name)
            } else if (d->name != nil) {
                nc_sb_append(&nm, d->name)
            } else {
                continue
            }
            if (!first) nc_sb_append_c(out, ',')
            first = false
            i32 sk = li_sym_kind(d->kind, d->owner_type != nil)
            nc_sb_append(out, "{\"name\":")
            nc_lsp_json_escape(out, nc_sb_cstr(&nm), nm.len)
            nc_sb_printf(out, ",\"kind\":%d,\"range\":", sk)
            li_emit_range(out, d->loc)
            nc_sb_append(out, ",\"selectionRange\":")
            li_emit_range(out, d->loc)
            if (d->field_count > 0 || d->item_count > 0) {
                nc_sb_append(out, ",\"children\":[")
                bool cfirst = true
                for (usize k = 0; k < d->field_count; ++k) {
                    const Field *f = &d->fields[k]
                    if (f->name == nil) continue
                    SourceLoc floc = f->loc.line > 0 ? f->loc : d->loc
                    if (!cfirst) nc_sb_append_c(out, ',')
                    cfirst = false
                    nc_sb_append(out, "{\"name\":")
                    nc_lsp_json_str(out, f->name)
                    nc_sb_append(out, ",\"kind\":8,\"range\":")
                    li_emit_range(out, floc)
                    nc_sb_append(out, ",\"selectionRange\":")
                    li_emit_range(out, floc)
                    nc_sb_append_c(out, '}')
                }
                for (usize k = 0; k < d->item_count; ++k) {
                    const EnumItem *it = &d->items[k]
                    if (it->name == nil) continue
                    SourceLoc iloc = it->loc.line > 0 ? it->loc : d->loc
                    if (!cfirst) nc_sb_append_c(out, ',')
                    cfirst = false
                    nc_sb_append(out, "{\"name\":")
                    nc_lsp_json_str(out, it->name)
                    nc_sb_append(out, ",\"kind\":22,\"range\":")
                    li_emit_range(out, iloc)
                    nc_sb_append(out, ",\"selectionRange\":")
                    li_emit_range(out, iloc)
                    nc_sb_append_c(out, '}')
                }
                nc_sb_append_c(out, ']')
            }
            nc_sb_append_c(out, '}')
        }
        nc_sb_free(&nm)
    }
    nc_sb_append_c(out, ']')
}

void nc_lsp_build_hover(const LspDoc *doc, const LspAnalysis *an,
                        u32 line0, u32 col0, StrBuf *out) {
    nc_sb_clear(out)
    StrBuf inc_buf
    LspTarget tgt
    nc_sb_init(&inc_buf)
    if (!nc_lsp_resolve(doc, an, line0, col0, &inc_buf, &tgt)) {
        nc_sb_free(&inc_buf)
        nc_sb_append(out, "null")
        return
    }
    StrBuf md
    StrBuf sig
    nc_sb_init(&md)
    nc_sb_init(&sig)
    if (tgt.kind == 5) {
        nc_sb_printf(&md, "```nc\ninclude %s\n```", tgt.inc_path)
    } else if (tgt.kind == 2) {
        nc_doc_fmt_type(&sig, tgt.ty)
        nc_sb_printf(&md, "```nc\n%s %s\n```", nc_sb_cstr(&sig),
                     tgt.name != nil ? tgt.name : "")
    } else if (tgt.kind == 3 && tgt.field != nil) {
        nc_doc_fmt_type(&sig, tgt.field->ty)
        nc_sb_printf(&md, "```nc\n%s.%s: %s\n```",
                     tgt.owner != nil ? tgt.owner : "",
                     tgt.name != nil ? tgt.name : "", nc_sb_cstr(&sig))
    } else if (tgt.kind == 4 && tgt.eitem != nil) {
        nc_sb_printf(&md, "```nc\n%s.%s\n```",
                     tgt.owner != nil ? tgt.owner : "",
                     tgt.name != nil ? tgt.name : "")
    } else if (tgt.kind == 1 && tgt.decl != nil) {
        nc_doc_fmt_decl_sig(&sig, tgt.decl)
        nc_sb_printf(&md, "```nc\n%s\n```", nc_sb_cstr(&sig))
        u32 fid = tgt.decl->file_id
        if (fid < an->diag.file_count && tgt.decl->loc.line > 0) {
            const SourceFile *sf = &an->diag.files[fid]
            Arena da
            usize *offs = nil
            usize lcnt = 0
            DocBlock db
            nc_arena_init(&da, 0)
            nc_doc_index_lines(&da, sf->src, sf->len, &offs, &lcnt)
            if (nc_doc_extract_for_line(&da, sf->src, sf->len, offs, lcnt,
                                        tgt.decl->loc.line, &db)) {
                nc_sb_append(&md, "\n\n")
                nc_doc_emit_block(&md, &db)
            }
            nc_arena_free(&da)
        }
    }
    nc_sb_free(&sig)
    nc_sb_free(&inc_buf)
    if (md.len == 0) {
        nc_sb_free(&md)
        nc_sb_append(out, "null")
        return
    }
    nc_sb_append(out, "{\"contents\":{\"kind\":\"markdown\",\"value\":")
    nc_lsp_json_escape(out, nc_sb_cstr(&md), md.len)
    nc_sb_append(out, "}}")
    nc_sb_free(&md)
}

void nc_lsp_build_definition(const LspDoc *doc, const LspAnalysis *an,
                             u32 line0, u32 col0, StrBuf *out) {
    nc_sb_clear(out)
    StrBuf inc_buf
    LspTarget tgt
    nc_sb_init(&inc_buf)
    if (!nc_lsp_resolve(doc, an, line0, col0, &inc_buf, &tgt)) {
        nc_sb_free(&inc_buf)
        nc_sb_append(out, "null")
        return
    }
    StrBuf uri
    nc_sb_init(&uri)
    if (tgt.kind == 5) {
        nc_lsp_path_to_uri(tgt.inc_path, &uri)
        nc_sb_append(out, "{\"uri\":")
        nc_lsp_json_escape(out, nc_sb_cstr(&uri), uri.len)
        nc_sb_append(out,
                     ",\"range\":{\"start\":{\"line\":0,\"character\":0},"
                     "\"end\":{\"line\":0,\"character\":0}}}")
    } else if (tgt.loc.file_id < an->diag.file_count) {
        nc_lsp_path_to_uri(an->diag.files[tgt.loc.file_id].path, &uri)
        nc_sb_append(out, "{\"uri\":")
        nc_lsp_json_escape(out, nc_sb_cstr(&uri), uri.len)
        nc_sb_append(out, ",\"range\":")
        li_emit_range(out, tgt.loc)
        nc_sb_append_c(out, '}')
    } else {
        nc_sb_append(out, "null")
    }
    nc_sb_free(&uri)
    nc_sb_free(&inc_buf)
}

void nc_lsp_build_formatting(const LspDoc *doc, StrBuf *out) {
    nc_sb_clear(out)
    FmtConfig cfg
    nc_fmt_config_load(nil, doc->path, &cfg)
    StrBuf fmted
    nc_sb_init(&fmted)
    bool ok = nc_fmt_source(doc->text, doc->len, &cfg, &fmted)
    if (!ok || (fmted.len == doc->len &&
                memcmp(doc->text, nc_sb_cstr(&fmted), doc->len) == 0)) {
        nc_sb_free(&fmted)
        nc_sb_append(out, "[]")
        return
    }
    u32 end_ln = 0
    u32 end_ch = 0
    for (usize i = 0; i < doc->len; ++i) {
        if (doc->text[i] == '\n') {
            end_ln += 1
            end_ch = 0
        } else if (doc->text[i] != '\r') {
            end_ch += 1
        }
    }
    nc_sb_printf(out,
                 "[{\"range\":{\"start\":{\"line\":0,\"character\":0},"
                 "\"end\":{\"line\":%u,\"character\":%u}},\"newText\":",
                 end_ln, end_ch)
    nc_lsp_json_escape(out, nc_sb_cstr(&fmted), fmted.len)
    nc_sb_append(out, "}]")
    nc_sb_free(&fmted)
}
