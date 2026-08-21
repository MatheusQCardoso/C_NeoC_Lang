/* NeoC self-hosted primitive owner and member helpers */

include "sema_types"

TypeKind nc_s_prim_owner_kind(const char *owner) {
    if (owner == nil) return .TY_VOID
    usize n = strlen(owner)
    switch (n) {
        case 2:
            if (owner[0] == 'i' && owner[1] == '8') return .TY_I8
            if (owner[0] == 'u' && owner[1] == '8') return .TY_U8
            return .TY_VOID
        case 3:
            if (owner[0] == 'i') {
                if (memcmp(owner, "i16", 3) == 0) return .TY_I16
                if (memcmp(owner, "i32", 3) == 0) return .TY_I32
                if (memcmp(owner, "i64", 3) == 0) return .TY_I64
            } else if (owner[0] == 'u') {
                if (memcmp(owner, "u16", 3) == 0) return .TY_U16
                if (memcmp(owner, "u32", 3) == 0) return .TY_U32
                if (memcmp(owner, "u64", 3) == 0) return .TY_U64
            } else if (memcmp(owner, "f32", 3) == 0) return .TY_F32
            else if (memcmp(owner, "f64", 3) == 0) return .TY_F64
            else if (memcmp(owner, "str", 3) == 0) return .TY_STR
            return .TY_VOID
        case 4:
            if (memcmp(owner, "bool", 4) == 0) return .TY_BOOL
            if (memcmp(owner, "char", 4) == 0) return .TY_CHAR
            if (memcmp(owner, "wstr", 4) == 0) return .TY_WSTR
            return .TY_VOID
        case 5:
            if (memcmp(owner, "isize", 5) == 0) return .TY_ISIZE
            if (memcmp(owner, "usize", 5) == 0) return .TY_USIZE
            if (memcmp(owner, "wchar", 5) == 0) return .TY_WCHAR
            return .TY_VOID
        default:
            return .TY_VOID
    }
}

const char *nc_s_prim_type_name(TypeKind k) {
    switch (k) {
        case .TY_I8: return "i8"
        case .TY_I16: return "i16"
        case .TY_I32: return "i32"
        case .TY_I64: return "i64"
        case .TY_ISIZE: return "isize"
        case .TY_U8: return "u8"
        case .TY_U16: return "u16"
        case .TY_U32: return "u32"
        case .TY_U64: return "u64"
        case .TY_USIZE: return "usize"
        case .TY_F32: return "f32"
        case .TY_F64: return "f64"
        case .TY_BOOL: return "bool"
        case .TY_CHAR: return "char"
        case .TY_WCHAR: return "wchar"
        case .TY_STR: return "str"
        case .TY_WSTR: return "wstr"
        default: return nil
    }
}

bool nc_s_is_builtin_prim_member(TypeKind k, const char *name) {
    if (name == nil) return false
    if (k == .TY_STR) {
        return strcmp(name, "len") == 0 || strcmp(name, "ptr") == 0 ||
               strcmp(name, "to_wstr") == 0 || strcmp(name, "cstr") == 0 ||
               strcmp(name, "push_str") == 0 ||
               strcmp(name, "push_char") == 0 ||
               strcmp(name, "clear") == 0 || strcmp(name, "free") == 0
    }
    if (k == .TY_WSTR) {
        return strcmp(name, "len") == 0 || strcmp(name, "ptr") == 0 ||
               strcmp(name, "starts_with") == 0 ||
               strcmp(name, "to_utf8") == 0
    }
    if (k == .TY_WCHAR) {
        return strcmp(name, "is_alpha") == 0 ||
               strcmp(name, "to_upper") == 0
    }
    return false
}
