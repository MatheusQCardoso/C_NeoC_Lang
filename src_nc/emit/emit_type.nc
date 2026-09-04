/* NeoC self-hosted C11 type emitter */

include "emit_types"

const char *nc_em_slice_name(Emitter *e, const AstType *elem) {
    return nc_std_req_slice_cname(e->usage, e->arena, elem)
}

const char *nc_em_res_name(Emitter *e, const AstType *val_ty) {
    return nc_std_req_result_cname(e->usage, e->arena, val_ty)
}

static void nc_write_prim(StrBuf *sb, TypeKind k) {
    switch (k) {
        case .TY_VOID: nc_sb_append(sb, "void"); break
        case .TY_BOOL: nc_sb_append(sb, "bool"); break
        case .TY_CHAR: nc_sb_append(sb, "char"); break
        case .TY_SCHAR: nc_sb_append(sb, "signed char"); break
        case .TY_UCHAR: nc_sb_append(sb, "unsigned char"); break
        case .TY_SHORT: nc_sb_append(sb, "short"); break
        case .TY_USHORT: nc_sb_append(sb, "unsigned short"); break
        case .TY_INT: nc_sb_append(sb, "int"); break
        case .TY_UINT: nc_sb_append(sb, "unsigned int"); break
        case .TY_LONG: nc_sb_append(sb, "long"); break
        case .TY_ULONG: nc_sb_append(sb, "unsigned long"); break
        case .TY_LLONG: nc_sb_append(sb, "long long"); break
        case .TY_ULLONG: nc_sb_append(sb, "unsigned long long"); break
        case .TY_I8: nc_sb_append(sb, "int8_t"); break
        case .TY_I16: nc_sb_append(sb, "int16_t"); break
        case .TY_I32: nc_sb_append(sb, "int32_t"); break
        case .TY_I64: nc_sb_append(sb, "int64_t"); break
        case .TY_U8: nc_sb_append(sb, "uint8_t"); break
        case .TY_U16: nc_sb_append(sb, "uint16_t"); break
        case .TY_U32: nc_sb_append(sb, "uint32_t"); break
        case .TY_U64: nc_sb_append(sb, "uint64_t"); break
        case .TY_ISIZE: nc_sb_append(sb, "ptrdiff_t"); break
        case .TY_USIZE: nc_sb_append(sb, "size_t"); break
        case .TY_F32: nc_sb_append(sb, "float"); break
        case .TY_F64: nc_sb_append(sb, "double"); break
        case .TY_LDOUBLE: nc_sb_append(sb, "long double"); break
        case .TY_WCHAR: nc_sb_append(sb, "wchar_t"); break
        case .TY_STR: nc_sb_append(sb, "nc_str"); break
        case .TY_WSTR: nc_sb_append(sb, "nc_wstr"); break
        case .TY_ERROR: nc_sb_append(sb, "nc_error"); break
        default: nc_sb_append(sb, "int"); break
    }
}

void nc_em_type_plain(Emitter *e, StrBuf *sb, const AstType *ty) {
    nc_em_type(e, sb, ty, nil)
}

void nc_em_type(Emitter *e, StrBuf *sb, const AstType *ty, const char *name) {
    if (ty == nil) {
        nc_sb_append(sb, "void")
        if (name != nil) { nc_sb_append_c(sb, ' '); nc_sb_append(sb, name) }
        return
    }
    if (ty->kind == .TY_MAP) {
        nc_sb_append(sb, nc_em_map_name(e, ty))
        if (name != nil) { nc_sb_append_c(sb, ' '); nc_sb_append(sb, name) }
        return
    }
    if (ty->kind == .TY_TYPEOF && ty->base != nil) {
        nc_em_type(e, sb, ty->base, name)
        return
    }
    if (ty->kind == .TY_FN) {
        nc_em_type_plain(e, sb, ty->base)
        nc_sb_append(sb, ty->is_const ? " (*const " : " (*")
        if (name != nil) nc_sb_append(sb, name)
        nc_sb_append(sb, ")(")
        if (ty->param_count == 0) {
            nc_sb_append(sb, "void")
        } else {
            for (usize i = 0; i < ty->param_count; ++i) {
                if (i > 0) nc_sb_append(sb, ", ")
                nc_em_type_plain(e, sb, ty->params[i])
            }
        }
        nc_sb_append_c(sb, ')')
        return
    }
    if (ty->kind == .TY_ARRAY) {
        const AstType *cur = ty
        const AstExpr *[16] lens
        usize lcnt = 0
        while (cur != nil && cur->kind == .TY_ARRAY && lcnt < 16) {
            lens[lcnt] = cur->array_len
            lcnt += 1
            cur = cur->base
        }
        StrBuf dims
        nc_sb_init(&dims)
        if (name != nil) nc_sb_append(&dims, name)
        for (usize i = lcnt; i > 0; --i) {
            nc_sb_append_c(&dims, '[')
            if (lens[i - 1] != nil) nc_em_expr(e, &dims, lens[i - 1], nil)
            nc_sb_append_c(&dims, ']')
        }
        nc_em_type(e, sb, cur, nc_sb_cstr(&dims))
        nc_sb_free(&dims)
        return
    }
    if (ty->kind == .TY_PTR) {
        nc_em_type_plain(e, sb, ty->base)
        nc_sb_append(sb, " *")
        if (ty->is_const) nc_sb_append(sb, "const ")
        if (ty->is_volatile) nc_sb_append(sb, "volatile ")
        if (ty->is_restrict) nc_sb_append(sb, "restrict ")
        if (name != nil) nc_sb_append(sb, name)
        return
    }
    if (ty->kind == .TY_SLICE) {
        nc_sb_append(sb, nc_em_slice_name(e, ty->base))
        if (name != nil) { nc_sb_append_c(sb, ' '); nc_sb_append(sb, name) }
        return
    }
    if (ty->kind == .TY_RESULT) {
        nc_sb_append(sb, nc_em_res_name(e, ty->base))
        if (name != nil) { nc_sb_append_c(sb, ' '); nc_sb_append(sb, name) }
        return
    }
    if (ty->is_const) nc_sb_append(sb, "const ")
    if (ty->is_volatile) nc_sb_append(sb, "volatile ")
    if (ty->is_atomic) nc_sb_append(sb, "_Atomic ")
    if (ty->kind == .TY_NAMED) {
        if (ty->c_tag != 0 && ty->name != nil &&
            nc_s_lookup_type(e->sema, ty->name) == nil) {
            if (ty->c_tag == 1) nc_sb_append(sb, "struct ")
            else if (ty->c_tag == 2) nc_sb_append(sb, "union ")
            else nc_sb_append(sb, "enum ")
        }
        nc_sb_append(sb, (ty->name != nil) ? ty->name : "int")
    } else {
        nc_write_prim(sb, ty->kind)
    }
    if (ty->is_complex) nc_sb_append(sb, " _Complex")
    if (name != nil) { nc_sb_append_c(sb, ' '); nc_sb_append(sb, name) }
}

void nc_em_zero_init(Emitter *_, StrBuf *sb, const AstType *ty) {
    if (ty == nil) { nc_sb_append(sb, "0"); return }
    switch (ty->kind) {
        case .TY_ARRAY: case .TY_SLICE: case .TY_STR:
        case .TY_WSTR: case .TY_NAMED: case .TY_RESULT: case .TY_MAP:
            nc_sb_append(sb, "{0}"); break
        case .TY_PTR: case .TY_FN: case .TY_ERROR:
            nc_sb_append(sb, "NULL"); break
        default:
            nc_sb_append(sb, "0"); break
    }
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

static void nc_visit_body_decl(Emitter *e, usize idx, const AstDecl **all,
                               u8 *vis, usize n)

static void nc_visit_body_ty(Emitter *e, const AstType *ty,
                             const AstDecl **all, u8 *vis, usize n) {
    while (ty != nil && ty->kind == .TY_ARRAY) ty = ty->base
    if (ty == nil || ty->kind != .TY_NAMED || ty->name == nil) return
    for (usize j = 0; j < n; ++j) {
        if (all[j]->name != nil && strcmp(all[j]->name, ty->name) == 0) {
            if (vis[j] == 0) nc_visit_body_decl(e, j, all, vis, n)
            break
        }
    }
}

static void nc_visit_body_decl(Emitter *e, usize idx, const AstDecl **all,
                               u8 *vis, usize n) {
    if (vis[idx] != 0) return
    vis[idx] = 1
    const AstDecl *d = all[idx]
    if (d->kind == .DK_STRUCT || d->kind == .DK_UNION) {
        for (usize k = 0; k < d->field_count; ++k) {
            nc_visit_body_ty(e, d->fields[k].ty, all, vis, n)
        }
        nc_emit_struct_decl(e, &e->out, d)
    } else if (d->kind == .DK_TAGGED_UNION) {
        for (usize k = 0; k < d->item_count; ++k) {
            const EnumItem *it = &d->items[k]
            if (it->payload_count > 1) {
                for (usize p = 0; p < it->payload_count; ++p) {
                    nc_visit_body_ty(e, it->payload_tys[p], all, vis, n)
                }
            } else if (it->payload_ty != nil) {
                nc_visit_body_ty(e, it->payload_ty, all, vis, n)
            }
        }
        nc_emit_tagged_union_decl(e, &e->out, d)
    }
    vis[idx] = 2
}

void nc_em_decl_bodies(Emitter *e) {
    StrBuf *o = &e->out
    usize n = 0
    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->type_param_count > 0) continue
            if (d->kind == .DK_ENUM) {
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
            } else if (d->kind == .DK_STRUCT || d->kind == .DK_UNION ||
                       d->kind == .DK_TAGGED_UNION) {
                n++
            }
        }
    }
    n += e->sema->mono_struct_count
    if (n == 0) return
    const AstDecl **all = (const AstDecl **)nc_arena_alloc(
        e->arena, n * sizeof(const AstDecl *))
    u8 *vis = (u8 *)nc_arena_alloc(e->arena, n)
    memset(vis, 0, n)
    usize pos = 0
    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            const AstDecl *d = af->decls[di]
            if (d->type_param_count > 0) continue
            if (d->kind == .DK_STRUCT || d->kind == .DK_UNION ||
                d->kind == .DK_TAGGED_UNION) {
                all[pos++] = d
            }
        }
    }
    for (usize i = 0; i < e->sema->mono_struct_count; ++i) {
        all[pos++] = e->sema->mono_structs[i]
    }
    for (usize i = 0; i < n; ++i) {
        nc_visit_body_decl(e, i, all, vis, n)
    }
}
