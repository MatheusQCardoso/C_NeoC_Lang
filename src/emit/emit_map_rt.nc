/* NeoC self-hosted map<K, V> runtime generator */

include "emit_types"

static bool nc_is_scalar_int_key(Emitter *e, const AstType *kt) {
    if (kt == nil) return false
    if (kt->kind >= .TY_BOOL && kt->kind <= .TY_USIZE) return true
    if (kt->kind == .TY_WCHAR) return true
    if (kt->kind == .TY_NAMED) {
        AstDecl *d = nc_s_resolve_type_decl(e->sema, kt)
        return d != nil && d->kind == .DK_ENUM
    }
    return false
}

static void nc_emit_key_hash_eq(Emitter *e, StrBuf *o, const char *mname,
                                const AstType *kt) {
    nc_sb_printf(o, "static inline uint64_t %s_hash(", mname)
    nc_em_type_plain(e, o, kt)
    nc_sb_append(o, " k) {\n")
    if (kt->kind == .TY_PTR || kt->kind == .TY_FN || kt->kind == .TY_ERROR) {
        nc_sb_append(o, "    uint64_t x = (uint64_t)(uintptr_t)k;\n")
        nc_sb_append(o, "    x = (x^(x>>32)) * 11400714819323198485ULL;\n")
        nc_sb_append(o, "    return x ^ (x >> 32);\n}\n")
    } else if (nc_is_scalar_int_key(e, kt)) {
        nc_sb_append(o, "    uint64_t x = (uint64_t)k;\n")
        nc_sb_append(o, "    x = (x^(x>>32)) * 11400714819323198485ULL;\n")
        nc_sb_append(o, "    return x ^ (x >> 32);\n}\n")
    } else {
        nc_sb_append(o, "    uint64_t h = 14695981039346656037ULL;\n")
        if (kt->kind == .TY_STR) {
            nc_sb_append(o, "    for (size_t i = 0; i < k.len; ++i) {\n")
            nc_sb_append(o, "        h ^= k.ptr[i]; h *= 1099511628211ULL;\n")
            nc_sb_append(o, "    }\n")
        } else if (kt->kind == .TY_WSTR) {
            nc_sb_append(o, "    const uint8_t *p = (const uint8_t *)k.ptr;\n")
            nc_sb_append(o, "    size_t n = k.len * sizeof(wchar_t);\n")
            nc_sb_append(o, "    for (size_t i = 0; i < n; ++i) {\n")
            nc_sb_append(o, "        h ^= p[i]; h *= 1099511628211ULL;\n")
            nc_sb_append(o, "    }\n")
        } else {
            nc_sb_append(o, "    const uint8_t *p = (const uint8_t *)&k;\n")
            nc_sb_append(o, "    for (size_t i = 0; i < sizeof(k); ++i) {\n")
            nc_sb_append(o, "        h ^= p[i]; h *= 1099511628211ULL;\n")
            nc_sb_append(o, "    }\n")
        }
        nc_sb_append(o, "    return h;\n}\n")
    }
    nc_sb_printf(o, "static inline bool %s_eq(", mname)
    nc_em_type_plain(e, o, kt)
    nc_sb_append(o, " a, ")
    nc_em_type_plain(e, o, kt)
    nc_sb_append(o, " b) {\n")
    if (kt->kind == .TY_STR) {
        nc_sb_append(o, "    return nc_str_eq(a, b);\n}\n")
    } else if (kt->kind == .TY_WSTR) {
        nc_sb_append(o, "    return nc_wstr_eq(a, b);\n}\n")
    } else if (kt->kind == .TY_NAMED) {
        nc_sb_append(o, "    return memcmp(&a, &b, sizeof(a)) == 0;\n}\n")
    } else {
        nc_sb_append(o, "    return a == b;\n}\n")
    }
}

static bool nc_map_is_builtin_kv(const MapReq *req) {
    return req->k_ty->kind != .TY_NAMED && req->v_ty->kind != .TY_NAMED
}

static void nc_emit_map_struct(Emitter *e, const MapReq *req) {
    StrBuf *o = &e->out
    bool fat = (req->k_ty->kind == .TY_STR || req->k_ty->kind == .TY_WSTR ||
                req->k_ty->kind == .TY_NAMED || req->v_ty->kind == .TY_STR ||
                req->v_ty->kind == .TY_WSTR || req->v_ty->kind == .TY_NAMED)
    usize sbo_n = fat ? 4 : 8
    nc_sb_printf(o, "typedef struct nc_map_%s {\n", req->key)
    nc_sb_printf(o, "    uint8_t states_sbo[%zu];\n    ", sbo_n)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_printf(o, " keys_sbo[%zu];\n    ", sbo_n)
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " vals_sbo[%zu];\n", sbo_n)
    nc_sb_append(o, "    uint8_t *states;\n    ")
    nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " *keys;\n    ")
    nc_em_type_plain(e, o, req->v_ty); nc_sb_append(o, " *vals;\n")
    nc_sb_printf(o, "    size_t len, used, cap;\n} nc_map_%s;\n\n", req->key)
}

void nc_em_map_typedefs(Emitter *e) {
    for (usize i = 0; i < e->usage->map_count; ++i) {
        if (nc_map_is_builtin_kv(&e->usage->maps[i])) {
            nc_emit_map_struct(e, &e->usage->maps[i])
        }
    }
}

static void nc_emit_one_map(Emitter *e, const MapReq *req) {
    StrBuf *o = &e->out
    StrBuf mb
    nc_sb_init(&mb)
    nc_sb_printf(&mb, "nc_map_%s", req->key)
    const char *m = nc_sb_cstr(&mb)
    bool fat = (req->k_ty->kind == .TY_STR || req->k_ty->kind == .TY_WSTR ||
                req->k_ty->kind == .TY_NAMED || req->v_ty->kind == .TY_STR ||
                req->v_ty->kind == .TY_WSTR || req->v_ty->kind == .TY_NAMED)
    usize sbo_n = fat ? 4 : 8

    if (!nc_map_is_builtin_kv(req)) {
        nc_emit_map_struct(e, req)
    }
    nc_emit_key_hash_eq(e, o, m, req->k_ty)

    nc_sb_printf(o, "static inline size_t %s_cap(const %s *m) {\n", m, m)
    nc_sb_printf(o, "    return m->cap ? m->cap : %zuu;\n}\n", sbo_n)
    nc_sb_printf(o, "static inline uint8_t *%s_st(%s *m) {\n", m, m)
    nc_sb_append(o, "    return m->states ? m->states : m->states_sbo;\n}\n")
    nc_sb_append(o, "static inline ")
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_printf(o, " *%s_ks(%s *m) {\n", m, m)
    nc_sb_append(o, "    return m->keys ? m->keys : m->keys_sbo;\n}\n")
    nc_sb_append(o, "static inline ")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " *%s_vs(%s *m) {\n", m, m)
    nc_sb_append(o, "    return m->vals ? m->vals : m->vals_sbo;\n}\n")

    bool k_str = (e->usage->rt_str_own && req->k_ty->kind == .TY_STR)
    bool v_str = (e->usage->rt_str_own && req->v_ty->kind == .TY_STR)
    nc_sb_printf(o, "static inline void %s_free(%s *m) {\n", m, m)
    if (k_str || v_str) {
        nc_sb_printf(o, "    size_t c = %s_cap(m);\n", m)
        nc_sb_printf(o, "    uint8_t *st = %s_st(m);\n", m)
        if (k_str) nc_sb_printf(o, "    nc_str *ks = %s_ks(m);\n", m)
        if (v_str) nc_sb_printf(o, "    nc_str *vs = %s_vs(m);\n", m)
        nc_sb_append(o, "    for (size_t i = 0; i < c; ++i) {\n")
        nc_sb_append(o, "        if (st[i] == 1) {\n")
        if (k_str) nc_sb_append(o, "            nc_str_free(&ks[i]);\n")
        if (v_str) nc_sb_append(o, "            nc_str_free(&vs[i]);\n")
        nc_sb_append(o, "        }\n    }\n")
    }
    nc_sb_append(o, "    if (m->states) { free(m->states); ")
    nc_sb_append(o, "m->states = NULL; m->keys = NULL; m->vals = NULL; }\n")
    nc_sb_append(o, "    memset(m->states_sbo, 0, sizeof(m->states_sbo));\n")
    nc_sb_append(o, "    m->len = 0; m->used = 0; m->cap = 0;\n}\n")

    nc_sb_printf(o, "static inline void %s_grow(%s *m) {\n", m, m)
    nc_sb_printf(o, "    size_t oc = %s_cap(m);\n", m)
    nc_sb_append(o, "    size_t nc = (m->len * 2u < oc) ? oc : (oc * 2u);\n")
    nc_sb_printf(o, "    uint8_t *os = %s_st(m);\n    ", m)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_printf(o, " *ok = %s_ks(m);\n    ", m)
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " *ov = %s_vs(m);\n", m)
    nc_sb_append(o, "    bool was_heap = (m->states != NULL);\n")
    nc_sb_append(o, "    size_t ka = _Alignof(")
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_append(o, "), va = _Alignof(")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_append(o, ");\n    size_t ko = (nc + ka - 1u) & ~(ka - 1u);\n")
    nc_sb_append(o, "    size_t vo = (ko + nc * sizeof(")
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_append(o, ") + va - 1u) & ~(va - 1u);\n")
    nc_sb_append(o, "    uint8_t *blk = (uint8_t *)malloc(vo + nc*sizeof(")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_append(o, "));\n    if (NC_UNLIKELY(!blk)) ")
    nc_sb_append(o, "nc_trap(\"map oom\", \"map\", 0);\n")
    nc_sb_append(o, "    uint8_t *ns = blk; memset(ns, 0, nc);\n    ")
    nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " *nk = (")
    nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " *)(blk + ko);\n    ")
    nc_em_type_plain(e, o, req->v_ty); nc_sb_append(o, " *nv = (")
    nc_em_type_plain(e, o, req->v_ty); nc_sb_append(o, " *)(blk + vo);\n")
    nc_sb_append(o, "    m->states = ns; m->keys = nk; m->vals = nv;\n")
    nc_sb_append(o, "    m->cap = nc; m->len = 0; m->used = 0;\n")
    nc_sb_append(o, "    for (size_t i = 0; i < oc; ++i) {\n")
    nc_sb_append(o, "        if (os[i] != 1) continue;\n")
    nc_sb_printf(o, "        size_t j = (size_t)(%s_hash(ok[i]) & ", m)
    nc_sb_append(o, "(uint64_t)(nc - 1u));\n")
    nc_sb_append(o, "        while (ns[j] == 1) j = (j + 1u) & (nc - 1u);\n")
    nc_sb_append(o, "        ns[j] = 1; nk[j] = ok[i]; nv[j] = ov[i];\n")
    nc_sb_append(o, "        m->len++; m->used++;\n    }\n")
    nc_sb_append(o, "    if (was_heap) free(os);\n}\n")

    if (k_str || v_str) {
        nc_sb_printf(o, "static inline void %s_put_mv(%s *m, ", m, m)
        nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " k, ")
        nc_em_type_plain(e, o, req->v_ty)
        nc_sb_append(o, " v, bool mk, bool mv) {\n")
    } else {
        nc_sb_printf(o, "static inline void %s_put(%s *m, ", m, m)
        nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " k, ")
        nc_em_type_plain(e, o, req->v_ty); nc_sb_append(o, " v) {\n")
    }
    nc_sb_printf(o, "    size_t c = %s_cap(m);\n", m)
    nc_sb_printf(o, "    if ((m->used+1u)*4u >= c*3u) ")
    nc_sb_printf(o, "{ %s_grow(m); c=m->cap; }", m)
    nc_sb_printf(o, "\n    uint8_t *st = %s_st(m);\n    ", m)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_printf(o, " *ks = %s_ks(m);\n    ", m)
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " *vs = %s_vs(m);\n", m)
    nc_sb_printf(o, "    size_t idx = (size_t)(%s_hash(k) & ", m)
    nc_sb_append(o, "(uint64_t)(c - 1u)), first_tomb = c;\n")
    nc_sb_append(o, "    for (size_t p = 0; p < c; ++p) {\n")
    nc_sb_append(o, "        size_t i = (idx + p) & (c - 1u);\n")
    nc_sb_printf(o, "        if (st[i] == 1 && %s_eq(ks[i], k)) {\n", m)
    if (k_str) nc_sb_append(o, "            if (mk) nc_str_free(&k);\n")
    if (v_str) {
        nc_sb_append(o, "            nc_str_free(&vs[i]);\n")
        nc_sb_append(o, "            vs[i] = mv ? v : nc_str_clone(v);\n")
    } else {
        nc_sb_append(o, "            vs[i] = v;\n")
    }
    nc_sb_append(o, "            return;\n        }\n")
    nc_sb_append(o, "        if (st[i] == 2 && first_tomb == c) ")
    nc_sb_append(o, "first_tomb = i;\n        if (st[i] == 0) {\n")
    nc_sb_append(o, "            size_t t = (first_tomb < c) ? ")
    nc_sb_append(o, "first_tomb : i;\n")
    nc_sb_append(o, "            if (st[t] == 0) m->used++;\n")
    const char *ke = k_str ? "(mk ? k : nc_str_clone(k))" : "k"
    const char *ve = v_str ? "(mv ? v : nc_str_clone(v))" : "v"
    nc_sb_printf(o, "            st[t]=1; ks[t]=%s; vs[t]=%s;\n", ke, ve)
    nc_sb_append(o, "            m->len++; return;\n        }\n    }\n")
    nc_sb_append(o, "    if (first_tomb < c) {\n")
    nc_sb_printf(o, "        st[first_tomb]=1; ks[first_tomb]=%s;\n", ke)
    nc_sb_printf(o, "        vs[first_tomb]=%s; m->len++;\n    }\n}\n", ve)
    if (k_str || v_str) {
        nc_sb_printf(o, "static inline void %s_put(%s *m, ", m, m)
        nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " k, ")
        nc_em_type_plain(e, o, req->v_ty)
        nc_sb_printf(o, " v) { %s_put_mv(m, k, v, false, false); }\n", m)
    }

    nc_sb_append(o, "static inline ")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " *%s_get(%s *m, ", m, m)
    nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " k) {\n")
    nc_sb_append(o, "    if (m->len == 0u) return NULL;\n")
    nc_sb_printf(o, "    size_t c = %s_cap(m);\n", m)
    nc_sb_printf(o, "    uint8_t *st = %s_st(m);\n    ", m)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_printf(o, " *ks = %s_ks(m);\n    ", m)
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " *vs = %s_vs(m);\n", m)
    nc_sb_printf(o, "    size_t idx = (size_t)(%s_hash(k) & ", m)
    nc_sb_append(o, "(uint64_t)(c - 1u));\n")
    nc_sb_append(o, "    for (size_t p = 0; p < c; ++p) {\n")
    nc_sb_append(o, "        size_t i = (idx + p) & (c - 1u);\n")
    nc_sb_append(o, "        if (st[i] == 0) return NULL;\n")
    nc_sb_printf(o, "        if (st[i]==1 && %s_eq(ks[i],k)) ", m)
    nc_sb_append(o, "return &vs[i];\n    }\n    return NULL;\n}\n")

    nc_sb_append(o, "static inline ")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " %s_at(%s *m, ", m, m)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_append(o, " k, const char *f, int l) {\n    ")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_printf(o, " *p = %s_get(m, k);\n", m)
    nc_sb_append(o, "    if (!p) nc_trap(\"map key not found\", f, l);\n")
    nc_sb_append(o, "    return *p;\n}\n")
    nc_sb_printf(o, "static inline bool %s_has(const %s *m, ", m, m)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_append(o, " k) {\n    if (m->len == 0u) return false;\n")
    nc_sb_printf(o, "    size_t c = %s_cap(m);\n", m)
    nc_sb_append(o, "    const uint8_t *st = m->states ? m->states")
    nc_sb_append(o, " : m->states_sbo;\n    const ")
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_append(o, " *ks = m->keys ? m->keys : m->keys_sbo;\n")
    nc_sb_printf(o, "    size_t idx = (size_t)(%s_hash(k) & ", m)
    nc_sb_append(o, "(uint64_t)(c - 1u));\n")
    nc_sb_append(o, "    for (size_t p = 0; p < c; ++p) {\n")
    nc_sb_append(o, "        size_t i = (idx + p) & (c - 1u);\n")
    nc_sb_append(o, "        if (st[i] == 0) return false;\n")
    nc_sb_printf(o, "        if (st[i]==1 && %s_eq(ks[i],k)) ", m)
    nc_sb_append(o, "return true;\n    }\n    return false;\n}\n")

    nc_sb_printf(o, "static inline bool %s_remove(%s *m, ", m, m)
    nc_em_type_plain(e, o, req->k_ty); nc_sb_append(o, " k) {\n")
    nc_sb_append(o, "    if (m->len == 0u) return false;\n")
    nc_sb_printf(o, "    size_t c = %s_cap(m);\n", m)
    nc_sb_printf(o, "    uint8_t *st = %s_st(m);\n    ", m)
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_printf(o, " *ks = %s_ks(m);\n", m)
    if (v_str) nc_sb_printf(o, "    nc_str *vs = %s_vs(m);\n", m)
    nc_sb_printf(o, "    size_t idx = (size_t)(%s_hash(k) & ", m)
    nc_sb_append(o, "(uint64_t)(c - 1u));\n")
    nc_sb_append(o, "    for (size_t p = 0; p < c; ++p) {\n")
    nc_sb_append(o, "        size_t i = (idx + p) & (c - 1u);\n")
    nc_sb_append(o, "        if (st[i] == 0) return false;\n")
    nc_sb_printf(o, "        if (st[i] == 1 && %s_eq(ks[i], k)) {\n", m)
    if (k_str) nc_sb_append(o, "            nc_str_free(&ks[i]);\n")
    if (v_str) nc_sb_append(o, "            nc_str_free(&vs[i]);\n")
    nc_sb_append(o, "            st[i] = 2; m->len--; return true;\n")
    nc_sb_append(o, "        }\n    }\n    return false;\n}\n")

    nc_sb_printf(o, "static inline %s %s_clone(const %s *src) {\n", m, m, m)
    nc_sb_printf(o, "    %s dst = {0};\n    size_t c = %s_cap(src);\n", m, m)
    nc_sb_append(o, "    const uint8_t *st = src->states ? src->states")
    nc_sb_append(o, " : src->states_sbo;\n    const ")
    nc_em_type_plain(e, o, req->k_ty)
    nc_sb_append(o, " *ks = src->keys ? src->keys : src->keys_sbo;\n    const ")
    nc_em_type_plain(e, o, req->v_ty)
    nc_sb_append(o, " *vs = src->vals ? src->vals : src->vals_sbo;\n")
    nc_sb_append(o, "    for (size_t i = 0; i < c; ++i)\n")
    nc_sb_printf(o, "        if (st[i] == 1) %s_put(&dst, ks[i], vs[i]);\n", m)
    nc_sb_append(o, "    return dst;\n}\n\n")
    nc_sb_free(&mb)
}

void nc_em_maps(Emitter *e) {
    for (usize i = 0; i < e->usage->map_count; ++i) {
        nc_emit_one_map(e, &e->usage->maps[i])
    }
}
