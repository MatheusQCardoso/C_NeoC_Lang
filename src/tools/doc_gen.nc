/* NeoC Markdown documentation generator (neoc doc) */

include "../cli"
include "../parser/parse_decl"
include "doc_parse"

static void nc_doc_fmt_prim(StrBuf *sb, TypeKind k) {
    switch (k) {
        case .TY_VOID: nc_sb_append(sb, "void"); break
        case .TY_BOOL: nc_sb_append(sb, "bool"); break
        case .TY_CHAR: nc_sb_append(sb, "char"); break
        case .TY_SCHAR: nc_sb_append(sb, "schar"); break
        case .TY_UCHAR: nc_sb_append(sb, "uchar"); break
        case .TY_SHORT: nc_sb_append(sb, "short"); break
        case .TY_USHORT: nc_sb_append(sb, "ushort"); break
        case .TY_INT: nc_sb_append(sb, "int"); break
        case .TY_UINT: nc_sb_append(sb, "unsigned int"); break
        case .TY_LONG: nc_sb_append(sb, "long"); break
        case .TY_ULONG: nc_sb_append(sb, "unsigned long"); break
        case .TY_LLONG: nc_sb_append(sb, "long long"); break
        case .TY_ULLONG: nc_sb_append(sb, "unsigned long long"); break
        case .TY_I8: nc_sb_append(sb, "i8"); break
        case .TY_I16: nc_sb_append(sb, "i16"); break
        case .TY_I32: nc_sb_append(sb, "i32"); break
        case .TY_I64: nc_sb_append(sb, "i64"); break
        case .TY_U8: nc_sb_append(sb, "u8"); break
        case .TY_U16: nc_sb_append(sb, "u16"); break
        case .TY_U32: nc_sb_append(sb, "u32"); break
        case .TY_U64: nc_sb_append(sb, "u64"); break
        case .TY_ISIZE: nc_sb_append(sb, "isize"); break
        case .TY_USIZE: nc_sb_append(sb, "usize"); break
        case .TY_F32: nc_sb_append(sb, "f32"); break
        case .TY_F64: nc_sb_append(sb, "f64"); break
        case .TY_LDOUBLE: nc_sb_append(sb, "long double"); break
        case .TY_WCHAR: nc_sb_append(sb, "wchar"); break
        case .TY_STR: nc_sb_append(sb, "str"); break
        case .TY_WSTR: nc_sb_append(sb, "wstr"); break
        case .TY_ERROR: nc_sb_append(sb, "Error"); break
        default: nc_sb_append(sb, "any"); break
    }
}

static void nc_doc_fmt_type(StrBuf *sb, const AstType *ty) {
    if (ty == nil) { nc_sb_append(sb, "void"); return }
    if (ty->kind == .TY_PTR) {
        nc_doc_fmt_type(sb, ty->base)
        nc_sb_append(sb, " *")
        return
    }
    if (ty->kind == .TY_SLICE) {
        nc_doc_fmt_type(sb, ty->base)
        nc_sb_append(sb, "[]")
        return
    }
    if (ty->kind == .TY_ARRAY) {
        nc_doc_fmt_type(sb, ty->base)
        if (ty->array_len != nil && ty->array_len->text != nil) {
            nc_sb_printf(sb, "[%s]", ty->array_len->text)
        } else {
            nc_sb_append(sb, "[]")
        }
        return
    }
    if (ty->kind == .TY_RESULT) {
        nc_doc_fmt_type(sb, ty->base)
        nc_sb_append_c(sb, '!')
        return
    }
    if (ty->kind == .TY_MAP) {
        nc_sb_append(sb, "map<")
        nc_doc_fmt_type(sb, ty->base)
        nc_sb_append(sb, ", ")
        nc_doc_fmt_type(sb, ty->val_ty)
        nc_sb_append_c(sb, '>')
        return
    }
    if (ty->kind == .TY_FN) {
        nc_sb_append(sb, "fn<")
        for (usize i = 0; i < ty->param_count; ++i) {
            if (i > 0) nc_sb_append(sb, ", ")
            nc_doc_fmt_type(sb, ty->params[i])
        }
        nc_sb_append_c(sb, '>')
        if (ty->base != nil && ty->base->kind != .TY_VOID) {
            nc_doc_fmt_type(sb, ty->base)
        }
        return
    }
    if (ty->is_const) nc_sb_append(sb, "const ")
    if (ty->kind == .TY_NAMED && ty->name != nil) {
        nc_sb_append(sb, ty->name)
        if (ty->type_arg_count > 0) {
            nc_sb_append_c(sb, '<')
            for (usize i = 0; i < ty->type_arg_count; ++i) {
                if (i > 0) nc_sb_append(sb, ", ")
                nc_doc_fmt_type(sb, ty->type_args[i])
            }
            nc_sb_append_c(sb, '>')
        }
        return
    }
    nc_doc_fmt_prim(sb, ty->kind)
}

static void nc_doc_fmt_decl_sig(StrBuf *sb, const AstDecl *d) {
    if (d->kind == .DK_STRUCT || d->kind == .DK_UNION) {
        if (d->is_packed) nc_sb_append(sb, "packed ")
        nc_sb_append(sb, (d->kind == .DK_UNION) ? "union " : "struct ")
        nc_sb_append(sb, d->name != nil ? d->name : "")
        if (d->type_param_count > 0) {
            nc_sb_append_c(sb, '<')
            for (usize i = 0; i < d->type_param_count; ++i) {
                if (i > 0) nc_sb_append(sb, ", ")
                nc_sb_append(sb, d->type_params[i])
            }
            nc_sb_append_c(sb, '>')
        }
        nc_sb_append(sb, " {\n")
        for (usize i = 0; i < d->field_count; ++i) {
            nc_sb_append(sb, "    ")
            nc_doc_fmt_type(sb, d->fields[i].ty)
            nc_sb_printf(sb, " %s\n", d->fields[i].name)
        }
        nc_sb_append_c(sb, '}')
        return
    }
    if (d->kind == .DK_ENUM || d->kind == .DK_ERROR ||
        d->kind == .DK_TAGGED_UNION) {
        if (d->kind == .DK_TAGGED_UNION) nc_sb_append(sb, "tagged union ")
        else nc_sb_append(sb, "enum ")
        nc_sb_append(sb, d->name != nil ? d->name : "")
        if (d->kind == .DK_ERROR) {
            nc_sb_append(sb, " : Error")
        } else if (d->ty != nil) {
            nc_sb_append(sb, " : ")
            nc_doc_fmt_type(sb, d->ty)
        }
        nc_sb_append(sb, " {\n")
        for (usize i = 0; i < d->item_count; ++i) {
            const EnumItem *it = &d->items[i]
            nc_sb_printf(sb, "    %s", it->name)
            if (it->payload_count > 0) {
                nc_sb_append_c(sb, '(')
                for (usize k = 0; k < it->payload_count; ++k) {
                    if (k > 0) nc_sb_append(sb, ", ")
                    nc_doc_fmt_type(sb, it->payload_tys[k])
                    if (it->payload_names != nil &&
                        it->payload_names[k] != nil) {
                        nc_sb_printf(sb, " %s", it->payload_names[k])
                    }
                }
                nc_sb_append_c(sb, ')')
            } else if (it->payload_ty != nil) {
                nc_sb_append_c(sb, '(')
                nc_doc_fmt_type(sb, it->payload_ty)
                nc_sb_append_c(sb, ')')
            }
            nc_sb_append(sb, ",\n")
        }
        nc_sb_append_c(sb, '}')
        return
    }
    if (d->kind == .DK_TYPEDEF) {
        nc_sb_append(sb, "typedef ")
        nc_doc_fmt_type(sb, d->ty)
        nc_sb_printf(sb, " %s", d->name != nil ? d->name : "")
        return
    }
    if (d->kind == .DK_VAR) {
        nc_doc_fmt_type(sb, d->ty)
        nc_sb_printf(sb, " %s", d->name != nil ? d->name : "")
        return
    }
    if (d->is_comptime) nc_sb_append(sb, "comptime ")
    nc_doc_fmt_type(sb, d->ty)
    nc_sb_append_c(sb, ' ')
    if (d->owner_type != nil) nc_sb_printf(sb, "%s.", d->owner_type)
    nc_sb_append(sb, d->name != nil ? d->name : "")
    if (d->type_param_count > 0) {
        nc_sb_append_c(sb, '<')
        for (usize i = 0; i < d->type_param_count; ++i) {
            if (i > 0) nc_sb_append(sb, ", ")
            nc_sb_append(sb, d->type_params[i])
        }
        nc_sb_append_c(sb, '>')
    }
    nc_sb_append_c(sb, '(')
    for (usize i = 0; i < d->param_count; ++i) {
        if (i > 0) nc_sb_append(sb, ", ")
        nc_doc_fmt_type(sb, d->params[i].ty)
        if (d->params[i].is_variadic) nc_sb_append(sb, "...")
        if (d->params[i].name != nil) {
            nc_sb_printf(sb, " %s", d->params[i].name)
        }
        if (d->params[i].def_val != nil) {
            nc_sb_append(sb, " = ...")
        }
    }
    if (d->is_c_varargs) {
        if (d->param_count > 0) nc_sb_append(sb, ", ")
        nc_sb_append(sb, "...")
    }
    nc_sb_append_c(sb, ')')
    if (d->is_method_const) nc_sb_append(sb, " const")
}

static void nc_doc_emit_block(StrBuf *md, const DocBlock *doc) {
    if (doc->deprecated != nil) {
        nc_sb_printf(md, "> **Deprecated:** %s\n\n", doc->deprecated)
    }
    if (doc->summary != nil) {
        nc_sb_printf(md, "%s\n\n", doc->summary)
    }
    if (doc->param_count > 0) {
        nc_sb_append(md, "**Parameters**\n\n")
        nc_sb_append(md, "| Name | Description |\n| --- | --- |\n")
        for (usize i = 0; i < doc->param_count; ++i) {
            nc_sb_printf(md, "| `%s` | %s |\n",
                         doc->params[i].name, doc->params[i].desc)
        }
        nc_sb_append_c(md, '\n')
    }
    if (doc->returns != nil) {
        nc_sb_printf(md, "**Returns:** %s\n\n", doc->returns)
    }
    if (doc->error_count > 0) {
        nc_sb_append(md, "**Errors**\n\n")
        for (usize i = 0; i < doc->error_count; ++i) {
            nc_sb_printf(md, "- %s\n", doc->errors[i])
        }
        nc_sb_append_c(md, '\n')
    }
    for (usize i = 0; i < doc->note_count; ++i) {
        nc_sb_printf(md, "> **Note:** %s\n\n", doc->notes[i])
    }
    for (usize i = 0; i < doc->warning_count; ++i) {
        nc_sb_printf(md, "> **Warning:** %s\n\n", doc->warnings[i])
    }
    if (doc->since != nil) {
        nc_sb_printf(md, "**Since:** %s\n\n", doc->since)
    }
    if (doc->see_count > 0) {
        nc_sb_append(md, "**See also:** ")
        for (usize i = 0; i < doc->see_count; ++i) {
            if (i > 0) nc_sb_append(md, ", ")
            nc_sb_append(md, doc->sees[i])
        }
        nc_sb_append(md, "\n\n")
    }
    if (doc->example != nil) {
        nc_sb_printf(md, "**Example**\n\n```nc\n%s\n```\n\n", doc->example)
    }
}

static void nc_doc_path_stem(const char *path, StrBuf *out) {
    nc_sb_clear(out)
    const char *s1 = strrchr(path, '/')
    const char *s2 = strrchr(path, '\\')
    const char *base = path
    if (s1 != nil && s1 + 1 > base) base = s1 + 1
    if (s2 != nil && s2 + 1 > base) base = s2 + 1
    const char *dot = strrchr(base, '.')
    usize blen = (dot != nil) ? (usize)(dot - base) : strlen(base)
    nc_sb_append_n(out, base, blen)
}

static bool nc_doc_is_type_decl(DeclKind k) {
    return k == .DK_STRUCT || k == .DK_UNION || k == .DK_TAGGED_UNION ||
           k == .DK_ENUM || k == .DK_ERROR || k == .DK_TYPEDEF
}

static void nc_doc_emit_ast(Arena *arena, const char *path,
                            const char *src, usize len, const AstFile *af,
                            StrBuf *md_out, StrBuf *summary_out) {
    usize *offs = nil
    usize lcnt = 0
    nc_doc_index_lines(arena, src, len, &offs, &lcnt)
    const char *mod = nc_doc_extract_module(arena, src, len, offs, lcnt)
    if (summary_out != nil) {
        nc_sb_clear(summary_out)
        if (mod != nil) nc_sb_append(summary_out, mod)
    }

    StrBuf stem
    nc_sb_init(&stem)
    nc_doc_path_stem(path, &stem)
    nc_sb_printf(md_out, "# `%s`\n\n", nc_sb_cstr(&stem))
    if (mod != nil) nc_sb_printf(md_out, "%s\n\n", mod)
    nc_sb_free(&stem)

    bool has_types = false
    bool has_vars = false
    bool has_fns = false
    for (usize i = 0; i < af->decl_count; ++i) {
        const AstDecl *d = af->decls[i]
        if (d->is_static) continue
        if (nc_doc_is_type_decl(d->kind)) has_types = true
        else if (d->kind == .DK_VAR) has_vars = true
        else if (d->kind == .DK_FUNC) has_fns = true
    }

    StrBuf sig
    nc_sb_init(&sig)
    DocBlock doc
    if (has_types) {
        nc_sb_append(md_out, "## Types & Enums\n\n")
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->is_static || !nc_doc_is_type_decl(d->kind)) continue
            nc_sb_clear(&sig)
            nc_doc_fmt_decl_sig(&sig, d)
            nc_sb_printf(md_out, "### `%s`\n\n```nc\n%s\n```\n\n",
                         d->name != nil ? d->name : "", nc_sb_cstr(&sig))
            if (nc_doc_extract_for_line(arena, src, len, offs, lcnt,
                                        d->loc.line, &doc)) {
                nc_doc_emit_block(md_out, &doc)
            }
        }
    }
    if (has_vars) {
        nc_sb_append(md_out, "## Constants & Globals\n\n")
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->is_static || d->kind != .DK_VAR) continue
            nc_sb_clear(&sig)
            nc_doc_fmt_decl_sig(&sig, d)
            nc_sb_printf(md_out, "### `%s`\n\n```nc\n%s\n```\n\n",
                         d->name != nil ? d->name : "", nc_sb_cstr(&sig))
            if (nc_doc_extract_for_line(arena, src, len, offs, lcnt,
                                        d->loc.line, &doc)) {
                nc_doc_emit_block(md_out, &doc)
            }
        }
    }
    if (has_fns) {
        nc_sb_append(md_out, "## Functions & Methods\n\n")
        for (usize i = 0; i < af->decl_count; ++i) {
            const AstDecl *d = af->decls[i]
            if (d->is_static || d->kind != .DK_FUNC) continue
            bool has_doc = nc_doc_extract_for_line(arena, src, len, offs,
                                                   lcnt, d->loc.line, &doc)
            nc_sb_clear(&sig)
            nc_doc_fmt_decl_sig(&sig, d)
            if (d->owner_type != nil) {
                nc_sb_printf(md_out, "### `%s.%s`", d->owner_type,
                             d->name != nil ? d->name : "")
            } else {
                nc_sb_printf(md_out, "### `%s`",
                             d->name != nil ? d->name : "")
            }
            if (has_doc && doc.deprecated != nil) {
                nc_sb_append(md_out, " *(deprecated)*")
            }
            nc_sb_printf(md_out, "\n\n```nc\n%s\n```\n\n", nc_sb_cstr(&sig))
            if (has_doc) nc_doc_emit_block(md_out, &doc)
        }
    }
    nc_sb_free(&sig)
}

bool nc_doc_gen_source(const char *path, const char *src, usize len,
                       StrBuf *md_out, StrBuf *summary_out) {
    Arena arena
    InternTable intern
    DiagEngine diag
    TokenList toks
    AstFile af
    nc_arena_init(&arena, 0)
    nc_intern_init(&intern, &arena)
    nc_diag_init(&diag, stderr)
    usize fid = nc_diag_add_file(&diag, path, src, len)
    bool ok = nc_lex_file(&arena, &intern, &diag, (u32)fid, src, len, &toks)
    if (ok) {
        ok = nc_parse_file(&arena, &intern, &diag, (u32)fid, path, &toks, &af)
    }
    nc_lex_free_tokens(&toks)
    if (ok) nc_doc_emit_ast(&arena, path, src, len, &af, md_out, summary_out)
    nc_diag_free(&diag)
    nc_intern_free(&intern)
    nc_arena_free(&arena)
    return ok
}

bool nc_doc_gen_file(const char *path, StrBuf *md_out, StrBuf *summary_out) {
    Arena arena
    InternTable intern
    DiagEngine diag
    LoadedUnit unit
    StdUsage usage
    nc_arena_init(&arena, 0)
    nc_intern_init(&intern, &arena)
    nc_diag_init(&diag, stderr)
    nc_loader_init(&unit)
    nc_std_usage_init(&usage)
    bool ok = nc_loader_load_file(&unit, &arena, &intern, &diag, &usage, path)
    if (ok && unit.file_count > 0) {
        const AstFile *af = &unit.files[unit.file_count - 1]
        for (usize i = 0; i < unit.file_count; ++i) {
            if (unit.files[i].path != nil &&
                strcmp(unit.files[i].path, path) == 0) {
                af = &unit.files[i]
                break
            }
        }
        usize len = 0
        char *src = nc_plat_read_file(path, &len)
        if (src != nil) {
            nc_doc_emit_ast(&arena, path, src, len, af, md_out, summary_out)
            free(src)
        } else {
            ok = false
        }
    }
    nc_loader_free(&unit)
    nc_diag_free(&diag)
    nc_intern_free(&intern)
    nc_arena_free(&arena)
    return ok
}

i32 nc_driver_doc(const CliOptions *opts) {
    if (!nc_plat_is_dir(opts->input_path)) {
        StrBuf md
        nc_sb_init(&md)
        if (!nc_doc_gen_file(opts->input_path, &md, nil)) {
            nc_sb_free(&md)
            return 1
        }
        bool ok = true
        if (opts->output_path != nil) {
            ok = nc_plat_write_file(opts->output_path, nc_sb_cstr(&md), md.len)
            if (!ok) {
                fprintf(stderr, "neoc doc: error: cannot write '%s'\n",
                        opts->output_path)
            }
        } else {
            fwrite(nc_sb_cstr(&md), 1, md.len, stdout)
        }
        nc_sb_free(&md)
        return ok ? 0 : 1
    }

    PlatFileList files
    if (!nc_plat_find_nc_files(opts->input_path, &files)) {
        fprintf(stderr, "neoc doc: error: cannot scan '%s'\n",
                opts->input_path)
        return 1
    }
    if (opts->output_path == nil) {
        for (usize i = 0; i < files.count; ++i) {
            StrBuf md
            nc_sb_init(&md)
            if (nc_doc_gen_file(files.items[i], &md, nil)) {
                fwrite(nc_sb_cstr(&md), 1, md.len, stdout)
                fputs("\n---\n\n", stdout)
            }
            nc_sb_free(&md)
        }
        nc_plat_file_list_free(&files)
        return 0
    }

    if (!nc_plat_mkdir(opts->output_path)) {
        fprintf(stderr, "neoc doc: error: cannot create dir '%s'\n",
                opts->output_path)
        nc_plat_file_list_free(&files)
        return 1
    }
    StrBuf idx
    nc_sb_init(&idx)
    nc_sb_append(&idx, "# API Documentation\n\n")
    nc_sb_append(&idx, "| Module | Description |\n| --- | --- |\n")
    StrBuf stem
    StrBuf out_p
    nc_sb_init(&stem)
    nc_sb_init(&out_p)
    for (usize i = 0; i < files.count; ++i) {
        StrBuf md
        StrBuf sum
        nc_sb_init(&md)
        nc_sb_init(&sum)
        if (nc_doc_gen_file(files.items[i], &md, &sum)) {
            nc_doc_path_stem(files.items[i], &stem)
            nc_sb_clear(&out_p)
            nc_sb_printf(&out_p, "%s/%s.md", opts->output_path,
                         nc_sb_cstr(&stem))
            nc_plat_write_file(nc_sb_cstr(&out_p), nc_sb_cstr(&md), md.len)
            nc_sb_printf(&idx, "| [`%s`](./%s.md) | %s |\n",
                         nc_sb_cstr(&stem), nc_sb_cstr(&stem),
                         nc_sb_cstr(&sum))
        }
        nc_sb_free(&md)
        nc_sb_free(&sum)
    }
    nc_sb_clear(&out_p)
    nc_sb_printf(&out_p, "%s/README.md", opts->output_path)
    nc_plat_write_file(nc_sb_cstr(&out_p), nc_sb_cstr(&idx), idx.len)
    nc_sb_free(&stem)
    nc_sb_free(&out_p)
    nc_sb_free(&idx)
    nc_plat_file_list_free(&files)
    return 0
}

test "nc doc tags and markdown" {
    const char *src = (
        "//! Math utilities.\n"
        "/// Divides two integers.\n"
        "/// @param a numerator\n"
        "/// @parameter b - denominator\n"
        "/// @return quotient\n"
        "/// @error DivZero when b == 0\n"
        "/// @note Integer truncation.\n"
        "/// @warning Traps if unhandled.\n"
        "/// @deprecated Use div_checked.\n"
        "/// @since 1.1.0\n"
        "/// @see div_checked\n"
        "/// @example i32 q = div_i32(6, 2) catch 0\n"
        "i32! div_i32(i32 a, i32 b) {\n"
        "    if (b == 0) fail EmptyError\n"
        "    return a / b\n"
        "}\n"
    )
    StrBuf md
    StrBuf sum
    nc_sb_init(&md)
    nc_sb_init(&sum)
    assert(nc_doc_gen_source("math_ex.nc", src, strlen(src), &md, &sum))
    const char *out = nc_sb_cstr(&md)
    assert(strcmp(nc_sb_cstr(&sum), "Math utilities.") == 0)
    assert(strstr(out, "# `math_ex`") != nil)
    assert(strstr(out, "*(deprecated)*") != nil)
    assert(strstr(out, "| `a` | numerator |") != nil)
    assert(strstr(out, "| `b` | denominator |") != nil)
    assert(strstr(out, "**Returns:** quotient") != nil)
    assert(strstr(out, "DivZero when b == 0") != nil)
    assert(strstr(out, "**Note:** Integer truncation.") != nil)
    assert(strstr(out, "**Warning:** Traps if unhandled.") != nil)
    assert(strstr(out, "**Since:** 1.1.0") != nil)
    assert(strstr(out, "**See also:** div_checked") != nil)
    assert(strstr(out, "i32 q = div_i32(6, 2) catch 0") != nil)
    nc_sb_free(&md)
    nc_sb_free(&sum)
}
