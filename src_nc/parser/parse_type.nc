/* NeoC self-hosted type parser */

include "parser"

static i32 nc_prim_kind(TokenKind k) {
    switch (k) {
        case .TOK_KW_VOID: return (i32)TypeKind.TY_VOID
        case .TOK_KW_BOOL:
        case .TOK_KW_BOOL_C: return (i32)TypeKind.TY_BOOL
        case .TOK_KW_CHAR: return (i32)TypeKind.TY_CHAR
        case .TOK_KW_SHORT: return (i32)TypeKind.TY_SHORT
        case .TOK_KW_INT: return (i32)TypeKind.TY_INT
        case .TOK_KW_LONG: return (i32)TypeKind.TY_LONG
        case .TOK_KW_FLOAT: return (i32)TypeKind.TY_F32
        case .TOK_KW_DOUBLE: return (i32)TypeKind.TY_F64
        case .TOK_KW_I8: return (i32)TypeKind.TY_I8
        case .TOK_KW_I16: return (i32)TypeKind.TY_I16
        case .TOK_KW_I32: return (i32)TypeKind.TY_I32
        case .TOK_KW_I64: return (i32)TypeKind.TY_I64
        case .TOK_KW_U8: return (i32)TypeKind.TY_U8
        case .TOK_KW_U16: return (i32)TypeKind.TY_U16
        case .TOK_KW_U32: return (i32)TypeKind.TY_U32
        case .TOK_KW_U64: return (i32)TypeKind.TY_U64
        case .TOK_KW_ISIZE: return (i32)TypeKind.TY_ISIZE
        case .TOK_KW_USIZE: return (i32)TypeKind.TY_USIZE
        case .TOK_KW_F32: return (i32)TypeKind.TY_F32
        case .TOK_KW_F64: return (i32)TypeKind.TY_F64
        case .TOK_KW_WCHAR: return (i32)TypeKind.TY_WCHAR
        case .TOK_KW_STR: return (i32)TypeKind.TY_STR
        case .TOK_KW_WSTR: return (i32)TypeKind.TY_WSTR
        case .TOK_KW_ERROR_TYPE: return (i32)TypeKind.TY_ERROR
        default: return -1
    }
}

static bool nc_is_type_qual_or_spec(TokenKind k) {
    switch (k) {
        case .TOK_KW_CONST: case .TOK_KW_VOLATILE: case .TOK_KW_RESTRICT:
        case .TOK_KW_ATOMIC: case .TOK_KW_COMPLEX:
        case .TOK_KW_SIGNED: case .TOK_KW_UNSIGNED:
        case .TOK_KW_STRUCT: case .TOK_KW_UNION: case .TOK_KW_ENUM:
        case .TOK_KW_FN: case .TOK_KW_TYPEOF: case .TOK_KW_MAP:
            return true
        default:
            return nc_prim_kind(k) >= 0
    }
}

static usize nc_ptr_hash(const char *p) {
    u64 h = (u64)(usize)p
    return (usize)((h ^ (h >> 16)) * 11400714819323198485ULL >> 32)
}

static void nc_ts_grow(Parser *p) {
    usize ncap = p->type_names.cap ? p->type_names.cap * 2 : 128
    const char **nn = (const char **)nc_arena_alloc_zero(
        p->arena, ncap * sizeof(const char *))
    usize mask = ncap - 1
    for (usize i = 0; i < p->type_names.cap; ++i) {
        const char *cur = p->type_names.names[i]
        if (cur == nil) continue
        usize idx = nc_ptr_hash(cur) & mask
        while (nn[idx] != nil) idx = (idx + 1) & mask
        nn[idx] = cur
    }
    p->type_names.names = nn
    p->type_names.cap = ncap
}

void nc_p_register_type(Parser *p, const char *name) {
    if (name == nil) return
    if ((p->type_names.count + 1) * 2 >= p->type_names.cap) {
        nc_ts_grow(p)
    }
    usize mask = p->type_names.cap - 1
    usize idx = nc_ptr_hash(name) & mask
    while (p->type_names.names[idx] != nil) {
        if (p->type_names.names[idx] == name) return
        idx = (idx + 1) & mask
    }
    p->type_names.names[idx] = name
    p->type_names.count += 1
}

bool nc_p_is_type_name(const Parser *p, const char *name) {
    if (name == nil || p->type_names.cap == 0) return false
    usize mask = p->type_names.cap - 1
    usize idx = nc_ptr_hash(name) & mask
    while (p->type_names.names[idx] != nil) {
        if (p->type_names.names[idx] == name) return true
        idx = (idx + 1) & mask
    }
    return false
}

bool nc_p_is_type_start(const Parser *p, usize offset) {
    const Token *t = nc_p_peek(p, offset)
    if (nc_is_type_qual_or_spec(t->kind)) {
        return true
    }
    if (t->kind == .TOK_IDENT && nc_p_is_type_name(p, t->text)) {
        return true
    }
    return false
}

AstType *nc_p_alloc_type(Parser *p, TypeKind kind, SourceLoc loc) {
    AstType *t = (AstType *)nc_arena_alloc_zero(p->arena, sizeof(AstType))
    t->kind = kind
    t->loc = loc
    return t
}

AstType *nc_p_parse_fn_type(Parser *p, SourceLoc loc) {
    AstType *fnty = nc_p_alloc_type(p, .TY_FN, loc)
    nc_p_expect(p, .TOK_LT, "'<' in fn<...> type")

    AstType **params = nil
    usize count = 0
    usize cap = 0
    if (!nc_p_check(p, .TOK_GT)) {
        for (;;) {
            AstType *pt = nc_p_parse_type(p)
            if (count == cap) {
                usize nc = cap ? cap * 2 : 4
                AstType **np = (AstType **)nc_arena_alloc(
                    p->arena, nc * sizeof(AstType *))
                if (count > 0) {
                    memcpy(np, params, count * sizeof(AstType *))
                }
                params = np
                cap = nc
            }
            params[count] = pt
            count += 1
            if (!nc_p_match(p, .TOK_COMMA)) {
                break
            }
        }
    }
    nc_p_expect(p, .TOK_GT, "'>' in fn<...> type")
    fnty->params = params
    fnty->param_count = count

    if (nc_p_is_type_start(p, 0)) {
        fnty->base = nc_p_parse_type(p)
    } else {
        fnty->base = nc_p_alloc_type(p, .TY_VOID, loc)
    }
    return fnty
}

void nc_p_parse_tu_payload(Parser *p, EnumItem *it) {
    usize pcap = 0
    while (!nc_p_check(p, .TOK_RPAREN) && !nc_p_check(p, .TOK_EOF)) {
        AstType *pty = nc_p_parse_type(p)
        const char *pnm = nil
        if (nc_p_check(p, .TOK_IDENT)) pnm = nc_p_advance(p)->text
        if (it->payload_count == pcap) {
            usize nc = pcap ? pcap * 2 : 4
            AstType **nt = (AstType **)nc_arena_alloc(
                p->arena, nc * sizeof(AstType *))
            const char **nn = (const char **)nc_arena_alloc(
                p->arena, nc * sizeof(const char *))
            if (it->payload_count > 0) {
                memcpy(nt, it->payload_tys,
                       it->payload_count * sizeof(AstType *))
                memcpy(nn, it->payload_names,
                       it->payload_count * sizeof(const char *))
            }
            it->payload_tys = nt
            it->payload_names = nn
            pcap = nc
        }
        it->payload_tys[it->payload_count] = pty
        it->payload_names[it->payload_count] = pnm
        it->payload_count += 1
        if (!nc_p_match(p, .TOK_COMMA)) break
    }
    if (it->payload_count > 0) it->payload_ty = it->payload_tys[0]
    nc_p_expect(p, .TOK_RPAREN, "')'")
}

bool nc_p_try_parse_type_args(Parser *p, AstType ***out_args,
                              usize *out_count, bool require_lparen) {
    if (!nc_p_check(p, .TOK_LT) || !nc_p_is_type_start(p, 1)) {
        return false
    }
    usize save_pos = p->pos
    usize save_err = p->diag->error_count
    nc_p_advance(p)

    AstType **args = nil
    usize count = 0
    usize cap = 0
    for (;;) {
        if (!nc_p_is_type_start(p, 0)) {
            p->pos = save_pos
            p->diag->error_count = save_err
            return false
        }
        AstType *t = nc_p_parse_type(p)
        if (p->diag->error_count != save_err) {
            p->pos = save_pos
            p->diag->error_count = save_err
            return false
        }
        if (count == cap) {
            usize nc = cap ? cap * 2 : 4
            AstType **na = (AstType **)nc_arena_alloc(
                p->arena, nc * sizeof(AstType *))
            if (count > 0) memcpy(na, args, count * sizeof(AstType *))
            args = na
            cap = nc
        }
        args[count] = t
        count += 1
        if (!nc_p_match(p, .TOK_COMMA)) break
    }
    if (!nc_p_match(p, .TOK_GT)) {
        p->pos = save_pos
        p->diag->error_count = save_err
        return false
    }
    if (require_lparen && !nc_p_check(p, .TOK_LPAREN)) {
        p->pos = save_pos
        p->diag->error_count = save_err
        return false
    }
    *out_args = args
    *out_count = count
    return true
}

static AstType *nc_parse_base_type(Parser *p) {
    SourceLoc loc = nc_p_cur(p)->loc
    bool is_const = false
    bool is_vol = false
    bool is_res = false
    bool is_atom = false
    bool is_cplx = false
    bool has_signed = false
    bool has_unsigned = false
    i32 long_count = 0
    bool has_short = false
    bool has_int = false
    bool has_char = false
    bool has_double = false
    bool has_any_spec = false
    AstType *base = nil

    for (;;) {
        TokenKind k = nc_p_cur(p)->kind
        if (k == .TOK_KW_CONST) { is_const = true; nc_p_advance(p) }
        else if (k == .TOK_KW_VOLATILE) { is_vol = true; nc_p_advance(p) }
        else if (k == .TOK_KW_RESTRICT) { is_res = true; nc_p_advance(p) }
        else if (k == .TOK_KW_ATOMIC) { is_atom = true; nc_p_advance(p) }
        else if (k == .TOK_KW_COMPLEX ||
                 (has_double && k == .TOK_IDENT &&
                  strcmp(nc_p_cur(p)->text, "complex") == 0)) {
            is_cplx = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_SIGNED) {
            has_signed = true
            has_any_spec = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_UNSIGNED) {
            has_unsigned = true
            has_any_spec = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_SHORT) {
            has_short = true
            has_any_spec = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_LONG) {
            long_count += 1
            has_any_spec = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_CHAR && base == nil && !has_char &&
                   nc_p_peek(p, 1)->kind != .TOK_DOT) {
            has_char = true
            has_any_spec = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_INT && base == nil) {
            has_int = true
            has_any_spec = true
            nc_p_advance(p)
        } else if (k == .TOK_KW_DOUBLE && base == nil) {
            has_double = true
            has_any_spec = true
            nc_p_advance(p)
        } else if ((k == .TOK_KW_STRUCT || k == .TOK_KW_UNION ||
                    k == .TOK_KW_ENUM) && base == nil && !has_any_spec) {
            nc_p_advance(p)
            const Token *nm = nc_p_expect(p, .TOK_IDENT, "type name")
            base = nc_p_alloc_type(p, .TY_NAMED, loc)
            base->name = nm->text
            if (k == .TOK_KW_STRUCT) base->c_tag = 1
            else if (k == .TOK_KW_UNION) base->c_tag = 2
            else base->c_tag = 3
            break
        } else if (k == .TOK_KW_MAP && base == nil && !has_any_spec) {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LT, "'<' in map<K, V>")
            base = nc_p_alloc_type(p, .TY_MAP, loc)
            base->base = nc_p_parse_type(p)
            nc_p_expect(p, .TOK_COMMA, "',' in map<K, V>")
            base->val_ty = nc_p_parse_type(p)
            nc_p_expect(p, .TOK_GT, "'>' in map<K, V>")
            break
        } else if (k == .TOK_KW_FN && base == nil && !has_any_spec) {
            nc_p_advance(p)
            base = nc_p_parse_fn_type(p, loc)
            break
        } else if (k == .TOK_KW_TYPEOF && base == nil && !has_any_spec) {
            nc_p_advance(p)
            nc_p_expect(p, .TOK_LPAREN, "'(' after typeof")
            base = nc_p_alloc_type(p, .TY_TYPEOF, loc)
            base->typeof_expr = nc_p_parse_expr(p, 0)
            nc_p_expect(p, .TOK_RPAREN, "')'")
            break
        } else if (base == nil && !has_any_spec && nc_prim_kind(k) >= 0) {
            base = nc_p_alloc_type(p, (TypeKind)nc_prim_kind(k), loc)
            nc_p_advance(p)
            break
        } else if (base == nil && !has_any_spec && k == .TOK_IDENT &&
                   nc_p_is_type_name(p, nc_p_cur(p)->text)) {
            base = nc_p_alloc_type(p, .TY_NAMED, loc)
            base->name = nc_p_advance(p)->text
            nc_p_try_parse_type_args(p, &base->type_args,
                                     &base->type_arg_count, false)
            break
        } else {
            break
        }
    }

    if (base == nil) {
        TypeKind tk = .TY_INT
        if (has_char) {
            if (has_unsigned) tk = .TY_UCHAR
            else if (has_signed) tk = .TY_SCHAR
            else tk = .TY_CHAR
        } else if (has_double) {
            tk = (long_count > 0) ? .TY_LDOUBLE : .TY_F64
        } else if (has_short) {
            tk = has_unsigned ? .TY_USHORT : .TY_SHORT
        } else if (long_count >= 2) {
            tk = has_unsigned ? .TY_ULLONG : .TY_LLONG
        } else if (long_count == 1) {
            tk = has_unsigned ? .TY_ULONG : .TY_LONG
        } else if (has_unsigned) {
            tk = .TY_UINT
        } else if (has_signed || has_int) {
            tk = .TY_INT
        } else {
            nc_diag_error(p->diag, loc, "expected type specifier")
            tk = .TY_INT
        }
        base = nc_p_alloc_type(p, tk, loc)
    }

    base->is_const = is_const
    base->is_volatile = is_vol
    base->is_restrict = is_res
    base->is_atomic = is_atom
    base->is_complex = is_cplx
    return base
}

AstType *nc_p_parse_type(Parser *p) {
    AstType *t = nc_parse_base_type(p)
    for (;;) {
        if (nc_p_check(p, .TOK_STAR)) {
            SourceLoc loc = nc_p_advance(p)->loc
            AstType *ptr = nc_p_alloc_type(p, .TY_PTR, loc)
            ptr->base = t
            while (nc_p_check(p, .TOK_KW_CONST) ||
                   nc_p_check(p, .TOK_KW_VOLATILE) ||
                   nc_p_check(p, .TOK_KW_RESTRICT)) {
                TokenKind k = nc_p_advance(p)->kind
                if (k == .TOK_KW_CONST) ptr->is_const = true
                if (k == .TOK_KW_VOLATILE) ptr->is_volatile = true
                if (k == .TOK_KW_RESTRICT) ptr->is_restrict = true
            }
            t = ptr
        } else if (nc_p_check(p, .TOK_LBRACKET)) {
            SourceLoc loc = nc_p_advance(p)->loc
            if (nc_p_match(p, .TOK_RBRACKET)) {
                AstType *sl = nc_p_alloc_type(p, .TY_SLICE, loc)
                sl->base = t
                t = sl
            } else {
                AstExpr *len = nc_p_parse_expr(p, 0)
                nc_p_expect(p, .TOK_RBRACKET, "']'")
                AstType *ar = nc_p_alloc_type(p, .TY_ARRAY, loc)
                ar->base = t
                ar->array_len = len
                t = ar
            }
        } else if (nc_p_check(p, .TOK_BANG)) {
            SourceLoc loc = nc_p_advance(p)->loc
            AstType *res = nc_p_alloc_type(p, .TY_RESULT, loc)
            res->base = t
            t = res
        } else {
            break
        }
    }
    return t
}

AstType *nc_p_parse_type_suffixes(Parser *p, AstType *base,
                                  const char **_) {
    AstType *t = base
    while (nc_p_check(p, .TOK_LBRACKET)) {
        SourceLoc loc = nc_p_advance(p)->loc
        AstExpr *len = nil
        if (!nc_p_check(p, .TOK_RBRACKET)) {
            len = nc_p_parse_expr(p, 0)
        }
        nc_p_expect(p, .TOK_RBRACKET, "']'")
        AstType *ar = nc_p_alloc_type(p, .TY_ARRAY, loc)
        ar->base = t
        ar->array_len = len
        t = ar
    }
    return t
}
