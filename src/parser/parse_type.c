#include "parser/parser.h"

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static TypeKind prim_kind(TokenKind k)
{
    switch (k) {
        case TOK_KW_VOID: return TY_VOID;
        case TOK_KW_BOOL: case TOK_KW_BOOL_C: return TY_BOOL;
        case TOK_KW_CHAR: return TY_CHAR;
        case TOK_KW_SHORT: return TY_SHORT;
        case TOK_KW_INT: return TY_INT;
        case TOK_KW_LONG: return TY_LONG;
        case TOK_KW_FLOAT: return TY_F32;
        case TOK_KW_DOUBLE: return TY_F64;
        case TOK_KW_I8: return TY_I8;
        case TOK_KW_I16: return TY_I16;
        case TOK_KW_I32: return TY_I32;
        case TOK_KW_I64: return TY_I64;
        case TOK_KW_U8: return TY_U8;
        case TOK_KW_U16: return TY_U16;
        case TOK_KW_U32: return TY_U32;
        case TOK_KW_U64: return TY_U64;
        case TOK_KW_ISIZE: return TY_ISIZE;
        case TOK_KW_USIZE: return TY_USIZE;
        case TOK_KW_F32: return TY_F32;
        case TOK_KW_F64: return TY_F64;
        case TOK_KW_WCHAR: return TY_WCHAR;
        case TOK_KW_STR: return TY_STR;
        case TOK_KW_WSTR: return TY_WSTR;
        case TOK_KW_ERROR_TYPE: return TY_ERROR;
        default: return (TypeKind)-1;
    }
}

static bool is_type_qual_or_spec(TokenKind k)
{
    switch (k) {
        case TOK_KW_CONST: case TOK_KW_VOLATILE: case TOK_KW_RESTRICT:
        case TOK_KW_ATOMIC: case TOK_KW_COMPLEX:
        case TOK_KW_SIGNED: case TOK_KW_UNSIGNED:
        case TOK_KW_STRUCT: case TOK_KW_UNION: case TOK_KW_ENUM:
        case TOK_KW_FN: case TOK_KW_TYPEOF: case TOK_KW_MAP:
            return true;
        default:
            return (int)prim_kind(k) >= 0;
    }
}

static size_t tn_hash(const char *name)
{
    uint64_t h = ((uint64_t)(uintptr_t)name >> 3) * 11400714819323198485ULL;
    return (size_t)(h ^ (h >> 32));
}

static void tn_bucket_put(const char **buckets, size_t cap, const char *name)
{
    size_t mask = cap - 1u;
    size_t idx = tn_hash(name) & mask;
    while (buckets[idx] != NULL) {
        if (buckets[idx] == name) return;
        idx = (idx + 1u) & mask;
    }
    buckets[idx] = name;
}

static void tn_rebuild_buckets(Parser *p)
{
    TypeNameSet *ts = &p->type_names;
    size_t nc = ts->bucket_cap ? ts->bucket_cap : 128u;
    while ((ts->count + 1u) * 2u >= nc) nc *= 2u;
    ts->buckets = (const char **)arena_alloc_zero(
        p->arena, nc * sizeof(const char *));
    ts->bucket_cap = nc;
    for (size_t i = 0; i < ts->count; ++i) {
        tn_bucket_put(ts->buckets, nc, ts->names[i]);
    }
    ts->bucket_synced = ts->count;
}

void p_register_type(Parser *p, const char *name)
{
    if (!name || p_is_type_name(p, name)) {
        return;
    }
    TypeNameSet *ts = &p->type_names;
    if (ts->count == ts->cap) {
        size_t ncap = ts->cap ? ts->cap * 2u : 64u;
        const char **nn = (const char **)arena_alloc(
            p->arena, ncap * sizeof(const char *));
        if (ts->count > 0u) {
            memcpy(nn, ts->names, ts->count * sizeof(const char *));
        }
        ts->names = nn;
        ts->cap = ncap;
    }
    ts->names[ts->count++] = name;
    if (ts->bucket_synced != ts->count - 1u ||
        (ts->count + 1u) * 2u >= ts->bucket_cap) {
        tn_rebuild_buckets(p);
    } else {
        tn_bucket_put(ts->buckets, ts->bucket_cap, name);
        ts->bucket_synced = ts->count;
    }
}

bool p_is_type_name(const Parser *p, const char *name)
{
    const TypeNameSet *ts = &p->type_names;
    if (!name || ts->count == 0u) return false;
    if (ts->bucket_cap > 0u && ts->bucket_synced == ts->count) {
        size_t mask = ts->bucket_cap - 1u;
        size_t idx = tn_hash(name) & mask;
        while (ts->buckets[idx] != NULL) {
            if (ts->buckets[idx] == name) return true;
            idx = (idx + 1u) & mask;
        }
        return false;
    }
    for (size_t i = 0; i < ts->count; ++i) {
        if (ts->names[i] == name) {
            return true;
        }
    }
    return false;
}

bool p_is_type_start(const Parser *p, size_t offset)
{
    const Token *t = p_peek(p, offset);
    if (is_type_qual_or_spec(t->kind)) {
        return true;
    }
    if (t->kind == TOK_IDENT && p_is_type_name(p, t->text)) {
        return true;
    }
    return false;
}

AstType *p_alloc_type(Parser *p, TypeKind kind, SourceLoc loc)
{
    AstType *t = (AstType *)arena_alloc_zero(p->arena, sizeof(AstType));
    t->kind = kind;
    t->loc = loc;
    return t;
}

AstType *p_parse_fn_type(Parser *p, SourceLoc loc)
{
    AstType *fn = p_alloc_type(p, TY_FN, loc);
    p_expect(p, TOK_LT, "'<' in fn<...> type");

    AstType **params = NULL;
    size_t count = 0u, cap = 0u;
    if (!p_check(p, TOK_GT)) {
        for (;;) {
            AstType *pt = p_parse_type(p);
            if (count == cap) {
                size_t nc = cap ? cap * 2u : 4u;
                AstType **np = (AstType **)arena_alloc(
                    p->arena, nc * sizeof(AstType *));
                if (count > 0u) {
                    memcpy(np, params, count * sizeof(AstType *));
                }
                params = np;
                cap = nc;
            }
            params[count++] = pt;
            if (!p_match(p, TOK_COMMA)) {
                break;
            }
        }
    }
    p_expect(p, TOK_GT, "'>' in fn<...> type");
    fn->params = params;
    fn->param_count = count;

    if (p_is_type_start(p, 0u)) {
        fn->base = p_parse_type(p);
    } else {
        fn->base = p_alloc_type(p, TY_VOID, loc);
    }
    return fn;
}

void p_parse_tu_payload(Parser *p, EnumItem *it)
{
    size_t pcap = 0u;
    while (!p_check(p, TOK_RPAREN) && !p_check(p, TOK_EOF)) {
        AstType *pty = p_parse_type(p);
        const char *pnm = p_check(p, TOK_IDENT) ? p_advance(p)->text : NULL;
        if (it->payload_count == pcap) {
            size_t nc = pcap ? pcap * 2u : 4u;
            AstType **nt = (AstType **)arena_alloc(
                p->arena, nc * sizeof(AstType *));
            const char **nn = (const char **)arena_alloc(
                p->arena, nc * sizeof(const char *));
            if (it->payload_count > 0u) {
                memcpy(nt, it->payload_tys,
                       it->payload_count * sizeof(AstType *));
                memcpy(nn, it->payload_names,
                       it->payload_count * sizeof(const char *));
            }
            it->payload_tys = nt;
            it->payload_names = nn;
            pcap = nc;
        }
        it->payload_tys[it->payload_count] = pty;
        it->payload_names[it->payload_count] = pnm;
        it->payload_count++;
        if (!p_match(p, TOK_COMMA)) break;
    }
    if (it->payload_count > 0u) it->payload_ty = it->payload_tys[0];
    p_expect(p, TOK_RPAREN, "')'");
}

bool p_try_parse_type_args(Parser *p, AstType ***out_args, size_t *out_count,
                           bool require_lparen)
{
    if (!p_check(p, TOK_LT) || !p_is_type_start(p, 1u)) {
        return false;
    }
    size_t save_pos = p->pos;
    size_t save_err = p->diag->error_count;
    p_advance(p); /* '<' */

    AstType **args = NULL;
    size_t count = 0u, cap = 0u;
    for (;;) {
        if (!p_is_type_start(p, 0u)) {
            p->pos = save_pos;
            p->diag->error_count = save_err;
            return false;
        }
        AstType *t = p_parse_type(p);
        if (p->diag->error_count != save_err) {
            p->pos = save_pos;
            p->diag->error_count = save_err;
            return false;
        }
        if (count == cap) {
            size_t nc = cap ? cap * 2u : 4u;
            AstType **na = (AstType **)arena_alloc(
                p->arena, nc * sizeof(AstType *));
            if (count > 0u) memcpy(na, args, count * sizeof(AstType *));
            args = na;
            cap = nc;
        }
        args[count++] = t;
        if (!p_match(p, TOK_COMMA)) break;
    }
    if (!p_match(p, TOK_GT)) {
        p->pos = save_pos;
        p->diag->error_count = save_err;
        return false;
    }
    if (require_lparen && !p_check(p, TOK_LPAREN)) {
        p->pos = save_pos;
        p->diag->error_count = save_err;
        return false;
    }
    *out_args = args;
    *out_count = count;
    return true;
}

static AstType *parse_base_type(Parser *p)
{
    SourceLoc loc = p_cur(p)->loc;
    bool is_const = false, is_vol = false, is_res = false;
    bool is_atom = false, is_cplx = false;
    bool has_signed = false, has_unsigned = false;
    int long_count = 0;
    bool has_short = false, has_int = false, has_char = false;
    bool has_double = false, has_any_spec = false;
    AstType *base = NULL;

    for (;;) {
        TokenKind k = p_cur(p)->kind;
        if (k == TOK_KW_CONST) { is_const = true; p_advance(p); }
        else if (k == TOK_KW_VOLATILE) { is_vol = true; p_advance(p); }
        else if (k == TOK_KW_RESTRICT) { is_res = true; p_advance(p); }
        else if (k == TOK_KW_ATOMIC) { is_atom = true; p_advance(p); }
        else if (k == TOK_KW_COMPLEX ||
                 (has_double && k == TOK_IDENT &&
                  strcmp(p_cur(p)->text, "complex") == 0)) {
            is_cplx = true;
            p_advance(p);
        }
        else if (k == TOK_KW_SIGNED) {
            has_signed = true; has_any_spec = true; p_advance(p);
        } else if (k == TOK_KW_UNSIGNED) {
            has_unsigned = true; has_any_spec = true; p_advance(p);
        } else if (k == TOK_KW_SHORT) {
            has_short = true; has_any_spec = true; p_advance(p);
        } else if (k == TOK_KW_LONG) {
            long_count++; has_any_spec = true; p_advance(p);
        } else if (k == TOK_KW_CHAR && !base && !has_char &&
                   p_peek(p, 1u)->kind != TOK_DOT) {
            has_char = true; has_any_spec = true; p_advance(p);
        } else if (k == TOK_KW_INT && !base) {
            has_int = true; has_any_spec = true; p_advance(p);
        } else if (k == TOK_KW_DOUBLE && !base) {
            has_double = true; has_any_spec = true; p_advance(p);
        } else if ((k == TOK_KW_STRUCT || k == TOK_KW_UNION ||
                    k == TOK_KW_ENUM) && !base && !has_any_spec) {
            p_advance(p);
            const Token *nm = p_expect(p, TOK_IDENT, "type name");
            base = p_alloc_type(p, TY_NAMED, loc);
            base->name = nm->text;
            base->c_tag = (k == TOK_KW_STRUCT) ? 1u
                        : (k == TOK_KW_UNION ? 2u : 3u);
            break;
        } else if (k == TOK_KW_MAP && !base && !has_any_spec) {
            p_advance(p);
            p_expect(p, TOK_LT, "'<' in map<K, V>");
            base = p_alloc_type(p, TY_MAP, loc);
            base->base = p_parse_type(p);
            p_expect(p, TOK_COMMA, "',' in map<K, V>");
            base->val_ty = p_parse_type(p);
            p_expect(p, TOK_GT, "'>' in map<K, V>");
            break;
        } else if (k == TOK_KW_FN && !base && !has_any_spec) {
            p_advance(p);
            base = p_parse_fn_type(p, loc);
            break;
        } else if (k == TOK_KW_TYPEOF && !base && !has_any_spec) {
            p_advance(p);
            p_expect(p, TOK_LPAREN, "'(' after typeof");
            base = p_alloc_type(p, TY_TYPEOF, loc);
            base->typeof_expr = p_parse_expr(p, 0);
            p_expect(p, TOK_RPAREN, "')'");
            break;
        } else if (!base && !has_any_spec && (int)prim_kind(k) >= 0) {
            base = p_alloc_type(p, prim_kind(k), loc);
            p_advance(p);
            break;
        } else if (!base && !has_any_spec && k == TOK_IDENT &&
                   p_is_type_name(p, p_cur(p)->text)) {
            base = p_alloc_type(p, TY_NAMED, loc);
            base->name = p_advance(p)->text;
            p_try_parse_type_args(p, &base->type_args,
                                  &base->type_arg_count, false);
            break;
        } else {
            break;
        }
    }

    if (!base) {
        TypeKind tk = TY_INT;
        if (has_char) {
            tk = has_unsigned ? TY_UCHAR : (has_signed ? TY_SCHAR : TY_CHAR);
        } else if (has_double) {
            tk = (long_count > 0) ? TY_LDOUBLE : TY_F64;
        } else if (has_short) {
            tk = has_unsigned ? TY_USHORT : TY_SHORT;
        } else if (long_count >= 2) {
            tk = has_unsigned ? TY_ULLONG : TY_LLONG;
        } else if (long_count == 1) {
            tk = has_unsigned ? TY_ULONG : TY_LONG;
        } else if (has_unsigned) {
            tk = TY_UINT;
        } else if (has_signed || has_int) {
            tk = TY_INT;
        } else {
            diag_error(p->diag, loc, "expected type specifier");
            tk = TY_INT;
        }
        base = p_alloc_type(p, tk, loc);
    }

    base->is_const = is_const;
    base->is_volatile = is_vol;
    base->is_restrict = is_res;
    base->is_atomic = is_atom;
    base->is_complex = is_cplx;
    return base;
}

AstType *p_parse_type(Parser *p)
{
    AstType *t = parse_base_type(p);
    for (;;) {
        if (p_check(p, TOK_STAR)) {
            SourceLoc loc = p_advance(p)->loc;
            AstType *ptr = p_alloc_type(p, TY_PTR, loc);
            ptr->base = t;
            while (p_check(p, TOK_KW_CONST) || p_check(p, TOK_KW_VOLATILE) ||
                   p_check(p, TOK_KW_RESTRICT)) {
                TokenKind k = p_advance(p)->kind;
                if (k == TOK_KW_CONST) ptr->is_const = true;
                if (k == TOK_KW_VOLATILE) ptr->is_volatile = true;
                if (k == TOK_KW_RESTRICT) ptr->is_restrict = true;
            }
            t = ptr;
        } else if (p_check(p, TOK_LBRACKET)) {
            SourceLoc loc = p_advance(p)->loc;
            if (p_match(p, TOK_RBRACKET)) {
                AstType *sl = p_alloc_type(p, TY_SLICE, loc);
                sl->base = t;
                t = sl;
            } else {
                AstExpr *len = p_parse_expr(p, 0);
                p_expect(p, TOK_RBRACKET, "']'");
                AstType *ar = p_alloc_type(p, TY_ARRAY, loc);
                ar->base = t;
                ar->array_len = len;
                t = ar;
            }
        } else if (p_check(p, TOK_BANG)) {
            SourceLoc loc = p_advance(p)->loc;
            AstType *res = p_alloc_type(p, TY_RESULT, loc);
            res->base = t;
            t = res;
        } else {
            break;
        }
    }
    return t;
}

AstType *p_parse_type_suffixes(Parser *p, AstType *base, const char **out_name)
{
    (void)out_name;
    AstType *t = base;
    while (p_check(p, TOK_LBRACKET)) {
        SourceLoc loc = p_advance(p)->loc;
        AstExpr *len = NULL;
        if (!p_check(p, TOK_RBRACKET)) {
            len = p_parse_expr(p, 0);
        }
        p_expect(p, TOK_RBRACKET, "']'");
        AstType *ar = p_alloc_type(p, TY_ARRAY, loc);
        ar->base = t;
        ar->array_len = len;
        t = ar;
    }
    return t;
}
