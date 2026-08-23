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
