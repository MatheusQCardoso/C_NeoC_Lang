#include "emit/emit.h"

#include <string.h>

void em_line(Emitter *e, SourceLoc loc)
{
    if (!e->emit_lines || loc.line == 0u) return;
    const char *path = (loc.file_id < e->diag->file_count)
                           ? e->diag->files[loc.file_id].path
                           : e->cur_file_path;
    if (loc.file_id == e->cur_file_id && loc.line == e->cur_line) return;
    e->cur_file_id = loc.file_id;
    e->cur_line = loc.line;
    sb_printf(&e->out, "#line %u \"%s\"\n", loc.line, path ? path : "");
}

void em_indent(Emitter *e, StrBuf *sb)
{
    static const char SPACES[65] =
        "                                                                ";
    int n = e->indent;
    while (n >= 16) { sb_append_n(sb, SPACES, 64u); n -= 16; }
    if (n > 0) sb_append_n(sb, SPACES, (size_t)n * 4u);
}

const char *em_tmp(Emitter *e, const char *prefix)
{
    char buf[48];
    int n = snprintf(buf, sizeof(buf), "__nc_%s_%d", prefix, e->tmp_id++);
    if (n < 0) n = 0;
    if ((size_t)n >= sizeof(buf)) n = (int)(sizeof(buf) - 1u);
    return arena_strdup(e->arena, buf, (size_t)n);
}

void em_fn_sig(Emitter *e, StrBuf *o, const AstDecl *d)
{
    bool is_user_main = (!e->extern_errors && d->c_name &&
                         strcmp(d->c_name, "__nc_user_main") == 0);
    if ((d->is_static && (!d->owner_type || d->is_inline)) || is_user_main) {
        sb_append(o, "static ");
    }
    if (d->is_extern) sb_append(o, "extern ");
    if (d->is_inline) sb_append(o, "inline ");

    StrBuf sig;
    sb_init(&sig);
    sb_printf(&sig, "%s(", d->c_name ? d->c_name : d->name);

    bool any_p = false;
    if (d->owner_type) {
        if (d->owner_ty) {
            em_type(e, &sig, d->owner_ty, "self");
        } else {
            if (d->is_method_const) sb_append(&sig, "const ");
            sb_printf(&sig, "%s *self", d->owner_type);
        }
        any_p = true;
    }
    for (size_t i = 0; i < d->param_count; ++i) {
        if (any_p) sb_append(&sig, ", ");
        const char *pn = d->params[i].name;
        if (pn && pn[0] == '_' && pn[1] == '\0') {
            char up[32];
            snprintf(up, sizeof(up), "__nc_up_%zu", i);
            em_type(e, &sig, d->params[i].ty, up);
        } else {
            em_type(e, &sig, d->params[i].ty, pn);
        }
        any_p = true;
    }
    if (d->is_c_varargs) {
        if (any_p) sb_append(&sig, ", ");
        sb_append(&sig, "...");
        any_p = true;
    }
    if (!any_p) sb_append(&sig, "void");
    sb_append_c(&sig, ')');

    if (d->ty && d->ty->kind == TY_RESULT) {
        sb_printf(o, "%s %s", em_res_name(e, d->ty->base), sb_cstr(&sig));
    } else if (strcmp(d->name, "main") == 0 && !d->owner_type &&
               !e->usage->has_str_args_main) {
        sb_printf(o, "int %s", sb_cstr(&sig));
    } else if (d->ty && d->ty->kind == TY_STR) {
        sb_printf(o, "nc_str %s", sb_cstr(&sig));
    } else {
        em_type(e, o, d->ty, sb_cstr(&sig));
    }
    sb_free(&sig);
}

static void emit_struct_decl(Emitter *e, StrBuf *o, const AstDecl *d)
{
    if (d->is_opaque) return;
    const char *kw = (d->kind == DK_UNION) ? "union" : "struct";
    sb_printf(o, "%s %s%s {\n", kw,
              d->is_packed ? "NC_PACKED " : "", d->name);
    for (size_t k = 0; k < d->field_count; ++k) {
        sb_append(o, "    ");
        if (d->fields[k].align_type) {
            sb_append(o, "_Alignas(");
            em_type_plain(e, o, d->fields[k].align_type);
            sb_append(o, ") ");
        } else if (d->fields[k].align_expr) {
            sb_append(o, "_Alignas(");
            em_expr(e, o, d->fields[k].align_expr, NULL);
            sb_append(o, ") ");
        } else if (k == 0u && d->align_expr) {
            sb_append(o, "_Alignas(");
            em_expr(e, o, d->align_expr, NULL);
            sb_append(o, ") ");
        }
        em_type(e, o, d->fields[k].ty, d->fields[k].name);
        if (d->fields[k].bit_width) {
            sb_append(o, " : ");
            em_expr(e, o, d->fields[k].bit_width, NULL);
        }
        sb_append(o, ";\n");
    }
    sb_append(o, "};\n\n");
}

static void emit_tagged_union_decl(Emitter *e, StrBuf *o, const AstDecl *d)
{
    sb_printf(o, "typedef enum {\n");
    for (size_t k = 0; k < d->item_count; ++k) {
        sb_printf(o, "    %s__Tag_%s,\n", d->name, d->items[k].name);
    }
    sb_printf(o, "} %s__Tag;\n", d->name);
    sb_printf(o, "typedef struct %s {\n    %s__Tag tag;\n", d->name, d->name);
    bool any_pl = false;
    for (size_t k = 0; k < d->item_count; ++k) {
        if (d->items[k].payload_ty) any_pl = true;
    }
    if (any_pl) {
        sb_append(o, "    union {\n");
        for (size_t k = 0; k < d->item_count; ++k) {
            const EnumItem *it = &d->items[k];
            if (it->payload_count > 1u) {
                sb_append(o, "        struct { ");
                for (size_t p = 0; p < it->payload_count; ++p) {
                    char fn[16];
                    snprintf(fn, sizeof(fn), "_%zu", p);
                    em_type(e, o, it->payload_tys[p], fn);
                    sb_append(o, "; ");
                }
                sb_printf(o, "} %s;\n", it->name);
            } else if (it->payload_ty) {
                sb_append(o, "        ");
                em_type(e, o, it->payload_ty, it->name);
                sb_append(o, ";\n");
            }
        }
        sb_append(o, "    } data;\n");
    }
    sb_printf(o, "} %s;\n", d->name);
    for (size_t k = 0; k < d->item_count; ++k) {
        const EnumItem *it = &d->items[k];
        if (it->payload_count > 1u) {
            sb_printf(o, "static inline %s %s__%s(", d->name, d->name,
                      it->name);
            for (size_t p = 0; p < it->payload_count; ++p) {
                if (p > 0u) sb_append(o, ", ");
                char pn[16];
                snprintf(pn, sizeof(pn), "_%zu", p);
                em_type(e, o, it->payload_tys[p], pn);
            }
            sb_printf(o, ") {\n    return (%s){ .tag = %s__Tag_%s, "
                      ".data.%s = { ", d->name, d->name, it->name, it->name);
            for (size_t p = 0; p < it->payload_count; ++p) {
                if (p > 0u) sb_append(o, ", ");
                sb_printf(o, "_%zu", p);
            }
            sb_append(o, " } };\n}\n");
        } else if (it->payload_ty) {
            sb_printf(o, "static inline %s %s__%s(", d->name, d->name,
                      it->name);
            em_type(e, o, it->payload_ty, "v");
            sb_printf(o,
                      ") {\n    return (%s){ .tag = %s__Tag_%s, "
                      ".data.%s = v };\n}\n",
                      d->name, d->name, it->name, it->name);
        } else {
            sb_printf(o,
                      "static inline %s %s__%s(void) {\n"
                      "    return (%s){ .tag = %s__Tag_%s };\n}\n",
                      d->name, d->name, it->name, d->name, d->name, it->name);
        }
    }
    sb_append_c(o, '\n');
}

void em_decl_fwd(Emitter *e)
{
    StrBuf *o = &e->out;
    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di];
            if (d->type_param_count > 0u) continue;
            if (d->kind == DK_STRUCT || d->kind == DK_UNION) {
                const char *kw = (d->kind == DK_UNION) ? "union" : "struct";
                sb_printf(o, "typedef %s %s %s;\n", kw, d->name, d->name);
            } else if (d->kind == DK_ENUM) {
                sb_append(o, "typedef ");
                if (d->ty) em_type_plain(e, o, d->ty);
                else sb_append(o, "int");
                sb_printf(o, " %s;\n", d->name);
            } else if (d->kind == DK_TYPEDEF) {
                sb_append(o, "typedef ");
                em_type(e, o, d->ty, d->name);
                sb_append(o, ";\n");
            }
        }
    }
    for (size_t i = 0; i < e->sema->mono_struct_count; ++i) {
        const AstDecl *d = e->sema->mono_structs[i];
        const char *kw = (d->kind == DK_UNION) ? "union" : "struct";
        sb_printf(o, "typedef %s %s %s;\n", kw, d->name, d->name);
    }
    sb_append_c(o, '\n');
}

void em_decl_bodies(Emitter *e)
{
    StrBuf *o = &e->out;
    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di];
            if (d->type_param_count > 0u) continue;
            if (d->kind == DK_STRUCT || d->kind == DK_UNION) {
                emit_struct_decl(e, o, d);
            } else if (d->kind == DK_TAGGED_UNION) {
                emit_tagged_union_decl(e, o, d);
            } else if (d->kind == DK_ENUM) {
                sb_append(o, "enum {\n");
                for (size_t k = 0; k < d->item_count; ++k) {
                    sb_printf(o, "    %s__%s", d->name, d->items[k].name);
                    if (d->items[k].val) {
                        sb_append(o, " = ");
                        em_expr(e, o, d->items[k].val, NULL);
                    }
                    sb_append(o, ",\n");
                }
                sb_append(o, "};\n\n");
            }
        }
    }
    for (size_t i = 0; i < e->sema->mono_struct_count; ++i) {
        emit_struct_decl(e, o, e->sema->mono_structs[i]);
    }
}

void em_errors(Emitter *e)
{
    for (size_t i = 0; i < e->usage->err_count; ++i) {
        if (e->extern_errors) {
            sb_printf(&e->out, "extern const nc_error_info %s;\n",
                      e->usage->errors[i].c_name);
        } else {
            sb_printf(&e->out,
                      "static const nc_error_info %s = { \"%s\" };\n",
                      e->usage->errors[i].c_name,
                      e->usage->errors[i].display_name);
        }
    }
    if (e->usage->err_count > 0u) sb_append_c(&e->out, '\n');
}

void em_prototypes(Emitter *e)
{
    StrBuf *o = &e->out;
    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        int pp_depth = 0;
        for (size_t di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di];
            if (d->type_param_count > 0u) continue;
            if (d->kind == DK_PREPROC && d->text) {
                bool is_if = (strncmp(d->text, "#if", 3) == 0);
                bool is_end = (strncmp(d->text, "#endif", 6) == 0);
                if (is_if) pp_depth++;
                if (strncmp(d->text, "#include", 8) != 0 || pp_depth > 0) {
                    sb_printf(o, "%s\n", d->text);
                }
                if (is_end && pp_depth > 0) pp_depth--;
                continue;
            }
            if (d->kind == DK_FUNC) {
                if (e->is_test_mode && strcmp(d->name, "main") == 0 &&
                    !d->owner_type) {
                    continue;
                }
                em_fn_sig(e, o, d);
                sb_append(o, ";\n");
            } else if (d->kind == DK_VAR) {
                if (d->is_static) sb_append(o, "static ");
                if (d->is_extern) sb_append(o, "extern ");
                if (d->is_thread_local) sb_append(o, "_Thread_local ");
                em_type(e, o, d->ty, d->c_name ? d->c_name : d->name);
                if (!d->is_extern) {
                    if (!d->is_uninit) {
                        sb_append(o, " = ");
                        if (d->init_expr) {
                            if (d->ty && d->ty->kind == TY_STR &&
                                (d->init_expr->kind == EX_STRING ||
                                 d->init_expr->kind == EX_RAW_STRING)) {
                                sb_append(o, "{ (const uint8_t *)");
                                if (d->init_expr->kind == EX_RAW_STRING) {
                                    em_raw_str_lit(o, d->init_expr->text,
                                                   d->init_expr->text_len);
                                } else {
                                    em_c_str_lit(o, d->init_expr->text,
                                                 d->init_expr->text_len,
                                                 false);
                                }
                                sb_append(o, ", sizeof(");
                                if (d->init_expr->kind == EX_RAW_STRING) {
                                    em_raw_str_lit(o, d->init_expr->text,
                                                   d->init_expr->text_len);
                                } else {
                                    em_c_str_lit(o, d->init_expr->text,
                                                 d->init_expr->text_len,
                                                 false);
                                }
                                sb_append(o, ") - 1 }");
                            } else if (d->ty && d->ty->kind == TY_WSTR &&
                                       d->init_expr->kind == EX_WSTRING) {
                                sb_append(o, "{ ");
                                em_c_str_lit(o, d->init_expr->text,
                                             d->init_expr->text_len, true);
                                sb_append(o, ", sizeof(");
                                em_c_str_lit(o, d->init_expr->text,
                                             d->init_expr->text_len, true);
                                sb_append(o, ") / sizeof(wchar_t) - 1 }");
                            } else if (d->ty && d->ty->kind == TY_STR &&
                                       d->init_expr->kind == EX_TERNARY &&
                                       d->init_expr->b &&
                                       d->init_expr->c &&
                                       d->init_expr->b->kind == EX_STRING &&
                                       d->init_expr->c->kind == EX_STRING) {
                                sb_append(o, "{ (");
                                em_expr(e, o, d->init_expr->a, NULL);
                                sb_append(o, ") ? (const uint8_t *)");
                                em_c_str_lit(o, d->init_expr->b->text,
                                             d->init_expr->b->text_len,
                                             false);
                                sb_append(o, " : (const uint8_t *)");
                                em_c_str_lit(o, d->init_expr->c->text,
                                             d->init_expr->c->text_len,
                                             false);
                                sb_append(o, ", (");
                                em_expr(e, o, d->init_expr->a, NULL);
                                sb_append(o, ") ? sizeof(");
                                em_c_str_lit(o, d->init_expr->b->text,
                                             d->init_expr->b->text_len,
                                             false);
                                sb_append(o, ") - 1 : sizeof(");
                                em_c_str_lit(o, d->init_expr->c->text,
                                             d->init_expr->c->text_len,
                                             false);
                                sb_append(o, ") - 1 }");
                            } else {
                                em_expr(e, o, d->init_expr, d->ty);
                            }
                        } else {
                            em_zero_init(e, o, d->ty);
                        }
                    }
                }
                sb_append(o, ";\n");
            } else if (d->kind == DK_STATIC_ASSERT) {
                sb_append(o, "_Static_assert(");
                em_expr(e, o, d->init_expr, NULL);
                sb_printf(o, ", \"%s\");\n", d->msg ? d->msg : "assertion");
            }
        }
    }
    for (size_t i = 0; i < e->sema->mono_func_count; ++i) {
        em_fn_sig(e, o, e->sema->mono_funcs[i]);
        sb_append(o, ";\n");
    }
    sb_append_c(o, '\n');
}

void em_prepare_usage(Arena *arena, StdUsage *usage)
{
    if (usage->rt_str_own) {
        usage->headers |= STD_STDIO | STD_STDLIB | STD_STDINT | STD_STDDEF |
                          STD_STRING | STD_STDBOOL;
        usage->rt_str = true;
        usage->rt_trap = true;
    }
    if (usage->rt_str_fmt) usage->headers |= STD_STDARG;
    if (usage->rt_trap || usage->rt_bounds)
        usage->headers |= STD_STDIO | STD_STDLIB;
    for (size_t i = 0; i < usage->map_count; ++i) {
        const AstType *kt = usage->maps[i].k_ty;
        if (kt && kt->kind == TY_STR) usage->rt_str_eq = true;
        if (kt && kt->kind == TY_WSTR) usage->rt_wstr_eq = true;
    }
    if (usage->rt_str_eq || usage->rt_wstr_eq || usage->rt_wstr_sw)
        usage->headers |= STD_STRING | STD_STDBOOL;
    if (usage->rt_utf8) {
        usage->headers |= STD_STDINT | STD_WCHAR | STD_STDDEF;
        AstType *u8t = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *wct = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *stt = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *wst = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        u8t->kind = TY_U8;
        wct->kind = TY_WCHAR;
        stt->kind = TY_STR;
        wst->kind = TY_WSTR;
        std_req_slice(usage, arena, u8t);
        std_req_slice(usage, arena, wct);
        std_req_result(usage, arena, stt);
        std_req_result(usage, arena, wst);
        std_req_error(usage, arena, "NC_ERR_EmptyError", "EmptyError");
    }
    if (usage->rt_to_cstr) {
        usage->headers |= STD_STDINT | STD_STDDEF | STD_STRING;
        usage->rt_str = true;
        AstType *u8t = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *ct = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        AstType *cpt = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        u8t->kind = TY_U8;
        ct->kind = TY_CHAR;
        ct->is_const = true;
        cpt->kind = TY_PTR;
        cpt->base = ct;
        std_req_slice(usage, arena, u8t);
        std_req_result(usage, arena, cpt);
        std_req_error(usage, arena, "NC_ERR_EmptyError", "EmptyError");
    }
    if (usage->rt_fmt) {
        usage->headers |= STD_STDIO | STD_STDINT | STD_STDDEF;
        AstType *u8t = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        u8t->kind = TY_U8;
        std_req_slice(usage, arena, u8t);
    }
    if (usage->rt_wfmt) {
        usage->headers |= STD_WCHAR | STD_STDDEF;
        AstType *wct = (AstType *)arena_alloc_zero(arena, sizeof(AstType));
        wct->kind = TY_WCHAR;
        std_req_slice(usage, arena, wct);
    }
    if (usage->rt_sat_mask) usage->headers |= STD_STDINT;
    if (usage->rt_sort) usage->headers |= STD_STDLIB;
    if (usage->rt_bsearch) usage->headers |= STD_STDDEF;
    if (usage->rt_typeinfo) {
        usage->headers |= STD_STDINT | STD_STDDEF;
        usage->rt_str = true;
    }
    if (usage->map_count > 0u) {
        usage->headers |= STD_STDLIB | STD_STDINT | STD_STDDEF |
                          STD_STRING | STD_STDBOOL;
        usage->rt_trap = true;
    }
}

bool emit_unit_c(Arena *arena, DiagEngine *diag, StdUsage *usage,
                 LoadedUnit *unit, Sema *sema, bool is_test_mode,
                 bool no_bounds_check, StrBuf *out)
{
    Emitter e;
    memset(&e, 0, sizeof(e));
    e.arena = arena;
    e.diag = diag;
    e.usage = usage;
    e.unit = unit;
    e.sema = sema;
    e.is_test_mode = is_test_mode;
    e.no_bounds_check = no_bounds_check;
    e.emit_lines = true;
    e.cur_file_id = (uint32_t)-1;
    sb_init(&e.out);
    sb_reserve(&e.out, 16384u);
    sb_init(&e.pre);
    sb_init(&e.post);

    em_prepare_usage(arena, usage);

    if (is_test_mode) {
        sb_append(&e.out,
            "#ifndef _WIN32\n"
            "#define _POSIX_C_SOURCE 200809L\n"
            "#include <sys/wait.h>\n"
            "#include <unistd.h>\n"
            "#else\n"
            "#include <windows.h>\n"
            "#endif\n");
    }
    sb_append(&e.out, "/* Generated by neoc — ISO C11 */\n");
    for (uint32_t b = 1u; b <= (1u << 19); b <<= 1) {
        if (usage->headers & b) {
            if (b == STD_PTHREAD) {
                sb_append(&e.out,
                    "#ifndef _WIN32\n#include <pthread.h>\n#endif\n");
            } else {
                sb_printf(&e.out, "#include <%s>\n", std_header_name(b));
            }
        }
    }
    for (size_t i = 0; i < usage->ext_count; ++i) {
        const ExtInclude *inc = &usage->ext_includes[i];
        sb_printf(&e.out, "#include %c%s%c\n",
                  inc->is_angle ? '<' : '"', inc->path,
                  inc->is_angle ? '>' : '"');
    }
    for (size_t fi = 0; fi < unit->file_count; ++fi) {
        const AstFile *af = &unit->files[fi];
        int pp_depth = 0;
        for (size_t di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di];
            if (d->kind == DK_PREPROC && d->text) {
                if (strncmp(d->text, "#if", 3) == 0) pp_depth++;
                else if (strncmp(d->text, "#endif", 6) == 0 && pp_depth > 0) {
                    pp_depth--;
                } else if (pp_depth == 0 &&
                           strncmp(d->text, "#include", 8) == 0) {
                    sb_printf(&e.out, "%s\n", d->text);
                }
            }
        }
    }
    sb_append_c(&e.out, '\n');

    if (no_bounds_check) {
        sb_append(&e.out, "#define NEOC_NO_BOUNDS_CHECK 1\n\n");
    }
    em_decl_fwd(&e);
    em_runtime_core(&e);
    em_decl_bodies(&e);
    em_runtime_post(&e);
    em_maps(&e);
    em_prototypes(&e);

    for (size_t i = 0; i < e.sema->mono_func_count; ++i) {
        AstDecl *d = e.sema->mono_funcs[i];
        e.cur_fn = d;
        e.defer_top = NULL;
        em_line(&e, d->loc);
        em_fn_sig(&e, &e.out, d);
        sb_append(&e.out, "\n");
        em_stmt(&e, d->body);
        sb_append_c(&e.out, '\n');
        e.cur_fn = NULL;
    }

    for (size_t fi = 0; fi < unit->file_count; ++fi) {
        const AstFile *af = &unit->files[fi];
        e.cur_file_path = af->path;
        for (size_t di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di];
            if (d->kind != DK_FUNC || !d->body || d->type_param_count > 0u) {
                continue;
            }
            if (is_test_mode && strcmp(d->name, "main") == 0 &&
                !d->owner_type) {
                continue;
            }
            e.cur_fn = d;
            e.defer_top = NULL;
            em_line(&e, d->loc);
            em_fn_sig(&e, &e.out, d);
            sb_append(&e.out, "\n");
            em_stmt(&e, d->body);
            sb_append_c(&e.out, '\n');
            e.cur_fn = NULL;
        }
    }

    if (is_test_mode) {
        em_emit_test_runner(&e);
    } else if (usage->has_str_args_main) {
        sb_append(&e.out,
            "int main(int argc, char **argv) {\n"
            "    nc_str args_buf[argc > 0 ? argc : 1];\n"
            "    for (int i = 0; i < argc; ++i) {\n"
            "        size_t n = 0; while (argv[i][n]) ++n;\n"
            "        args_buf[i].ptr = (const uint8_t *)argv[i];\n"
            "        args_buf[i].len = n;\n"
            "        args_buf[i].cap = 0;\n"
            "    }\n"
            "    return __nc_user_main((nc_slice_c_str){ args_buf, "
            "(size_t)argc });\n"
            "}\n");
    }

    *out = e.out;
    sb_free(&e.post);
    sb_free(&e.pre);
    return diag->error_count == 0u;
}
