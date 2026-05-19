#include "emit/emit.h"

#include <string.h>

const char *em_slice_name(Emitter *e, const AstType *elem)
{
    const char *key = std_req_slice(e->usage, e->arena, elem);
    StrBuf sb;
    sb_init(&sb);
    sb_printf(&sb, "nc_slice_%s", key);
    char *copy = arena_strdup(e->arena, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    return copy;
}

const char *em_res_name(Emitter *e, const AstType *val_ty)
{
    const char *key = std_req_result(e->usage, e->arena, val_ty);
    StrBuf sb;
    sb_init(&sb);
    sb_printf(&sb, "nc_res_%s", key);
    char *copy = arena_strdup(e->arena, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    return copy;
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
        case TY_STRING:  sb_append(sb, "nc_string"); break;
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
        case TY_STRING:
        case TY_NAMED:
        case TY_RESULT:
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
