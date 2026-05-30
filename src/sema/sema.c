#include "sema/sema.h"

#include <string.h>

void s_push_scope(Sema *s)
{
    Scope *sc = (Scope *)arena_alloc_zero(s->arena, sizeof(Scope));
    sc->parent = s->scope;
    s->scope = sc;
}

void s_pop_scope(Sema *s)
{
    if (s->scope && s->scope->parent) {
        s->scope = s->scope->parent;
    }
}

Symbol *s_add_sym(Sema *s, Scope *sc, SymKind kind, const char *name,
                  AstType *ty, AstDecl *decl)
{
    if (kind == SYM_VAR && name && name[0] == '_' && name[1] == '\0') {
        return NULL;
    }
    if (sc->count == sc->cap) {
        size_t nc = sc->cap ? sc->cap * 2u : 32u;
        Symbol *ns = (Symbol *)arena_alloc(s->arena, nc * sizeof(Symbol));
        if (sc->count > 0u) {
            memcpy(ns, sc->syms, sc->count * sizeof(Symbol));
        }
        sc->syms = ns;
        sc->cap = nc;
    }
    Symbol *sym = &sc->syms[sc->count++];
    memset(sym, 0, sizeof(*sym));
    sym->kind = kind;
    sym->name = name;
    sym->ty = ty;
    sym->decl = decl;
    if (decl) {
        sym->owner_type = decl->owner_type;
        sym->c_name = decl->c_name;
        sym->file_id = decl->file_id;
        sym->is_static = decl->is_static;
    }
    if (ty) {
        sym->is_const = ty->is_const;
    }
    return sym;
}

Symbol *s_lookup(Sema *s, const char *name)
{
    for (Scope *sc = s->scope; sc; sc = sc->parent) {
        for (size_t i = sc->count; i > 0u; --i) {
            Symbol *sym = &sc->syms[i - 1u];
            if (sc == s->global && sym->is_static &&
                sym->file_id != s->cur_file_id) {
                continue;
            }
            if (!sym->owner_type && sym->name &&
                strcmp(sym->name, name) == 0) {
                return sym;
            }
        }
    }
    return NULL;
}

Symbol *s_lookup_method(Sema *s, const char *owner, const char *name)
{
    if (!owner || !name) return NULL;
    for (size_t i = s->global->count; i > 0u; --i) {
        Symbol *sym = &s->global->syms[i - 1u];
        if (sym->kind == SYM_METHOD && sym->owner_type &&
            strcmp(sym->owner_type, owner) == 0 &&
            strcmp(sym->name, name) == 0) {
            return sym;
        }
    }
    return NULL;
}

Symbol *s_lookup_type(Sema *s, const char *name)
{
    if (!name) return NULL;
    for (size_t i = s->global->count; i > 0u; --i) {
        Symbol *sym = &s->global->syms[i - 1u];
        if ((sym->kind == SYM_TYPE || sym->kind == SYM_ENUM ||
             sym->kind == SYM_ERROR) &&
            sym->name && strcmp(sym->name, name) == 0) {
            return sym;
        }
    }
    return NULL;
}

AstType *s_unwrap_typedef(Sema *s, AstType *ty)
{
    int guard = 0;
    while (ty && ty->kind == TY_NAMED && guard++ < 16) {
        Symbol *sym = s_lookup_type(s, ty->name);
        if (!sym || sym->kind != SYM_TYPE || !sym->decl ||
            sym->decl->kind != DK_TYPEDEF || !sym->decl->ty) {
            break;
        }
        bool is_c = ty->is_const;
        ty = sym->decl->ty;
        if (is_c && !ty->is_const) {
            AstType *copy = (AstType *)arena_alloc(s->arena, sizeof(AstType));
            *copy = *ty;
            copy->is_const = true;
            ty = copy;
        }
    }
    return ty;
}

AstDecl *s_resolve_type_decl(Sema *s, const AstType *ty)
{
    if (!ty) return NULL;
    if (ty->kind == TY_NAMED) {
        Symbol *sym = s_lookup_type(s, ty->name);
        if (!sym) return NULL;
        if (sym->decl && sym->decl->kind == DK_TYPEDEF && sym->decl->ty) {
            return s_resolve_type_decl(s, sym->decl->ty);
        }
        return sym->decl;
    }
    return NULL;
}

AstType *s_make_type(Sema *s, TypeKind kind, SourceLoc loc)
{
    AstType *t = (AstType *)arena_alloc_zero(s->arena, sizeof(AstType));
    t->kind = kind;
    t->loc = loc;
    return t;
}

bool s_is_numeric(const AstType *ty)
{
    if (!ty) return false;
    return ty->kind >= TY_BOOL && ty->kind <= TY_WCHAR;
}

bool s_is_ptr(const AstType *ty)
{
    return ty && ty->kind == TY_PTR;
}

bool s_is_nil_expr(const AstExpr *e)
{
    if (!e || e->kind != EX_IDENT || !e->text) return false;
    return strcmp(e->text, "nil") == 0 ||
           strcmp(e->text, "NULL") == 0 ||
           strcmp(e->text, "nullptr") == 0;
}

TypeKind s_prim_owner_kind(const char *owner)
{
    if (!owner) return TY_VOID;
    if (strcmp(owner, "i8") == 0) return TY_I8;
    if (strcmp(owner, "i16") == 0) return TY_I16;
    if (strcmp(owner, "i32") == 0) return TY_I32;
    if (strcmp(owner, "i64") == 0) return TY_I64;
    if (strcmp(owner, "isize") == 0) return TY_ISIZE;
    if (strcmp(owner, "u8") == 0) return TY_U8;
    if (strcmp(owner, "u16") == 0) return TY_U16;
    if (strcmp(owner, "u32") == 0) return TY_U32;
    if (strcmp(owner, "u64") == 0) return TY_U64;
    if (strcmp(owner, "usize") == 0) return TY_USIZE;
    if (strcmp(owner, "f32") == 0) return TY_F32;
    if (strcmp(owner, "f64") == 0) return TY_F64;
    if (strcmp(owner, "bool") == 0) return TY_BOOL;
    if (strcmp(owner, "char") == 0) return TY_CHAR;
    if (strcmp(owner, "wchar") == 0) return TY_WCHAR;
    if (strcmp(owner, "str") == 0) return TY_STR;
    if (strcmp(owner, "wstr") == 0) return TY_WSTR;
    return TY_VOID;
}

const char *s_prim_type_name(TypeKind k)
{
    switch (k) {
        case TY_I8: return "i8";
        case TY_I16: return "i16";
        case TY_I32: return "i32";
        case TY_I64: return "i64";
        case TY_ISIZE: return "isize";
        case TY_U8: return "u8";
        case TY_U16: return "u16";
        case TY_U32: return "u32";
        case TY_U64: return "u64";
        case TY_USIZE: return "usize";
        case TY_F32: return "f32";
        case TY_F64: return "f64";
        case TY_BOOL: return "bool";
        case TY_CHAR: return "char";
        case TY_WCHAR: return "wchar";
        case TY_STR: return "str";
        case TY_WSTR: return "wstr";
        default: return NULL;
    }
}

static bool s_is_builtin_prim_member(TypeKind k, const char *name)
{
    if (!name) return false;
    if (k == TY_STR) {
        return strcmp(name, "len") == 0 || strcmp(name, "ptr") == 0 ||
               strcmp(name, "to_wstr") == 0 || strcmp(name, "cstr") == 0 ||
               strcmp(name, "push_str") == 0 ||
               strcmp(name, "push_char") == 0 ||
               strcmp(name, "clear") == 0 || strcmp(name, "free") == 0;
    }
    if (k == TY_WSTR) {
        return strcmp(name, "len") == 0 || strcmp(name, "ptr") == 0 ||
               strcmp(name, "starts_with") == 0 ||
               strcmp(name, "to_utf8") == 0;
    }
    if (k == TY_WCHAR) {
        return strcmp(name, "is_alpha") == 0 ||
               strcmp(name, "to_upper") == 0;
    }
    return false;
}

static bool is_main_str_args(const AstDecl *d)
{
    if (!d || d->kind != DK_FUNC || d->owner_type) return false;
    if (strcmp(d->name, "main") != 0 || d->param_count != 1u) return false;
    const AstType *pt = d->params[0].ty;
    return pt && pt->kind == TY_SLICE && pt->base && pt->base->kind == TY_STR;
}

static const char *mangle_c_name(Sema *s, const AstDecl *d)
{
    StrBuf sb;
    sb_init(&sb);
    if (d->owner_type) {
        sb_printf(&sb, "%s__%s", d->owner_type, d->name);
    } else if (d->is_static && s->unit->file_count > 1u) {
        sb_printf(&sb, "__nc_f%u__%s", d->file_id, d->name);
    } else if (is_main_str_args(d)) {
        sb_append(&sb, "__nc_user_main");
    } else {
        sb_append(&sb, d->name);
    }
    char *copy = arena_strdup(s->arena, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    return copy;
}

static void register_globals(Sema *s)
{
    /* Pass 1: register all types and generic function/method recipes */
    for (size_t fi = 0; fi < s->unit->file_count; ++fi) {
        AstFile *af = &s->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di];
            if (d->kind == DK_STRUCT || d->kind == DK_UNION) {
                if (d->is_packed) s->usage->rt_packed = true;
                s_add_sym(s, s->global, SYM_TYPE, d->name, NULL, d);
                if (d->type_param_count == 0u) {
                    for (size_t k = 0; k < d->field_count; ++k) {
                        std_mark_type(s->usage, d->fields[k].ty);
                        if (d->fields[k].align_type) {
                            std_mark_type(s->usage, d->fields[k].align_type);
                        }
                    }
                }
            } else if (d->kind == DK_TAGGED_UNION) {
                s_add_sym(s, s->global, SYM_TYPE, d->name, NULL, d);
                for (size_t k = 0; k < d->item_count; ++k) {
                    const EnumItem *it = &d->items[k];
                    for (size_t p = 0; p < it->payload_count; ++p) {
                        std_mark_type(s->usage, it->payload_tys[p]);
                    }
                    if (it->payload_count == 0u && it->payload_ty) {
                        std_mark_type(s->usage, it->payload_ty);
                    }
                }
            } else if (d->kind == DK_ENUM) {
                s_add_sym(s, s->global, SYM_ENUM, d->name, d->ty, d);
                if (d->ty) std_mark_type(s->usage, d->ty);
            } else if (d->kind == DK_ERROR) {
                s_add_sym(s, s->global, SYM_ERROR, d->name, NULL, d);
                for (size_t k = 0; k < d->item_count; ++k) {
                    StrBuf cname, dname;
                    sb_init(&cname); sb_init(&dname);
                    sb_printf(&cname, "NC_ERR_%s_%s", d->name,
                              d->items[k].name);
                    sb_printf(&dname, "%s.%s", d->name, d->items[k].name);
                    std_req_error(s->usage, s->arena,
                                  sb_cstr(&cname), sb_cstr(&dname));
                    sb_free(&cname); sb_free(&dname);
                }
            } else if (d->kind == DK_TYPEDEF) {
                s_add_sym(s, s->global, SYM_TYPE, d->name, d->ty, d);
                std_mark_type(s->usage, d->ty);
            } else if (d->kind == DK_FUNC && d->type_param_count > 0u) {
                d->c_name = mangle_c_name(s, d);
                s_add_sym(s, s->global,
                          d->owner_type ? SYM_METHOD : SYM_FUNC,
                          d->name, d->ty, d);
            }
        }
    }

    /* Pass 2: register non-generic globals/functions & resolve generics */
    for (size_t fi = 0; fi < s->unit->file_count; ++fi) {
        AstFile *af = &s->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di];
            if (d->kind == DK_VAR) {
                if (d->ty) d->ty = s_resolve_type(s, d->ty);
                d->c_name = mangle_c_name(s, d);
                s_add_sym(s, s->global, SYM_VAR, d->name, d->ty, d);
                std_mark_type(s->usage, d->ty);
                if (d->ty && d->ty->kind == TY_SLICE) {
                    std_req_slice(s->usage, s->arena, d->ty->base);
                }
                if (d->ty && d->ty->kind == TY_MAP) {
                    std_req_map(s->usage, s->arena, d->ty->base,
                                d->ty->val_ty);
                }
            } else if (d->kind == DK_FUNC && d->type_param_count == 0u) {
                if (d->ty) d->ty = s_resolve_type(s, d->ty);
                if (is_main_str_args(d)) {
                    s->usage->has_str_args_main = true;
                    AstType *str_t = s_make_type(s, TY_STR, d->loc);
                    str_t->is_const = true;
                    std_req_slice(s->usage, s->arena, str_t);
                }
                d->c_name = mangle_c_name(s, d);
                if (d->owner_type) {
                    TypeKind pk = s_prim_owner_kind(d->owner_type);
                    if (pk != TY_VOID) {
                        if (s_is_builtin_prim_member(pk, d->name)) {
                            diag_error_hint(
                                s->diag, d->loc,
                                "choose a different method name",
                                "cannot override built-in '%s.%s'",
                                d->owner_type, d->name);
                        }
                        d->owner_ty = s_make_type(s, pk, d->loc);
                        d->owner_ty->is_const = true;
                        d->is_method_const = true;
                        std_mark_type(s->usage, d->owner_ty);
                    }
                }
                SymKind sk = d->owner_type ? SYM_METHOD : SYM_FUNC;
                s_add_sym(s, s->global, sk, d->name, d->ty, d);
                std_mark_type(s->usage, d->ty);
                if (d->ty && d->ty->kind == TY_RESULT) {
                    std_req_result(s->usage, s->arena, d->ty->base);
                }
                for (size_t k = 0; k < d->param_count; ++k) {
                    if (d->params[k].ty) {
                        d->params[k].ty = s_resolve_type(s, d->params[k].ty);
                    }
                    if (d->params[k].is_variadic && d->params[k].ty &&
                        d->params[k].ty->kind != TY_SLICE) {
                        AstType *sl = s_make_type(s, TY_SLICE,
                                                  d->params[k].loc);
                        sl->base = d->params[k].ty;
                        d->params[k].ty = sl;
                    }
                    AstType *pt = d->params[k].ty;
                    std_mark_type(s->usage, pt);
                    if (pt && pt->kind == TY_SLICE) {
                        std_req_slice(s->usage, s->arena, pt->base);
                    }
                }
            }
        }
    }
}

bool sema_check_unit(Sema *s, Arena *arena, InternTable *intern,
                     DiagEngine *diag, StdUsage *usage, LoadedUnit *unit)
{
    memset(s, 0, sizeof(*s));
    s->arena = arena;
    s->intern = intern;
    s->diag = diag;
    s->usage = usage;
    s->unit = unit;
    s->global = (Scope *)arena_alloc_zero(arena, sizeof(Scope));
    s->scope = s->global;

    size_t errs_before = diag->error_count;
    register_globals(s);

    for (size_t fi = 0; fi < unit->file_count; ++fi) {
        AstFile *af = &unit->files[fi];
        s->cur_file_id = af->file_id;
        for (size_t di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di];
            if (d->kind == DK_STATIC_ASSERT && d->init_expr) {
                s_check_expr(s, d->init_expr, NULL);
            } else if (d->kind == DK_VAR && d->init_expr) {
                if (d->ty) d->ty = s_resolve_type(s, d->ty);
                s_check_expr(s, d->init_expr, d->ty);
            } else if (d->kind == DK_FUNC && d->body &&
                       d->type_param_count == 0u) {
                s->cur_fn = d;
                s->saw_self_mut = false;
                s_push_scope(s);
                if (d->owner_type) {
                    if (d->owner_ty) {
                        s_add_sym(s, s->scope, SYM_VAR, "self",
                                  d->owner_ty, NULL);
                    } else {
                        AstType *st = s_make_type(s, TY_NAMED, d->loc);
                        st->name = d->owner_type;
                        AstType *pt = s_make_type(s, TY_PTR, d->loc);
                        pt->base = st;
                        s_add_sym(s, s->scope, SYM_VAR, "self", pt, NULL);
                    }
                }
                for (size_t k = 0; k < d->param_count; ++k) {
                    s_add_sym(s, s->scope, SYM_VAR,
                              d->params[k].name, d->params[k].ty, NULL);
                }
                s_check_stmt(s, d->body);
                if (d->owner_ty && s->saw_self_mut) {
                    diag_error_hint(
                        s->diag, d->loc,
                        "return a new value or pass a pointer to a "
                        "free function",
                        "primitive method '%s.%s' cannot mutate 'self'",
                        d->owner_type, d->name);
                } else if (d->owner_type && !s->saw_self_mut) {
                    d->is_method_const = true;
                }
                s_pop_scope(s);
                s->cur_fn = NULL;
            } else if (d->kind == DK_TEST && d->body) {
                s->cur_fn = d;
                s_push_scope(s);
                s_check_stmt(s, d->body);
                s_pop_scope(s);
                s->cur_fn = NULL;
            }
        }
    }

    return diag->error_count == errs_before;
}
