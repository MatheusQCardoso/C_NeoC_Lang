/* NeoC self-hosted semantic analyzer core */

include "sema_types"
include "sema_prim"
include "sema_clone"
include "sema_gen"
include "sema_member"
include "sema_call"
include "sema_stmt"
include "sema_expr"

void nc_s_push_scope(Sema *s) {
    if (s->scope_depth < 256) {
        s->scope_marks[s->scope_depth] = s->local_count
        s->scope_depth += 1
    }
    s->scope = &s->local_sentinel
}

void nc_s_pop_scope(Sema *s) {
    if (s->scope_depth > 0) {
        s->scope_depth -= 1
        s->local_count = s->scope_marks[s->scope_depth]
    }
    s->scope = (s->scope_depth > 0) ? &s->local_sentinel : s->global
}

static u32 nc_hash_mix_str(u32 h, const char *s) {
    for (const u8 *p = (const u8 *)s; *p != 0; ++p) {
        h ^= *p
        h *= 16777619u
    }
    return h
}

static u32 nc_hash_cstr(const char *s) {
    return nc_hash_mix_str(2166136261u, s)
}

static u32 nc_hash_pair(const char *a, const char *b) {
    u32 h = nc_hash_mix_str(2166136261u, a)
    h = (h ^ 0xFFu) * 16777619u
    return nc_hash_mix_str(h, b)
}

static bool nc_s_str_eq(const char *a, const char *b) {
    return a == b || strcmp(a, b) == 0
}

static bool nc_sym_matches_table(const Symbol *sym, i32 which) {
    if (sym->name == nil) return false
    if (which == 0) return sym->owner_type == nil
    if (which == 1) {
        return sym->kind == .SYM_TYPE || sym->kind == .SYM_ENUM ||
               sym->kind == .SYM_ERROR
    }
    return sym->kind == .SYM_METHOD && sym->owner_type != nil
}

static void nc_sym_hash_link(Symbol *sym, SymHash *h, usize idx, i32 which) {
    u32 hv = (which == 2) ? nc_hash_pair(sym->owner_type, sym->name) : 0
    if (which != 2) hv = nc_hash_cstr(sym->name)
    usize b = (usize)(hv & (u32)(h->cap - 1))
    if (which == 1) sym->g_type_next = h->heads[b]
    else sym->g_sym_next = h->heads[b]
    h->heads[b] = (u32)(idx + 1)
    h->count += 1
}

static void nc_sym_hash_insert(Sema *s, SymHash *h, usize idx, i32 which) {
    if ((h->count + 1) * 2 >= h->cap) {
        usize nc = h->cap ? h->cap * 2 : 128
        h->heads = (u32 *)nc_arena_alloc_zero(s->arena, nc * sizeof(u32))
        h->cap = nc
        h->count = 0
        for (usize i = 0; i < s->global->count; ++i) {
            Symbol *cur = &s->global->syms[i]
            if (nc_sym_matches_table(cur, which)) {
                nc_sym_hash_link(cur, h, i, which)
            }
        }
        return
    }
    nc_sym_hash_link(&s->global->syms[idx], h, idx, which)
}

static void nc_s_index_global(Sema *s, usize idx) {
    Symbol *sym = &s->global->syms[idx]
    if (nc_sym_matches_table(sym, 0)) nc_sym_hash_insert(s, &s->g_syms, idx, 0)
    if (nc_sym_matches_table(sym, 1)) nc_sym_hash_insert(s, &s->g_types, idx, 1)
    if (nc_sym_matches_table(sym, 2)) {
        nc_sym_hash_insert(s, &s->g_methods, idx, 2)
    }
}

Symbol *nc_s_add_sym(Sema *s, Scope *sc, SymKind kind, const char *name,
                     AstType *ty, AstDecl *decl) {
    if (kind == .SYM_VAR && name != nil && name[0] == '_' && name[1] == '\0') {
        return nil
    }
    Symbol *sym = nil
    usize idx = 0
    if (sc != s->global) {
        if (s->local_count == s->local_cap) {
            usize nc = s->local_cap ? s->local_cap * 2 : 64
            Symbol *ns = (Symbol *)nc_arena_alloc(s->arena, nc * sizeof(Symbol))
            if (s->local_count > 0) {
                memcpy(ns, s->locals, s->local_count * sizeof(Symbol))
            }
            s->locals = ns
            s->local_cap = nc
        }
        sym = &s->locals[s->local_count]
        s->local_count += 1
    } else {
        if (sc->count == sc->cap) {
            usize nc = sc->cap ? sc->cap * 2 : 32
            Symbol *ns = (Symbol *)nc_arena_alloc(s->arena, nc * sizeof(Symbol))
            if (sc->count > 0) {
                memcpy(ns, sc->syms, sc->count * sizeof(Symbol))
            }
            sc->syms = ns
            sc->cap = nc
        }
        idx = sc->count
        sc->count += 1
        sym = &sc->syms[idx]
    }
    memset(sym, 0, sizeof(Symbol))
    sym->kind = kind
    sym->name = name
    sym->ty = ty
    sym->decl = decl
    if (decl != nil) {
        sym->owner_type = decl->owner_type
        sym->c_name = decl->c_name
        sym->file_id = decl->file_id
        sym->is_static = decl->is_static
    }
    if (ty != nil) sym->is_const = ty->is_const
    if (sc == s->global) nc_s_index_global(s, idx)
    return sym
}

Symbol *nc_s_lookup(Sema *s, const char *name) {
    if (name == nil) return nil
    for (usize i = s->local_count; i > s->local_base; --i) {
        Symbol *sym = &s->locals[i - 1]
        if (sym->owner_type == nil && sym->name != nil &&
            nc_s_str_eq(sym->name, name)) {
            return sym
        }
    }
    if (s->g_syms.cap == 0) return nil
    usize b = (usize)(nc_hash_cstr(name) & (u32)(s->g_syms.cap - 1))
    u32 cur = s->g_syms.heads[b]
    while (cur != 0) {
        Symbol *sym = &s->global->syms[cur - 1]
        cur = sym->g_sym_next
        if (sym->is_static && sym->file_id != s->cur_file_id) continue
        if (nc_s_str_eq(sym->name, name)) return sym
    }
    return nil
}

Symbol *nc_s_lookup_method(Sema *s, const char *owner, const char *name) {
    if (owner == nil || name == nil || s->g_methods.cap == 0) return nil
    usize b = (usize)(nc_hash_pair(owner, name) & (u32)(s->g_methods.cap - 1))
    u32 cur = s->g_methods.heads[b]
    while (cur != 0) {
        Symbol *sym = &s->global->syms[cur - 1]
        cur = sym->g_sym_next
        if (nc_s_str_eq(sym->owner_type, owner) &&
            nc_s_str_eq(sym->name, name)) {
            return sym
        }
    }
    return nil
}

Symbol *nc_s_lookup_type(Sema *s, const char *name) {
    if (name == nil || s->g_types.cap == 0) return nil
    usize b = (usize)(nc_hash_cstr(name) & (u32)(s->g_types.cap - 1))
    u32 cur = s->g_types.heads[b]
    while (cur != 0) {
        Symbol *sym = &s->global->syms[cur - 1]
        cur = sym->g_type_next
        if (nc_s_str_eq(sym->name, name)) return sym
    }
    return nil
}

AstType *nc_s_unwrap_typedef(Sema *s, AstType *ty) {
    i32 guard_cnt = 0
    while (ty != nil && ty->kind == .TY_NAMED && guard_cnt < 16) {
        guard_cnt += 1
        Symbol *sym = nc_s_lookup_type(s, ty->name)
        if (sym == nil || sym->kind != .SYM_TYPE || sym->decl == nil ||
            sym->decl->kind != .DK_TYPEDEF || sym->decl->ty == nil) {
            break
        }
        bool is_c = ty->is_const
        ty = sym->decl->ty
        if (is_c && !ty->is_const) {
            AstType *cp = (AstType *)nc_arena_alloc(s->arena, sizeof(AstType))
            *cp = *ty
            cp->is_const = true
            ty = cp
        }
    }
    return ty
}

AstDecl *nc_s_resolve_type_decl(Sema *s, const AstType *ty) {
    if (ty == nil) return nil
    if (ty->kind == .TY_NAMED) {
        Symbol *sym = nc_s_lookup_type(s, ty->name)
        if (sym == nil) return nil
        if (sym->decl != nil && sym->decl->kind == .DK_TYPEDEF &&
            sym->decl->ty != nil) {
            return nc_s_resolve_type_decl(s, sym->decl->ty)
        }
        return sym->decl
    }
    return nil
}

AstType *nc_s_make_type(Sema *s, TypeKind kind, SourceLoc loc) {
    AstType *t = (AstType *)nc_arena_alloc_zero(s->arena, sizeof(AstType))
    t->kind = kind
    t->loc = loc
    return t
}

AstType *nc_s_prim_type(Sema *s, TypeKind kind) {
    SourceLoc none = { .file_id = 0, .line = 0, .col = 0, .len = 0 }
    if ((usize)kind >= 32) return nc_s_make_type(s, kind, none)
    if (s->prim_cache[(usize)kind] == nil) {
        s->prim_cache[(usize)kind] = nc_s_make_type(s, kind, none)
    }
    return s->prim_cache[(usize)kind]
}

AstType *nc_s_prim_const_type(Sema *s, TypeKind kind) {
    SourceLoc none = { .file_id = 0, .line = 0, .col = 0, .len = 0 }
    if ((usize)kind >= 32) {
        AstType *t = nc_s_make_type(s, kind, none)
        t->is_const = true
        return t
    }
    if (s->prim_const_cache[(usize)kind] == nil) {
        AstType *t = nc_s_make_type(s, kind, none)
        t->is_const = true
        s->prim_const_cache[(usize)kind] = t
    }
    return s->prim_const_cache[(usize)kind]
}

bool nc_s_is_numeric(const AstType *ty) {
    return ty != nil && ty->kind >= .TY_BOOL && ty->kind <= .TY_WCHAR
}

bool nc_s_is_ptr(const AstType *ty) {
    return ty != nil && ty->kind == .TY_PTR
}

bool nc_s_is_nil_expr(const AstExpr *e) {
    if (e == nil || e->kind != .EX_IDENT || e->text == nil) return false
    return strcmp(e->text, "nil") == 0 || strcmp(e->text, "NULL") == 0 ||
           strcmp(e->text, "nullptr") == 0
}

static bool nc_is_main_str_args(const AstDecl *d) {
    if (d == nil || d->kind != .DK_FUNC || d->owner_type != nil) return false
    if (strcmp(d->name, "main") != 0 || d->param_count != 1) return false
    const AstType *pt = d->params[0].ty
    return pt != nil && pt->kind == .TY_SLICE && pt->base != nil &&
           pt->base->kind == .TY_STR
}

static const char *nc_mangle_c_name(Sema *s, const AstDecl *d) {
    StrBuf sb
    nc_sb_init(&sb)
    if (d->owner_type != nil) {
        nc_sb_printf(&sb, "%s__%s", d->owner_type, d->name)
    } else if (d->is_static && s->unit->file_count > 1) {
        nc_sb_printf(&sb, "__nc_f%u__%s", d->file_id, d->name)
    } else if (nc_is_main_str_args(d)) {
        nc_sb_append(&sb, "__nc_user_main")
    } else {
        nc_sb_append(&sb, d->name)
    }
    char *copy = nc_arena_strdup(s->arena, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
    return copy
}

static void nc_add_recipe_method(Sema *s, AstDecl *d) {
    if (s->recipe_method_count == s->recipe_method_cap) {
        usize nc = s->recipe_method_cap ? s->recipe_method_cap * 2 : 16
        AstDecl **nr = (AstDecl **)nc_arena_alloc(
            s->arena, nc * sizeof(AstDecl *))
        if (s->recipe_method_count > 0) {
            memcpy(nr, s->recipe_methods,
                   s->recipe_method_count * sizeof(AstDecl *))
        }
        s->recipe_methods = nr
        s->recipe_method_cap = nc
    }
    s->recipe_methods[s->recipe_method_count] = d
    s->recipe_method_count += 1
}

static void nc_register_globals(Sema *s) {
    for (usize fi = 0; fi < s->unit->file_count; ++fi) {
        AstFile *af = &s->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di]
            if (d->kind == .DK_STRUCT || d->kind == .DK_UNION) {
                if (d->is_packed) s->usage->rt_packed = true
                nc_s_add_sym(s, s->global, .SYM_TYPE, d->name, nil, d)
                if (d->type_param_count == 0) {
                    for (usize k = 0; k < d->field_count; ++k) {
                        nc_std_mark_type(s->usage, d->fields[k].ty)
                        if (d->fields[k].ty != nil &&
                            d->fields[k].ty->kind == .TY_MAP) {
                            nc_std_req_map(s->usage, s->arena,
                                           d->fields[k].ty->base,
                                           d->fields[k].ty->val_ty)
                        }
                        if (d->fields[k].align_type != nil) {
                            nc_std_mark_type(s->usage, d->fields[k].align_type)
                        }
                    }
                }
            } else if (d->kind == .DK_TAGGED_UNION) {
                nc_s_add_sym(s, s->global, .SYM_TYPE, d->name, nil, d)
                for (usize k = 0; k < d->item_count; ++k) {
                    const EnumItem *it = &d->items[k]
                    for (usize p = 0; p < it->payload_count; ++p) {
                        nc_std_mark_type(s->usage, it->payload_tys[p])
                    }
                    if (it->payload_count == 0 && it->payload_ty != nil) {
                        nc_std_mark_type(s->usage, it->payload_ty)
                    }
                }
            } else if (d->kind == .DK_ENUM) {
                nc_s_add_sym(s, s->global, .SYM_ENUM, d->name, d->ty, d)
                if (d->ty != nil) nc_std_mark_type(s->usage, d->ty)
            } else if (d->kind == .DK_ERROR) {
                nc_s_add_sym(s, s->global, .SYM_ERROR, d->name, nil, d)
                for (usize k = 0; k < d->item_count; ++k) {
                    StrBuf cname
                    StrBuf dname
                    nc_sb_init(&cname)
                    nc_sb_init(&dname)
                    nc_sb_printf(&cname, "NC_ERR_%s_%s", d->name,
                                 d->items[k].name)
                    nc_sb_printf(&dname, "%s.%s", d->name, d->items[k].name)
                    nc_std_req_error(s->usage, s->arena,
                                     nc_sb_cstr(&cname), nc_sb_cstr(&dname))
                    nc_sb_free(&cname)
                    nc_sb_free(&dname)
                }
            } else if (d->kind == .DK_TYPEDEF) {
                nc_s_add_sym(s, s->global, .SYM_TYPE, d->name, d->ty, d)
                nc_std_mark_type(s->usage, d->ty)
            } else if (d->kind == .DK_FUNC && d->type_param_count > 0) {
                d->c_name = nc_mangle_c_name(s, d)
                SymKind rk = (d->owner_type != nil) ? .SYM_METHOD : .SYM_FUNC
                nc_s_add_sym(s, s->global, rk, d->name, d->ty, d)
                if (d->owner_type != nil) nc_add_recipe_method(s, d)
            }
        }
    }

    for (usize fi = 0; fi < s->unit->file_count; ++fi) {
        AstFile *af = &s->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di]
            if (d->kind == .DK_VAR) {
                if (d->ty != nil) d->ty = nc_s_resolve_type(s, d->ty)
                d->c_name = nc_mangle_c_name(s, d)
                nc_s_add_sym(s, s->global, .SYM_VAR, d->name, d->ty, d)
                nc_std_mark_type(s->usage, d->ty)
                if (d->ty != nil && d->ty->kind == .TY_SLICE) {
                    nc_std_req_slice(s->usage, s->arena, d->ty->base)
                }
                if (d->ty != nil && d->ty->kind == .TY_MAP) {
                    nc_std_req_map(s->usage, s->arena, d->ty->base,
                                   d->ty->val_ty)
                }
            } else if (d->kind == .DK_FUNC && d->type_param_count == 0) {
                if (d->ty != nil) d->ty = nc_s_resolve_type(s, d->ty)
                if (nc_is_main_str_args(d)) {
                    s->usage->has_str_args_main = true
                    AstType *str_t = nc_s_make_type(s, .TY_STR, d->loc)
                    str_t->is_const = true
                    nc_std_req_slice(s->usage, s->arena, str_t)
                }
                d->c_name = nc_mangle_c_name(s, d)
                if (d->owner_type != nil) {
                    TypeKind pk = nc_s_prim_owner_kind(d->owner_type)
                    if (pk != .TY_VOID) {
                        if (nc_s_is_builtin_prim_member(pk, d->name)) {
                            nc_diag_error_hintf(
                                s->diag, d->loc,
                                "choose a different method name",
                                "cannot override built-in '%s.%s'",
                                d->owner_type, d->name)
                        }
                        d->owner_ty = nc_s_make_type(s, pk, d->loc)
                        d->owner_ty->is_const = true
                        d->is_method_const = true
                        nc_std_mark_type(s->usage, d->owner_ty)
                    }
                }
                SymKind sk = (d->owner_type != nil) ? .SYM_METHOD : .SYM_FUNC
                nc_s_add_sym(s, s->global, sk, d->name, d->ty, d)
                if (d->owner_type != nil) {
                    Symbol *os = nc_s_lookup_type(s, d->owner_type)
                    if (os != nil && os->decl != nil &&
                        os->decl->type_param_count > 0) {
                        nc_add_recipe_method(s, d)
                    }
                }
                nc_std_mark_type(s->usage, d->ty)
                if (d->ty != nil && d->ty->kind == .TY_RESULT) {
                    nc_std_req_result(s->usage, s->arena, d->ty->base)
                }
                for (usize k = 0; k < d->param_count; ++k) {
                    if (d->params[k].ty != nil) {
                        d->params[k].ty = nc_s_resolve_type(s, d->params[k].ty)
                    }
                    if (d->params[k].is_variadic && d->params[k].ty != nil &&
                        d->params[k].ty->kind != .TY_SLICE) {
                        AstType *sl = nc_s_make_type(s, .TY_SLICE,
                                                     d->params[k].loc)
                        sl->base = d->params[k].ty
                        d->params[k].ty = sl
                    }
                    AstType *pt = d->params[k].ty
                    nc_std_mark_type(s->usage, pt)
                    if (pt != nil && pt->kind == .TY_SLICE) {
                        nc_std_req_slice(s->usage, s->arena, pt->base)
                    }
                }
            }
        }
    }
}

bool nc_sema_check_unit(Sema *s, Arena *arena, InternTable *intern,
                        DiagEngine *diag, StdUsage *usage, LoadedUnit *unit) {
    memset(s, 0, sizeof(Sema))
    s->arena = arena
    s->intern = intern
    s->diag = diag
    s->usage = usage
    s->unit = unit
    s->global = (Scope *)nc_arena_alloc_zero(arena, sizeof(Scope))
    s->scope = s->global
    s->id_self = nc_intern_cstr(intern, "self")
    s->id_nil = nc_intern_cstr(intern, "nil")
    s->id_EmptyError = nc_intern_cstr(intern, "EmptyError")
    s->id_println = nc_intern_cstr(intern, "println")
    s->id_eprintln = nc_intern_cstr(intern, "eprintln")
    s->id_wprintln = nc_intern_cstr(intern, "wprintln")
    s->id_fmt_buf = nc_intern_cstr(intern, "fmt_buf")
    s->id_wfmt_buf = nc_intern_cstr(intern, "wfmt_buf")
    s->id_len = nc_intern_cstr(intern, "len")
    s->id_ptr = nc_intern_cstr(intern, "ptr")
    s->id_to_cstr = nc_intern_cstr(intern, "to_cstr")
    s->id_exit = nc_intern_cstr(intern, "exit")
    s->id_abort = nc_intern_cstr(intern, "abort")
    s->id_nc_type_info = nc_intern_cstr(intern, "nc_type_info")

    usize errs_before = diag->error_count
    nc_register_globals(s)

    for (usize fi = 0; fi < unit->file_count; ++fi) {
        AstFile *af = &unit->files[fi]
        s->cur_file_id = af->file_id
        for (usize di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di]
            if (d->kind == .DK_STATIC_ASSERT && d->init_expr != nil) {
                nc_s_check_expr(s, d->init_expr, nil)
            } else if (d->kind == .DK_VAR && d->init_expr != nil) {
                if (d->ty != nil) d->ty = nc_s_resolve_type(s, d->ty)
                nc_s_check_expr(s, d->init_expr, d->ty)
            } else if (d->kind == .DK_FUNC && d->body != nil &&
                       d->type_param_count == 0) {
                s->cur_fn = d
                s->saw_self_mut = false
                nc_s_push_scope(s)
                if (d->owner_type != nil) {
                    if (d->owner_ty != nil) {
                        nc_s_add_sym(s, s->scope, .SYM_VAR, "self",
                                     d->owner_ty, nil)
                    } else {
                        AstType *st = nc_s_make_type(s, .TY_NAMED, d->loc)
                        st->name = d->owner_type
                        AstType *pt = nc_s_make_type(s, .TY_PTR, d->loc)
                        pt->base = st
                        nc_s_add_sym(s, s->scope, .SYM_VAR, "self", pt, nil)
                    }
                }
                for (usize k = 0; k < d->param_count; ++k) {
                    nc_s_add_sym(s, s->scope, .SYM_VAR,
                                 d->params[k].name, d->params[k].ty, nil)
                }
                nc_s_check_stmt(s, d->body)
                if (d->owner_ty != nil && s->saw_self_mut) {
                    nc_diag_error_hintf(
                        s->diag, d->loc,
                        "return a new value or use a free function",
                        "primitive method '%s.%s' cannot mutate 'self'",
                        d->owner_type, d->name)
                } else if (d->owner_type != nil && !s->saw_self_mut) {
                    d->is_method_const = true
                }
                nc_s_pop_scope(s)
                s->cur_fn = nil
            } else if (d->kind == .DK_TEST && d->body != nil) {
                s->cur_fn = d
                nc_s_push_scope(s)
                nc_s_check_stmt(s, d->body)
                nc_s_pop_scope(s)
                s->cur_fn = nil
            }
        }
    }
    return diag->error_count == errs_before
}
