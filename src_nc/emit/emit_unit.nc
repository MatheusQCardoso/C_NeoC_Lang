/* NeoC self-hosted single-file C11 emitter & entry point */

include "emit_types"
include "emit_type"
include "emit_builtin"
include "emit_sort"
include "emit_string"
include "emit_rt"
include "emit_map_rt"
include "emit_map"
include "emit_call"
include "emit_expr"
include "emit_ctrl"
include "emit_loop"
include "emit_stmt"
include "emit_test"
include "emit_each"

void nc_em_line(Emitter *e, SourceLoc loc) {
    if (!e->emit_lines || loc.line == 0) return
    const char *path = e->cur_file_path
    if (loc.file_id < e->diag->file_count) {
        path = e->diag->files[loc.file_id].path
    }
    if (loc.file_id == e->cur_file_id && loc.line == e->cur_line) return
    bool same_file = (loc.file_id == e->cur_file_id)
    e->cur_file_id = loc.file_id
    e->cur_line = loc.line
    if (same_file) {
        nc_sb_printf(&e->out, "#line %u\n", loc.line)
    } else {
        const char *p = (path != nil) ? path : ""
        nc_sb_printf(&e->out, "#line %u \"%s\"\n", loc.line, p)
    }
}

void nc_em_indent(Emitter *e, StrBuf *sb) {
    static const char *SPACES =
        "                                                                "
    i32 n = e->indent
    while (n >= 16) {
        nc_sb_append_n(sb, SPACES, 64)
        n -= 16
    }
    if (n > 0) nc_sb_append_n(sb, SPACES, (usize)n * 4)
}

const char *nc_em_tmp(Emitter *e, const char *prefix) {
    char buf[48]
    i32 n = snprintf(buf, sizeof(buf), "__nc_%s_%d", prefix, e->tmp_id++)
    if (n < 0) n = 0
    if ((usize)n >= sizeof(buf)) n = (i32)(sizeof(buf) - 1)
    return nc_arena_strdup(e->arena, buf, (usize)n)
}

void nc_em_fn_sig(Emitter *e, StrBuf *o, const AstDecl *d) {
    bool is_user_main = (!e->extern_errors && d->c_name != nil &&
                         strcmp(d->c_name, "__nc_user_main") == 0)
    if ((d->is_static && (d->owner_type == nil || d->is_inline)) ||
        is_user_main) {
        nc_sb_append(o, "static ")
    }
    if (d->is_extern) nc_sb_append(o, "extern ")
    if (d->is_inline) nc_sb_append(o, "inline ")

    StrBuf sig
    nc_sb_init(&sig)
    const char *dn = (d->c_name != nil) ? d->c_name : d->name
    nc_sb_printf(&sig, "%s(", dn)

    bool any_p = false
    if (d->owner_type != nil) {
        if (d->owner_ty != nil) {
            nc_em_type(e, &sig, d->owner_ty, "self")
        } else {
            if (d->is_method_const) nc_sb_append(&sig, "const ")
            nc_sb_printf(&sig, "%s *self", d->owner_type)
        }
        any_p = true
    }
    for (usize i = 0; i < d->param_count; ++i) {
        if (any_p) nc_sb_append(&sig, ", ")
        const char *pn = d->params[i].name
        if (pn != nil && pn[0] == '_' && pn[1] == '\0') {
            char up[32]
            snprintf(up, sizeof(up), "__nc_up_%zu", i)
            nc_em_type(e, &sig, d->params[i].ty, up)
        } else {
            nc_em_type(e, &sig, d->params[i].ty, pn)
        }
        any_p = true
    }
    if (d->is_c_varargs) {
        if (any_p) nc_sb_append(&sig, ", ")
        nc_sb_append(&sig, "...")
        any_p = true
    }
    if (!any_p) nc_sb_append(&sig, "void")
    nc_sb_append_c(&sig, ')')

    if (d->ty != nil && d->ty->kind == .TY_RESULT) {
        nc_sb_printf(o, "%s %s", nc_em_res_name(e, d->ty->base),
                     nc_sb_cstr(&sig))
    } else if (strcmp(d->name, "main") == 0 && d->owner_type == nil &&
               !e->usage->has_str_args_main) {
        nc_sb_printf(o, "int %s", nc_sb_cstr(&sig))
    } else if (d->ty != nil && d->ty->kind == .TY_STR) {
        nc_sb_printf(o, "nc_str %s", nc_sb_cstr(&sig))
    } else {
        nc_em_type(e, o, d->ty, nc_sb_cstr(&sig))
    }
    nc_sb_free(&sig)
}

static void nc_emit_struct_decl(Emitter *e, StrBuf *o, const AstDecl *d) {
    if (d->is_opaque) return
    const char *kw = (d->kind == .DK_UNION) ? "union" : "struct"
    const char *pk = d->is_packed ? "NC_PACKED " : ""
    nc_sb_printf(o, "%s %s%s {\n", kw, pk, d->name)
    for (usize k = 0; k < d->field_count; ++k) {
        nc_sb_append(o, "    ")
        if (d->fields[k].align_type != nil) {
            nc_sb_append(o, "_Alignas(")
            nc_em_type_plain(e, o, d->fields[k].align_type)
            nc_sb_append(o, ") ")
        } else if (d->fields[k].align_expr != nil) {
            nc_sb_append(o, "_Alignas(")
            nc_em_expr(e, o, d->fields[k].align_expr, nil)
            nc_sb_append(o, ") ")
        } else if (k == 0 && d->align_expr != nil) {
            nc_sb_append(o, "_Alignas(")
            nc_em_expr(e, o, d->align_expr, nil)
            nc_sb_append(o, ") ")
        }
        nc_em_type(e, o, d->fields[k].ty, d->fields[k].name)
        if (d->fields[k].bit_width != nil) {
            nc_sb_append(o, " : ")
            nc_em_expr(e, o, d->fields[k].bit_width, nil)
        }
        nc_sb_append(o, ";\n")
    }
    nc_sb_append(o, "};\n\n")
}

static void nc_emit_tagged_union_decl(Emitter *e, StrBuf *o,
                                      const AstDecl *d) {
    nc_sb_append(o, "typedef enum {\n")
    for (usize k = 0; k < d->item_count; ++k) {
        nc_sb_printf(o, "    %s__Tag_%s,\n", d->name, d->items[k].name)
    }
    nc_sb_printf(o, "} %s__Tag;\n", d->name)
    nc_sb_printf(o, "typedef struct %s {\n    %s__Tag tag;\n", d->name, d->name)
    bool any_pl = false
    for (usize k = 0; k < d->item_count; ++k) {
        if (d->items[k].payload_ty != nil) any_pl = true
    }
    if (any_pl) {
        nc_sb_append(o, "    union {\n")
        for (usize k = 0; k < d->item_count; ++k) {
            const EnumItem *it = &d->items[k]
            if (it->payload_count > 1) {
                nc_sb_append(o, "        struct { ")
                for (usize p = 0; p < it->payload_count; ++p) {
                    char fnb[16]
                    snprintf(fnb, sizeof(fnb), "_%zu", p)
                    nc_em_type(e, o, it->payload_tys[p], fnb)
                    nc_sb_append(o, "; ")
                }
                nc_sb_printf(o, "} %s;\n", it->name)
            } else if (it->payload_ty != nil) {
                nc_sb_append(o, "        ")
                nc_em_type(e, o, it->payload_ty, it->name)
                nc_sb_append(o, ";\n")
            }
        }
        nc_sb_append(o, "    } data;\n")
    }
    nc_sb_printf(o, "} %s;\n", d->name)
    for (usize k = 0; k < d->item_count; ++k) {
        const EnumItem *it = &d->items[k]
        if (it->payload_count > 1) {
            nc_sb_printf(o, "static inline %s %s__%s(", d->name, d->name,
                         it->name)
            for (usize p = 0; p < it->payload_count; ++p) {
                if (p > 0) nc_sb_append(o, ", ")
                char pn[16]
                snprintf(pn, sizeof(pn), "_%zu", p)
                nc_em_type(e, o, it->payload_tys[p], pn)
            }
            nc_sb_printf(o, ") {\n    return (%s){ .tag = %s__Tag_%s, ",
                         d->name, d->name, it->name)
            nc_sb_printf(o, ".data.%s = { ", it->name)
            for (usize p = 0; p < it->payload_count; ++p) {
                if (p > 0) nc_sb_append(o, ", ")
                nc_sb_printf(o, "_%zu", p)
            }
            nc_sb_append(o, " } };\n}\n")
        } else if (it->payload_ty != nil) {
            nc_sb_printf(o, "static inline %s %s__%s(", d->name, d->name,
                         it->name)
            nc_em_type(e, o, it->payload_ty, "v")
            nc_sb_printf(o, ") {\n    return (%s){ .tag = %s__Tag_%s, ",
                         d->name, d->name, it->name)
            nc_sb_printf(o, ".data.%s = v };\n}\n", it->name)
        } else {
            nc_sb_printf(o, "static inline %s %s__%s(void) {\n",
                         d->name, d->name, it->name)
            nc_sb_printf(o, "    return (%s){ .tag = %s__Tag_%s };\n}\n",
                         d->name, d->name, it->name)
        }
    }
    nc_sb_append_c(o, '\n')
}

void nc_em_decl_fwd(Emitter *e) {
    StrBuf *o = &e->out
    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->type_param_count > 0) continue
            if (d->kind == .DK_STRUCT || d->kind == .DK_UNION) {
                const char *kw = (d->kind == .DK_UNION) ? "union" : "struct"
                nc_sb_printf(o, "typedef %s %s %s;\n", kw, d->name, d->name)
            } else if (d->kind == .DK_ENUM) {
                nc_sb_append(o, "typedef ")
                if (d->ty != nil) nc_em_type_plain(e, o, d->ty)
                else nc_sb_append(o, "int")
                nc_sb_printf(o, " %s;\n", d->name)
            } else if (d->kind == .DK_TYPEDEF) {
                nc_sb_append(o, "typedef ")
                nc_em_type(e, o, d->ty, d->name)
                nc_sb_append(o, ";\n")
            }
        }
    }
    for (usize i = 0; i < e->sema->mono_struct_count; ++i) {
        const AstDecl *d = e->sema->mono_structs[i]
        const char *kw = (d->kind == .DK_UNION) ? "union" : "struct"
        nc_sb_printf(o, "typedef %s %s %s;\n", kw, d->name, d->name)
    }
    nc_sb_append_c(o, '\n')
}

void nc_em_decl_bodies(Emitter *e) {
    StrBuf *o = &e->out
    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->type_param_count > 0) continue
            if (d->kind == .DK_STRUCT || d->kind == .DK_UNION) {
                nc_emit_struct_decl(e, o, d)
            } else if (d->kind == .DK_TAGGED_UNION) {
                nc_emit_tagged_union_decl(e, o, d)
            } else if (d->kind == .DK_ENUM) {
                nc_sb_append(o, "enum {\n")
                for (usize k = 0; k < d->item_count; ++k) {
                    nc_sb_printf(o, "    %s__%s", d->name, d->items[k].name)
                    if (d->items[k].val != nil) {
                        nc_sb_append(o, " = ")
                        nc_em_expr(e, o, d->items[k].val, nil)
                    }
                    nc_sb_append(o, ",\n")
                }
                nc_sb_append(o, "};\n\n")
            }
        }
    }
    for (usize i = 0; i < e->sema->mono_struct_count; ++i) {
        nc_emit_struct_decl(e, o, e->sema->mono_structs[i])
    }
}

void nc_em_errors(Emitter *e) {
    for (usize i = 0; i < e->usage->err_count; ++i) {
        if (e->extern_errors) {
            nc_sb_printf(&e->out, "extern const nc_error_info %s;\n",
                         e->usage->errors[i].c_name)
        } else {
            nc_sb_printf(&e->out,
                         "static const nc_error_info %s = { \"%s\" };\n",
                         e->usage->errors[i].c_name,
                         e->usage->errors[i].display_name)
        }
    }
    if (e->usage->err_count > 0) nc_sb_append_c(&e->out, '\n')
}

static bool nc_is_feature_define(const char *t) {
    if (t == nil) return false
    while (*t == ' ' || *t == '\t') ++t
    if (strncmp(t, "#define", 7) != 0) return false
    t += 7
    if (*t != ' ' && *t != '\t') return false
    while (*t == ' ' || *t == '\t') ++t
    return strncmp(t, "_POSIX_C_SOURCE", 15) == 0 ||
           strncmp(t, "_GNU_SOURCE", 11) == 0 ||
           strncmp(t, "_DEFAULT_SOURCE", 15) == 0
}

void nc_em_prototypes(Emitter *e) {
    StrBuf *o = &e->out
    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        e->sema->cur_file_id = af->file_id
        i32 pp_depth = 0
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->type_param_count > 0) continue
            if (d->kind == .DK_PREPROC && d->text != nil) {
                bool is_if = (strncmp(d->text, "#if", 3) == 0)
                bool is_end = (strncmp(d->text, "#endif", 6) == 0)
                if (is_if) pp_depth++
                if ((strncmp(d->text, "#include", 8) != 0 &&
                     !nc_is_feature_define(d->text)) || pp_depth > 0) {
                    nc_sb_printf(o, "%s\n", d->text)
                }
                if (is_end && pp_depth > 0) pp_depth--
                continue
            }
            if (d->kind == .DK_FUNC) {
                if (e->is_test_mode && strcmp(d->name, "main") == 0 &&
                    d->owner_type == nil) {
                    continue
                }
                nc_em_fn_sig(e, o, d)
                nc_sb_append(o, ";\n")
            } else if (d->kind == .DK_VAR) {
                if (d->is_static) nc_sb_append(o, "static ")
                if (d->is_extern) nc_sb_append(o, "extern ")
                if (d->is_thread_local) nc_sb_append(o, "_Thread_local ")
                const char *dn = (d->c_name != nil) ? d->c_name : d->name
                nc_em_type(e, o, d->ty, dn)
                if (!d->is_extern && !d->is_uninit) {
                    nc_sb_append(o, " = ")
                    if (d->init_expr != nil) {
                        if (d->ty != nil && d->ty->kind == .TY_STR &&
                            (d->init_expr->kind == .EX_STRING ||
                             d->init_expr->kind == .EX_RAW_STRING)) {
                            bool raw = (d->init_expr->kind == .EX_RAW_STRING)
                            nc_em_nc_str_lit(o, d->init_expr->text,
                                             d->init_expr->text_len, raw, true)
                        } else if (d->ty != nil && d->ty->kind == .TY_WSTR &&
                                   d->init_expr->kind == .EX_WSTRING) {
                            nc_sb_append(o, "{ ")
                            nc_em_c_str_lit(o, d->init_expr->text,
                                            d->init_expr->text_len, true)
                            nc_sb_append(o, ", sizeof(")
                            nc_em_c_str_lit(o, d->init_expr->text,
                                            d->init_expr->text_len, true)
                            nc_sb_append(o, ") / sizeof(wchar_t) - 1 }")
                        } else if (d->ty != nil && d->ty->kind == .TY_STR &&
                                   d->init_expr->kind == .EX_TERNARY &&
                                   d->init_expr->b != nil &&
                                   d->init_expr->c != nil &&
                                   d->init_expr->b->kind == .EX_STRING &&
                                   d->init_expr->c->kind == .EX_STRING) {
                            nc_sb_append(o, "{ (")
                            nc_em_expr(e, o, d->init_expr->a, nil)
                            nc_sb_append(o, ") ? (const uint8_t *)")
                            nc_em_c_str_lit(o, d->init_expr->b->text,
                                            d->init_expr->b->text_len, false)
                            nc_sb_append(o, " : (const uint8_t *)")
                            nc_em_c_str_lit(o, d->init_expr->c->text,
                                            d->init_expr->c->text_len, false)
                            nc_sb_append(o, ", (")
                            nc_em_expr(e, o, d->init_expr->a, nil)
                            nc_sb_append(o, ") ? sizeof(")
                            nc_em_c_str_lit(o, d->init_expr->b->text,
                                            d->init_expr->b->text_len, false)
                            nc_sb_append(o, ") - 1 : sizeof(")
                            nc_em_c_str_lit(o, d->init_expr->c->text,
                                            d->init_expr->c->text_len, false)
                            nc_sb_append(o, ") - 1 }")
                        } else {
                            nc_em_expr(e, o, d->init_expr, d->ty)
                        }
                    } else {
                        nc_em_zero_init(e, o, d->ty)
                    }
                }
                nc_sb_append(o, ";\n")
            } else if (d->kind == .DK_STATIC_ASSERT) {
                const char *m = (d->msg != nil) ? d->msg : "assertion"
                nc_sb_append(o, "_Static_assert(")
                nc_em_expr(e, o, d->init_expr, nil)
                nc_sb_printf(o, ", \"%s\");\n", m)
            }
        }
    }
    for (usize i = 0; i < e->sema->mono_func_count; ++i) {
        nc_em_fn_sig(e, o, e->sema->mono_funcs[i])
        nc_sb_append(o, ";\n")
    }
    nc_sb_append_c(o, '\n')
}

bool nc_emit_unit_c(Arena *arena, DiagEngine *diag, StdUsage *usage,
                    LoadedUnit *unit, Sema *sema, bool is_test_mode,
                    bool no_bounds_check, StrBuf *out) {
    Emitter e = {0}
    e.arena = arena
    e.diag = diag
    e.usage = usage
    e.unit = unit
    e.sema = sema
    e.is_test_mode = is_test_mode
    e.no_bounds_check = no_bounds_check
    e.emit_lines = true
    e.cur_file_id = 0xFFFFFFFF
    nc_sb_init(&e.out)
    nc_sb_reserve(&e.out, 16384)
    nc_sb_init(&e.pre)
    nc_sb_init(&e.post)

    nc_em_prepare_usage(arena, usage)

    if (is_test_mode) {
        static const char *const TINC[7] = {
            "#ifndef _WIN32",
            "#define _POSIX_C_SOURCE 200809L",
            "#include <sys/wait.h>",
            "#include <unistd.h>",
            "#else",
            "#include <windows.h>",
            "#endif"
        }
        nc_em_lines(&e.out, TINC, 7)
    }
    for (usize fi = 0; fi < unit->file_count; ++fi) {
        const AstFile *af = &unit->files[fi]
        i32 pp_depth = 0
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->kind == .DK_PREPROC && d->text != nil) {
                if (strncmp(d->text, "#if", 3) == 0) pp_depth++
                else if (strncmp(d->text, "#endif", 6) == 0 && pp_depth > 0) {
                    pp_depth--
                } else if (pp_depth == 0 && nc_is_feature_define(d->text)) {
                    if (is_test_mode &&
                        strstr(d->text, "_POSIX_C_SOURCE") != nil) {
                        continue
                    }
                    nc_sb_printf(&e.out, "%s\n", d->text)
                }
            }
        }
    }
    nc_sb_append(&e.out, "/* Generated by neoc — ISO C11 */\n")
    for (u32 b = 1; b <= (1 << 19); b = b << 1) {
        if ((usage->headers & b) != 0) {
            if (b == NC_STD_PTHREAD) {
                nc_sb_append(&e.out, "#ifndef _WIN32\n")
                nc_sb_append(&e.out, "#include <pthread.h>\n#endif\n")
            } else {
                nc_sb_printf(&e.out, "#include <%s>\n", nc_std_header_name(b))
            }
        }
    }
    for (usize i = 0; i < usage->ext_count; ++i) {
        const ExtInclude *inc = &usage->ext_includes[i]
        char q1 = inc->is_angle ? '<' : '"'
        char q2 = inc->is_angle ? '>' : '"'
        nc_sb_printf(&e.out, "#include %c%s%c\n", q1, inc->path, q2)
    }
    for (usize fi = 0; fi < unit->file_count; ++fi) {
        const AstFile *af = &unit->files[fi]
        i32 pp_depth = 0
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->kind == .DK_PREPROC && d->text != nil) {
                if (strncmp(d->text, "#if", 3) == 0) pp_depth++
                else if (strncmp(d->text, "#endif", 6) == 0 && pp_depth > 0) {
                    pp_depth--
                } else if (pp_depth == 0 &&
                           strncmp(d->text, "#include", 8) == 0) {
                    nc_sb_printf(&e.out, "%s\n", d->text)
                }
            }
        }
    }
    nc_sb_append_c(&e.out, '\n')

    if (no_bounds_check) {
        nc_sb_append(&e.out, "#define NEOC_NO_BOUNDS_CHECK 1\n\n")
    }
    nc_em_decl_fwd(&e)
    nc_em_runtime_core(&e)
    nc_em_decl_bodies(&e)
    nc_em_runtime_post(&e)
    nc_em_maps(&e)
    nc_em_prototypes(&e)

    for (usize i = 0; i < e.sema->mono_func_count; ++i) {
        AstDecl *d = e.sema->mono_funcs[i]
        e.sema->cur_file_id = d->file_id
        e.cur_fn = d
        e.defer_top = nil
        nc_em_line(&e, d->loc)
        nc_em_fn_sig(&e, &e.out, d)
        nc_sb_append(&e.out, "\n")
        nc_em_stmt(&e, d->body)
        nc_sb_append_c(&e.out, '\n')
        e.cur_fn = nil
    }

    for (usize fi = 0; fi < unit->file_count; ++fi) {
        const AstFile *af = &unit->files[fi]
        e.cur_file_path = af->path
        e.sema->cur_file_id = af->file_id
        for (usize di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di]
            if (d->kind != .DK_FUNC || d->body == nil ||
                d->type_param_count > 0) {
                continue
            }
            if (is_test_mode && strcmp(d->name, "main") == 0 &&
                d->owner_type == nil) {
                continue
            }
            e.cur_fn = d
            e.defer_top = nil
            nc_em_line(&e, d->loc)
            nc_em_fn_sig(&e, &e.out, d)
            nc_sb_append(&e.out, "\n")
            nc_em_stmt(&e, d->body)
            nc_sb_append_c(&e.out, '\n')
            e.cur_fn = nil
        }
    }

    if (is_test_mode) {
        nc_em_emit_test_runner(&e)
    } else if (usage->has_str_args_main) {
        static const char *const WRAP[12] = {
            "int main(int argc, char **argv) {",
            "    nc_str args_buf[argc > 0 ? argc : 1];",
            "    for (int i = 0; i < argc; ++i) {",
            "        size_t n = 0; while (argv[i][n]) ++n;",
            "        args_buf[i].ptr = (const uint8_t *)argv[i];",
            "        args_buf[i].len = n;",
            "        args_buf[i].cap = 0;",
            "    }",
            "    return __nc_user_main((nc_slice_c_str){ args_buf, ",
            "        (size_t)argc });",
            "}"
        }
        nc_em_lines(&e.out, WRAP, 11)
    }

    *out = e.out
    nc_sb_free(&e.post)
    nc_sb_free(&e.pre)
    return diag->error_count == 0
}
