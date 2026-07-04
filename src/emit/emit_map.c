#include "emit/emit.h"

#include <string.h>

const char *em_map_name(Emitter *e, const AstType *mty)
{
    return std_req_map_cname(e->usage, e->arena, mty->base, mty->val_ty);
}

static bool is_scalar_int_key(Emitter *e, const AstType *kt)
{
    if (!kt) return false;
    if (kt->kind >= TY_BOOL && kt->kind <= TY_USIZE) return true;
    if (kt->kind == TY_WCHAR) return true;
    if (kt->kind == TY_NAMED) {
        AstDecl *d = s_resolve_type_decl(e->sema, kt);
        return d && d->kind == DK_ENUM;
    }
    return false;
}

static void emit_key_hash_eq(Emitter *e, StrBuf *o, const char *mname,
                             const AstType *kt)
{
    sb_printf(o, "static inline uint64_t %s_hash(", mname);
    em_type_plain(e, o, kt);
    sb_append(o, " k) {\n");
    if (kt->kind == TY_PTR || kt->kind == TY_FN || kt->kind == TY_ERROR) {
        sb_append(o,
            "    uint64_t x = (uint64_t)(uintptr_t)k;\n"
            "    x = (x ^ (x >> 32)) * 11400714819323198485ULL;\n"
            "    return x ^ (x >> 32);\n}\n");
    } else if (is_scalar_int_key(e, kt)) {
        sb_append(o,
            "    uint64_t x = (uint64_t)k;\n"
            "    x = (x ^ (x >> 32)) * 11400714819323198485ULL;\n"
            "    return x ^ (x >> 32);\n}\n");
    } else {
        sb_append(o, "    uint64_t h = 14695981039346656037ULL;\n");
        if (kt->kind == TY_STR) {
            sb_append(o,
                "    for (size_t i = 0; i < k.len; ++i) {\n"
                "        h ^= k.ptr[i]; h *= 1099511628211ULL;\n"
                "    }\n");
        } else if (kt->kind == TY_WSTR) {
            sb_append(o,
                "    const uint8_t *p = (const uint8_t *)k.ptr;\n"
                "    size_t n = k.len * sizeof(wchar_t);\n"
                "    for (size_t i = 0; i < n; ++i) {\n"
                "        h ^= p[i]; h *= 1099511628211ULL;\n"
                "    }\n");
        } else {
            sb_append(o,
                "    const uint8_t *p = (const uint8_t *)&k;\n"
                "    for (size_t i = 0; i < sizeof(k); ++i) {\n"
                "        h ^= p[i]; h *= 1099511628211ULL;\n"
                "    }\n");
        }
        sb_append(o, "    return h;\n}\n");
    }

    sb_printf(o, "static inline bool %s_eq(", mname);
    em_type_plain(e, o, kt);
    sb_append(o, " a, ");
    em_type_plain(e, o, kt);
    sb_append(o, " b) {\n");
    if (kt->kind == TY_STR) {
        sb_append(o, "    return nc_str_eq(a, b);\n}\n");
    } else if (kt->kind == TY_WSTR) {
        sb_append(o, "    return nc_wstr_eq(a, b);\n}\n");
    } else if (kt->kind == TY_NAMED) {
        sb_append(o, "    return memcmp(&a, &b, sizeof(a)) == 0;\n}\n");
    } else {
        sb_append(o, "    return a == b;\n}\n");
    }
}

static void emit_one_map(Emitter *e, const MapReq *req)
{
    StrBuf *o = &e->out;
    StrBuf mb;
    sb_init(&mb);
    sb_printf(&mb, "nc_map_%s", req->key);
    const char *m = sb_cstr(&mb);

    bool fat_sbo = (req->k_ty->kind == TY_STR || req->k_ty->kind == TY_WSTR ||
                    req->k_ty->kind == TY_NAMED ||
                    req->v_ty->kind == TY_STR || req->v_ty->kind == TY_WSTR ||
                    req->v_ty->kind == TY_NAMED);
    size_t sbo_n = fat_sbo ? 4u : 8u;

    sb_printf(o, "typedef struct %s {\n", m);
    sb_printf(o, "    uint8_t states_sbo[%zu];\n    ", sbo_n);
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " keys_sbo[%zu];\n    ", sbo_n);
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " vals_sbo[%zu];\n", sbo_n);
    sb_append(o, "    uint8_t *states;\n    ");
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " *keys;\n    ");
    em_type_plain(e, o, req->v_ty);
    sb_append(o, " *vals;\n");
    sb_printf(o,
        "    size_t len;\n    size_t used;\n    size_t cap;\n} %s;\n\n", m);

    emit_key_hash_eq(e, o, m, req->k_ty);

    sb_printf(o,
        "static inline size_t %s_cap(const %s *m) {\n"
        "    return m->cap ? m->cap : %zuu;\n"
        "}\n"
        "static inline uint8_t *%s_st(%s *m) {\n"
        "    return m->states ? m->states : m->states_sbo;\n"
        "}\n", m, m, sbo_n, m, m);
    sb_printf(o, "static inline ");
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " *%s_ks(%s *m) {\n", m, m);
    sb_append(o, "    return m->keys ? m->keys : m->keys_sbo;\n}\n");
    sb_printf(o, "static inline ");
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " *%s_vs(%s *m) {\n", m, m);
    sb_append(o, "    return m->vals ? m->vals : m->vals_sbo;\n}\n");

    bool k_str = (e->usage->rt_str_own && req->k_ty->kind == TY_STR);
    bool v_str = (e->usage->rt_str_own && req->v_ty->kind == TY_STR);
    sb_printf(o, "static inline void %s_free(%s *m) {\n", m, m);
    if (k_str || v_str) {
        sb_printf(o,
            "    size_t c = %s_cap(m);\n"
            "    uint8_t *st = %s_st(m);\n", m, m);
        if (k_str) {
            sb_printf(o, "    nc_str *ks = %s_ks(m);\n", m);
        }
        if (v_str) {
            sb_printf(o, "    nc_str *vs = %s_vs(m);\n", m);
        }
        sb_append(o, "    for (size_t i = 0; i < c; ++i) {\n"
                     "        if (st[i] == 1) {\n");
        if (k_str) sb_append(o, "            nc_str_free(&ks[i]);\n");
        if (v_str) sb_append(o, "            nc_str_free(&vs[i]);\n");
        sb_append(o, "        }\n    }\n");
    }
    sb_append(o,
        "    if (m->states) {\n"
        "        free(m->states);\n"
        "        m->states = NULL; m->keys = NULL; m->vals = NULL;\n"
        "    }\n"
        "    memset(m->states_sbo, 0, sizeof(m->states_sbo));\n"
        "    m->len = 0; m->used = 0; m->cap = 0;\n"
        "}\n");

    sb_printf(o,
        "static inline void %s_grow(%s *m) {\n"
        "    size_t oc = %s_cap(m);\n"
        "    size_t nc = (m->len * 2u < oc) ? oc : (oc * 2u);\n"
        "    uint8_t *os = %s_st(m);\n", m, m, m, m);
    sb_append(o, "    ");
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " *ok = %s_ks(m);\n    ", m);
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " *ov = %s_vs(m);\n", m);
    sb_append(o,
        "    bool was_heap = (m->states != NULL);\n"
        "    size_t ka = _Alignof(");
    em_type_plain(e, o, req->k_ty);
    sb_append(o, "), va = _Alignof(");
    em_type_plain(e, o, req->v_ty);
    sb_append(o, ");\n"
        "    size_t ko = (nc + ka - 1u) & ~(ka - 1u);\n"
        "    size_t vo = (ko + nc * sizeof(");
    em_type_plain(e, o, req->k_ty);
    sb_append(o, ") + va - 1u) & ~(va - 1u);\n"
        "    uint8_t *blk = (uint8_t *)malloc(vo + nc * sizeof(");
    em_type_plain(e, o, req->v_ty);
    sb_append(o, "));\n"
        "    if (NC_UNLIKELY(!blk)) nc_trap(\"map oom\", \"map\", 0);\n"
        "    uint8_t *ns = blk;\n"
        "    memset(ns, 0, nc);\n    ");
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " *nk = (");
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " *)(blk + ko);\n    ");
    em_type_plain(e, o, req->v_ty);
    sb_append(o, " *nv = (");
    em_type_plain(e, o, req->v_ty);
    sb_append(o, " *)(blk + vo);\n");
    sb_printf(o,
        "    m->states = ns; m->keys = nk; m->vals = nv;\n"
        "    m->cap = nc; m->len = 0; m->used = 0;\n"
        "    for (size_t i = 0; i < oc; ++i) {\n"
        "        if (os[i] != 1) continue;\n"
        "        size_t j = (size_t)(%s_hash(ok[i]) & "
        "(uint64_t)(nc - 1u));\n"
        "        while (ns[j] == 1) j = (j + 1u) & (nc - 1u);\n"
        "        ns[j] = 1; nk[j] = ok[i]; nv[j] = ov[i];\n"
        "        m->len++; m->used++;\n"
        "    }\n"
        "    if (was_heap) free(os);\n"
        "}\n", m);

    if (k_str || v_str) {
        sb_printf(o, "static inline void %s_put_mv(%s *m, ", m, m);
        em_type_plain(e, o, req->k_ty);
        sb_append(o, " k, ");
        em_type_plain(e, o, req->v_ty);
        sb_append(o, " v, bool mk, bool mv) {\n");
    } else {
        sb_printf(o, "static inline void %s_put(%s *m, ", m, m);
        em_type_plain(e, o, req->k_ty);
        sb_append(o, " k, ");
        em_type_plain(e, o, req->v_ty);
        sb_append(o, " v) {\n");
    }
    sb_printf(o,
        "    size_t c = %s_cap(m);\n"
        "    if ((m->used + 1u) * 4u >= c * 3u) { %s_grow(m); c = m->cap; }\n"
        "    uint8_t *st = %s_st(m);\n", m, m, m);
    sb_append(o, "    ");
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " *ks = %s_ks(m);\n    ", m);
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " *vs = %s_vs(m);\n", m);
    sb_printf(o,
        "    size_t idx = (size_t)(%s_hash(k) & (uint64_t)(c - 1u));\n"
        "    size_t first_tomb = c;\n"
        "    for (size_t p = 0; p < c; ++p) {\n"
        "        size_t i = (idx + p) & (c - 1u);\n"
        "        if (st[i] == 1 && %s_eq(ks[i], k)) {\n", m, m);
    if (k_str) {
        sb_append(o, "            if (mk) nc_str_free(&k);\n");
    }
    if (v_str) {
        sb_append(o,
            "            nc_str_free(&vs[i]);\n"
            "            vs[i] = mv ? v : nc_str_clone(v);\n");
    } else {
        sb_append(o, "            vs[i] = v;\n");
    }
    sb_append(o,
        "            return;\n        }\n"
        "        if (st[i] == 2 && first_tomb == c) first_tomb = i;\n"
        "        if (st[i] == 0) {\n"
        "            size_t t = (first_tomb < c) ? first_tomb : i;\n"
        "            if (st[t] == 0) m->used++;\n");
    sb_printf(o,
        "            st[t] = 1; ks[t] = %s; vs[t] = %s;\n",
        k_str ? "(mk ? k : nc_str_clone(k))" : "k",
        v_str ? "(mv ? v : nc_str_clone(v))" : "v");
    sb_append(o,
        "            m->len++; return;\n"
        "        }\n"
        "    }\n"
        "    if (first_tomb < c) {\n");
    sb_printf(o,
        "        st[first_tomb] = 1; ks[first_tomb] = %s;\n"
        "        vs[first_tomb] = %s; m->len++;\n",
        k_str ? "(mk ? k : nc_str_clone(k))" : "k",
        v_str ? "(mv ? v : nc_str_clone(v))" : "v");
    sb_append(o, "    }\n}\n");
    if (k_str || v_str) {
        sb_printf(o, "static inline void %s_put(%s *m, ", m, m);
        em_type_plain(e, o, req->k_ty);
        sb_append(o, " k, ");
        em_type_plain(e, o, req->v_ty);
        sb_printf(o, " v) { %s_put_mv(m, k, v, false, false); }\n", m);
    }

    sb_printf(o, "static inline ");
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " *%s_get(%s *m, ", m, m);
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " k) {\n");
    sb_append(o, "    if (m->len == 0u) return NULL;\n");
    sb_printf(o,
        "    size_t c = %s_cap(m);\n"
        "    uint8_t *st = %s_st(m);\n", m, m);
    sb_append(o, "    ");
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " *ks = %s_ks(m);\n    ", m);
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " *vs = %s_vs(m);\n", m);
    sb_printf(o,
        "    size_t idx = (size_t)(%s_hash(k) & (uint64_t)(c - 1u));\n"
        "    for (size_t p = 0; p < c; ++p) {\n"
        "        size_t i = (idx + p) & (c - 1u);\n"
        "        if (st[i] == 0) return NULL;\n"
        "        if (st[i] == 1 && %s_eq(ks[i], k)) return &vs[i];\n"
        "    }\n"
        "    return NULL;\n"
        "}\n", m, m);

    sb_printf(o, "static inline ");
    em_type_plain(e, o, req->v_ty);
    sb_printf(o, " %s_at(%s *m, ", m, m);
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " k, const char *f, int l) {\n    ");
    em_type_plain(e, o, req->v_ty);
    sb_printf(o,
        " *p = %s_get(m, k);\n"
        "    if (!p) nc_trap(\"map key not found\", f, l);\n"
        "    return *p;\n"
        "}\n", m);

    sb_printf(o, "static inline bool %s_has(%s *m, ", m, m);
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " k) { return %s_get(m, k) != NULL; }\n", m);

    sb_printf(o, "static inline bool %s_remove(%s *m, ", m, m);
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " k) {\n");
    sb_append(o, "    if (m->len == 0u) return false;\n");
    sb_printf(o,
        "    size_t c = %s_cap(m);\n"
        "    uint8_t *st = %s_st(m);\n", m, m);
    sb_append(o, "    ");
    em_type_plain(e, o, req->k_ty);
    sb_printf(o, " *ks = %s_ks(m);\n", m);
    if (v_str) sb_printf(o, "    nc_str *vs = %s_vs(m);\n", m);
    sb_printf(o,
        "    size_t idx = (size_t)(%s_hash(k) & (uint64_t)(c - 1u));\n"
        "    for (size_t p = 0; p < c; ++p) {\n"
        "        size_t i = (idx + p) & (c - 1u);\n"
        "        if (st[i] == 0) return false;\n"
        "        if (st[i] == 1 && %s_eq(ks[i], k)) {\n", m, m);
    if (k_str) sb_append(o, "            nc_str_free(&ks[i]);\n");
    if (v_str) sb_append(o, "            nc_str_free(&vs[i]);\n");
    sb_append(o,
        "            st[i] = 2; m->len--; return true;\n"
        "        }\n"
        "    }\n"
        "    return false;\n"
        "}\n");

    sb_printf(o,
        "static inline %s %s_clone(const %s *src) {\n"
        "    %s dst = {0};\n"
        "    size_t c = %s_cap(src);\n"
        "    const uint8_t *st = src->states ? src->states"
        " : src->states_sbo;\n",
        m, m, m, m, m);
    sb_append(o, "    const ");
    em_type_plain(e, o, req->k_ty);
    sb_append(o, " *ks = src->keys ? src->keys : src->keys_sbo;\n    const ");
    em_type_plain(e, o, req->v_ty);
    sb_append(o, " *vs = src->vals ? src->vals : src->vals_sbo;\n");
    sb_printf(o,
        "    for (size_t i = 0; i < c; ++i) {\n"
        "        if (st[i] == 1) %s_put(&dst, ks[i], vs[i]);\n"
        "    }\n"
        "    return dst;\n"
        "}\n\n", m);

    sb_free(&mb);
}

void em_maps(Emitter *e)
{
    for (size_t i = 0; i < e->usage->map_count; ++i) {
        emit_one_map(e, &e->usage->maps[i]);
    }
}

void em_map_lit(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    const AstType *mty = ex->target_type;
    const char *mname = em_map_name(e, mty);
    const char *mt = em_tmp(e, "mp");
    bool k_str = (e->usage->rt_str_own && mty->base->kind == TY_STR);
    bool v_str = (e->usage->rt_str_own && mty->val_ty->kind == TY_STR);
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "%s %s = {0};\n", mname, mt);
    for (size_t i = 0; i < ex->init_count; ++i) {
        const AstExpr *kx = ex->inits[i].index_expr;
        const AstExpr *vx = ex->inits[i].value;
        bool mk = (k_str && em_is_str_rvalue(kx));
        bool mv = (v_str && em_is_str_rvalue(vx));
        StrBuf kb, vb;
        sb_init(&kb);
        sb_init(&vb);
        if (mk) em_expr(e, &kb, kx, mty->base);
        else em_arg_maybe_slice(e, &kb, kx, mty->base);
        if (mv) em_expr(e, &vb, vx, mty->val_ty);
        else em_arg_maybe_slice(e, &vb, vx, mty->val_ty);
        em_indent(e, &e->pre);
        if (mk || mv) {
            sb_printf(&e->pre, "%s_put_mv(&%s, %s, %s, %s, %s);\n",
                      mname, mt, sb_cstr(&kb), sb_cstr(&vb),
                      mk ? "true" : "false", mv ? "true" : "false");
        } else {
            sb_printf(&e->pre, "%s_put(&%s, %s, %s);\n",
                      mname, mt, sb_cstr(&kb), sb_cstr(&vb));
        }
        sb_free(&kb);
        sb_free(&vb);
    }
    sb_append(sb, mt);
}

bool em_map_call(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    if (!ex->a || ex->a->kind != EX_MEMBER || ex->a->is_static_ref) {
        return false;
    }
    const AstExpr *recv = ex->a->a;
    if (!recv || !recv->ty) return false;
    bool is_ptr = (recv->ty->kind == TY_PTR);
    const AstType *mt = is_ptr ? recv->ty->base : recv->ty;
    if (!mt || mt->kind != TY_MAP) return false;

    const char *mn = ex->a->text;
    const char *mname = em_map_name(e, mt);
    if (strcmp(mn, "free") == 0) {
        sb_printf(sb, "%s_free(%s", mname, is_ptr ? "" : "&");
        em_expr(e, sb, recv, NULL);
        sb_append_c(sb, ')');
        return true;
    }
    if (strcmp(mn, "get") == 0 || strcmp(mn, "has") == 0 ||
        strcmp(mn, "remove") == 0) {
        sb_printf(sb, "%s_%s(%s", mname, mn, is_ptr ? "" : "&");
        em_expr(e, sb, recv, NULL);
        sb_append(sb, ", ");
        em_arg_maybe_slice(e, sb, ex->args[0], mt->base);
        sb_append_c(sb, ')');
        return true;
    }
    return false;
}

void em_map_for(Emitter *e, const AstStmt *st)
{
    const AstType *mt = st->expr->ty;
    const char *mn = em_map_name(e, mt);
    const char *cap_t = em_tmp(e, "mc");
    const char *st_t = em_tmp(e, "ms");
    const char *ks_t = em_tmp(e, "mk");
    const char *vs_t = em_tmp(e, "mv");
    const char *ix = em_tmp(e, "mi");
    em_indent(e, &e->out);
    sb_printf(&e->out, "size_t %s = %s_cap(&", cap_t, mn);
    em_expr(e, &e->out, st->expr, NULL);
    sb_append(&e->out, ");\n");
    em_indent(e, &e->out);
    sb_printf(&e->out, "uint8_t *%s = %s_st(&", st_t, mn);
    em_expr(e, &e->out, st->expr, NULL);
    sb_append(&e->out, ");\n");
    em_indent(e, &e->out);
    em_type_plain(e, &e->out, mt->base);
    sb_printf(&e->out, " *%s = %s_ks(&", ks_t, mn);
    em_expr(e, &e->out, st->expr, NULL);
    sb_append(&e->out, ");\n");
    em_indent(e, &e->out);
    em_type_plain(e, &e->out, mt->val_ty);
    sb_printf(&e->out, " *%s = %s_vs(&", vs_t, mn);
    em_expr(e, &e->out, st->expr, NULL);
    sb_append(&e->out, ");\n");
    em_indent(e, &e->out);
    sb_printf(&e->out, "for (size_t %s = 0; %s < %s; ++%s) {\n",
              ix, ix, cap_t, ix);
    e->indent++;
    em_indent(e, &e->out);
    sb_printf(&e->out, "if (%s[%s] != 1) continue;\n", st_t, ix);
    bool disc_k = (st->name && st->name[0] == '_' && st->name[1] == '\0');
    const char *kvar = disc_k ? em_tmp(e, "u") : st->name;
    em_indent(e, &e->out);
    em_type(e, &e->out, st->var_type, kvar);
    sb_printf(&e->out, " = %s[%s];\n", ks_t, ix);
    if (disc_k) {
        em_indent(e, &e->out);
        sb_printf(&e->out, "(void)%s;\n", kvar);
    }
    if (st->name2) {
        bool disc_v = (st->name2[0] == '_' && st->name2[1] == '\0');
        const char *vvar = disc_v ? em_tmp(e, "u") : st->name2;
        em_indent(e, &e->out);
        em_type(e, &e->out, st->var_type2, vvar);
        sb_printf(&e->out, " = %s%s[%s];\n",
                  (st->var_type2 && st->var_type2->kind == TY_PTR) ? "&" : "",
                  vs_t, ix);
        if (disc_v) {
            em_indent(e, &e->out);
            sb_printf(&e->out, "(void)%s;\n", vvar);
        }
    }
    em_stmt(e, st->then_stmt);
    e->indent--;
    em_indent(e, &e->out);
    sb_append(&e->out, "}\n");
}
