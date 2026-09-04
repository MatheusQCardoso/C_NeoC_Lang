#include "emit/emit.h"

#include <string.h>

const char *em_slice_name(Emitter *e, const AstType *elem)
{
    return std_req_slice_cname(e->usage, e->arena, elem);
}

const char *em_res_name(Emitter *e, const AstType *val_ty)
{
    return std_req_result_cname(e->usage, e->arena, val_ty);
}

static void write_prim(StrBuf *sb, TypeKind k)
{
    switch (k) {
        case TY_VOID:    sb_append(sb, "void"); break;
        case TY_BOOL:    sb_append(sb, "bool"); break;
        case TY_CHAR:    sb_append(sb, "char"); break;
        case TY_SCHAR:   sb_append(sb, "signed char"); break;
        case TY_UCHAR:   sb_append(sb, "unsigned char"); break;
        case TY_SHORT:   sb_append(sb, "short"); break;
        case TY_USHORT:  sb_append(sb, "unsigned short"); break;
        case TY_INT:     sb_append(sb, "int"); break;
        case TY_UINT:    sb_append(sb, "unsigned int"); break;
        case TY_LONG:    sb_append(sb, "long"); break;
        case TY_ULONG:   sb_append(sb, "unsigned long"); break;
        case TY_LLONG:   sb_append(sb, "long long"); break;
        case TY_ULLONG:  sb_append(sb, "unsigned long long"); break;
        case TY_I8:      sb_append(sb, "int8_t"); break;
        case TY_I16:     sb_append(sb, "int16_t"); break;
        case TY_I32:     sb_append(sb, "int32_t"); break;
        case TY_I64:     sb_append(sb, "int64_t"); break;
        case TY_U8:      sb_append(sb, "uint8_t"); break;
        case TY_U16:     sb_append(sb, "uint16_t"); break;
        case TY_U32:     sb_append(sb, "uint32_t"); break;
        case TY_U64:     sb_append(sb, "uint64_t"); break;
        case TY_ISIZE:   sb_append(sb, "ptrdiff_t"); break;
        case TY_USIZE:   sb_append(sb, "size_t"); break;
        case TY_F32:     sb_append(sb, "float"); break;
        case TY_F64:     sb_append(sb, "double"); break;
        case TY_LDOUBLE: sb_append(sb, "long double"); break;
        case TY_WCHAR:   sb_append(sb, "wchar_t"); break;
        case TY_STR:     sb_append(sb, "nc_str"); break;
        case TY_WSTR:    sb_append(sb, "nc_wstr"); break;
        case TY_ERROR:   sb_append(sb, "nc_error"); break;
        default:         sb_append(sb, "int"); break;
    }
}

void em_type_plain(Emitter *e, StrBuf *sb, const AstType *ty)
{
    em_type(e, sb, ty, NULL);
}

void em_type(Emitter *e, StrBuf *sb, const AstType *ty, const char *name)
{
    if (!ty) {
        sb_append(sb, "void");
        if (name) { sb_append_c(sb, ' '); sb_append(sb, name); }
        return;
    }
    if (ty->kind == TY_MAP) {
        sb_append(sb, em_map_name(e, ty));
        if (name) { sb_append_c(sb, ' '); sb_append(sb, name); }
        return;
    }
    if (ty->kind == TY_TYPEOF && ty->base) {
        em_type(e, sb, ty->base, name);
        return;
    }
    if (ty->kind == TY_FN) {
        em_type_plain(e, sb, ty->base);
        sb_append(sb, ty->is_const ? " (*const " : " (*");
        if (name) sb_append(sb, name);
        sb_append(sb, ")(");
        if (ty->param_count == 0u) {
            sb_append(sb, "void");
        } else {
            for (size_t i = 0; i < ty->param_count; ++i) {
                if (i > 0u) sb_append(sb, ", ");
                em_type_plain(e, sb, ty->params[i]);
            }
        }
        sb_append_c(sb, ')');
        return;
    }
    if (ty->kind == TY_ARRAY) {
        const AstType *cur = ty;
        const AstExpr *lens[16];
        size_t lcnt = 0u;
        while (cur && cur->kind == TY_ARRAY && lcnt < 16u) {
            lens[lcnt++] = cur->array_len;
            cur = cur->base;
        }
        StrBuf dims;
        sb_init(&dims);
        if (name) sb_append(&dims, name);
        for (size_t i = lcnt; i > 0u; --i) {
            sb_append_c(&dims, '[');
            if (lens[i - 1u]) {
                em_expr(e, &dims, lens[i - 1u], NULL);
            }
            sb_append_c(&dims, ']');
        }
        em_type(e, sb, cur, sb_cstr(&dims));
        sb_free(&dims);
        return;
    }
    if (ty->kind == TY_PTR) {
        em_type_plain(e, sb, ty->base);
        sb_append(sb, " *");
        if (ty->is_const) sb_append(sb, "const ");
        if (ty->is_volatile) sb_append(sb, "volatile ");
        if (ty->is_restrict) sb_append(sb, "restrict ");
        if (name) sb_append(sb, name);
        return;
    }
    if (ty->kind == TY_SLICE) {
        sb_append(sb, em_slice_name(e, ty->base));
        if (name) { sb_append_c(sb, ' '); sb_append(sb, name); }
        return;
    }
    if (ty->kind == TY_RESULT) {
        sb_append(sb, em_res_name(e, ty->base));
        if (name) { sb_append_c(sb, ' '); sb_append(sb, name); }
        return;
    }

    if (ty->is_const) sb_append(sb, "const ");
    if (ty->is_volatile) sb_append(sb, "volatile ");
    if (ty->is_atomic) sb_append(sb, "_Atomic ");
    if (ty->kind == TY_NAMED) {
        if (ty->c_tag != 0u && ty->name && !s_lookup_type(e->sema, ty->name)) {
            sb_append(sb, ty->c_tag == 1u ? "struct "
                        : (ty->c_tag == 2u ? "union " : "enum "));
        }
        sb_append(sb, ty->name ? ty->name : "int");
    } else {
        write_prim(sb, ty->kind);
    }
    if (ty->is_complex) sb_append(sb, " _Complex");
    if (name) {
        sb_append_c(sb, ' ');
        sb_append(sb, name);
    }
}

void em_zero_init(Emitter *e, StrBuf *sb, const AstType *ty)
{
    (void)e;
    if (!ty) { sb_append(sb, "0"); return; }
    switch (ty->kind) {
        case TY_ARRAY:
        case TY_SLICE:
        case TY_STR:
        case TY_WSTR:
        case TY_NAMED:
        case TY_RESULT:
        case TY_MAP:
            sb_append(sb, "{0}");
            break;
        case TY_PTR:
        case TY_FN:
        case TY_ERROR:
            sb_append(sb, "NULL");
            break;
        default:
            sb_append(sb, "0");
            break;
    }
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

static void visit_body_decl(Emitter *e, size_t idx, const AstDecl **all,
                            uint8_t *vis, size_t n);

static void visit_body_ty(Emitter *e, const AstType *ty, const AstDecl **all,
                          uint8_t *vis, size_t n)
{
    while (ty && ty->kind == TY_ARRAY) ty = ty->base;
    if (!ty || ty->kind != TY_NAMED || !ty->name) return;
    for (size_t j = 0; j < n; ++j) {
        if (all[j]->name && strcmp(all[j]->name, ty->name) == 0) {
            if (vis[j] == 0u) visit_body_decl(e, j, all, vis, n);
            break;
        }
    }
}

static void visit_body_decl(Emitter *e, size_t idx, const AstDecl **all,
                            uint8_t *vis, size_t n)
{
    if (vis[idx] != 0u) return;
    vis[idx] = 1u;
    const AstDecl *d = all[idx];
    if (d->kind == DK_STRUCT || d->kind == DK_UNION) {
        for (size_t k = 0; k < d->field_count; ++k) {
            visit_body_ty(e, d->fields[k].ty, all, vis, n);
        }
        emit_struct_decl(e, &e->out, d);
    } else if (d->kind == DK_TAGGED_UNION) {
        for (size_t k = 0; k < d->item_count; ++k) {
            const EnumItem *it = &d->items[k];
            if (it->payload_count > 1u) {
                for (size_t p = 0; p < it->payload_count; ++p) {
                    visit_body_ty(e, it->payload_tys[p], all, vis, n);
                }
            } else if (it->payload_ty) {
                visit_body_ty(e, it->payload_ty, all, vis, n);
            }
        }
        emit_tagged_union_decl(e, &e->out, d);
    }
    vis[idx] = 2u;
}

void em_decl_bodies(Emitter *e)
{
    StrBuf *o = &e->out;
    size_t n = 0u;
    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di];
            if (d->type_param_count > 0u) continue;
            if (d->kind == DK_ENUM) {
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
            } else if (d->kind == DK_STRUCT || d->kind == DK_UNION ||
                       d->kind == DK_TAGGED_UNION) {
                n++;
            }
        }
    }
    n += e->sema->mono_struct_count;
    if (n == 0u) return;
    const AstDecl **all = (const AstDecl **)arena_alloc(
        e->arena, n * sizeof(const AstDecl *));
    uint8_t *vis = (uint8_t *)arena_alloc(e->arena, n);
    memset(vis, 0, n);
    size_t pos = 0u;
    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di];
            if (d->type_param_count > 0u) continue;
            if (d->kind == DK_STRUCT || d->kind == DK_UNION ||
                d->kind == DK_TAGGED_UNION) {
                all[pos++] = d;
            }
        }
    }
    for (size_t i = 0; i < e->sema->mono_struct_count; ++i) {
        all[pos++] = e->sema->mono_structs[i];
    }
    for (size_t i = 0; i < n; ++i) {
        visit_body_decl(e, i, all, vis, n);
    }
}
