#include "sema/sema.h"

#include <string.h>

static const char *prim_pretty_name(TypeKind k)
{
    switch (k) {
        case TY_VOID:    return "void";
        case TY_BOOL:    return "bool";
        case TY_CHAR:    return "char";
        case TY_SCHAR:   return "schar";
        case TY_UCHAR:   return "uchar";
        case TY_SHORT:   return "short";
        case TY_USHORT:  return "ushort";
        case TY_INT:     return "int";
        case TY_UINT:    return "uint";
        case TY_LONG:    return "long";
        case TY_ULONG:   return "ulong";
        case TY_LLONG:   return "long long";
        case TY_ULLONG:  return "unsigned long long";
        case TY_I8:      return "i8";
        case TY_I16:     return "i16";
        case TY_I32:     return "i32";
        case TY_I64:     return "i64";
        case TY_U8:      return "u8";
        case TY_U16:     return "u16";
        case TY_U32:     return "u32";
        case TY_U64:     return "u64";
        case TY_ISIZE:   return "isize";
        case TY_USIZE:   return "usize";
        case TY_F32:     return "f32";
        case TY_F64:     return "f64";
        case TY_LDOUBLE: return "long double";
        case TY_WCHAR:   return "wchar";
        case TY_STR:     return "str";
        case TY_WSTR:    return "wstr";
        case TY_ERROR:   return "Error";
        default:         return "unknown";
    }
}

const char *s_pretty_type_name(Sema *s, const AstType *ty)
{
    if (!ty) return "void";
    if (ty->kind == TY_TYPEOF && ty->base) {
        return s_pretty_type_name(s, ty->base);
    }
    StrBuf sb;
    sb_init(&sb);
    if (ty->kind == TY_NAMED && ty->name) {
        sb_append(&sb, ty->name);
    } else if (ty->kind == TY_PTR) {
        sb_append(&sb, s_pretty_type_name(s, ty->base));
        sb_append_c(&sb, '*');
    } else if (ty->kind == TY_SLICE) {
        sb_append(&sb, s_pretty_type_name(s, ty->base));
        sb_append(&sb, "[]");
    } else if (ty->kind == TY_RESULT) {
        sb_append(&sb, s_pretty_type_name(s, ty->base));
        sb_append_c(&sb, '!');
    } else {
        sb_append(&sb, prim_pretty_name(ty->kind));
    }
    char *copy = arena_strdup(s->arena, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    return copy;
}

int s_typeinfo_kind(const AstType *ty)
{
    if (!ty) return 0;
    if (ty->kind == TY_TYPEOF && ty->base) return s_typeinfo_kind(ty->base);
    return (int)ty->kind;
}

bool s_type_eq(Sema *s, const AstType *a, const AstType *b)
{
    if (!a || !b) return a == b;
    while (a && a->kind == TY_TYPEOF && a->base) a = a->base;
    while (b && b->kind == TY_TYPEOF && b->base) b = b->base;
    AstType *ua = s_unwrap_typedef(s, (AstType *)a);
    AstType *ub = s_unwrap_typedef(s, (AstType *)b);
    if (!ua || !ub) return ua == ub;
    if (ua->kind != ub->kind) return false;
    if (ua->kind == TY_NAMED) {
        return ua->name && ub->name && strcmp(ua->name, ub->name) == 0;
    }
    if (ua->kind == TY_PTR || ua->kind == TY_SLICE || ua->kind == TY_RESULT) {
        return s_type_eq(s, ua->base, ub->base);
    }
    if (ua->kind == TY_ARRAY) {
        return s_type_eq(s, ua->base, ub->base);
    }
    if (ua->kind == TY_FN) {
        if (ua->param_count != ub->param_count) return false;
        if (!s_type_eq(s, ua->base, ub->base)) return false;
        for (size_t i = 0; i < ua->param_count; ++i) {
            if (!s_type_eq(s, ua->params[i], ub->params[i])) return false;
        }
        return true;
    }
    return true;
}

static const char *mangle_generic(Arena *a, const char *base,
                                  AstType *const *targs, size_t n)
{
    StrBuf sb;
    sb_init(&sb);
    sb_append(&sb, base);
    for (size_t i = 0; i < n; ++i) {
        sb_append(&sb, "__");
        sb_append(&sb, std_type_key(a, targs[i]));
    }
    char *copy = arena_strdup(a, sb_cstr(&sb), sb.len);
    sb_free(&sb);
    return copy;
}

static AstType *subst_type(Sema *s, const AstType *ty,
                           const char *const *tparams,
                           AstType *const *targs, size_t n)
{
    if (!ty) return NULL;
    if (ty->kind == TY_NAMED && ty->name && ty->type_arg_count == 0u) {
        for (size_t i = 0; i < n; ++i) {
            if (strcmp(ty->name, tparams[i]) == 0) {
                AstType *cp = (AstType *)arena_alloc(s->arena,
                                                     sizeof(AstType));
                *cp = *targs[i];
                if (ty->is_const) cp->is_const = true;
                if (ty->is_volatile) cp->is_volatile = true;
                return cp;
            }
        }
    }
    AstType *out = (AstType *)arena_alloc(s->arena, sizeof(AstType));
    *out = *ty;
    if (ty->base) {
        out->base = subst_type(s, ty->base, tparams, targs, n);
    }
    if (ty->param_count > 0u) {
        out->params = (AstType **)arena_alloc(
            s->arena, ty->param_count * sizeof(AstType *));
        for (size_t i = 0; i < ty->param_count; ++i) {
            out->params[i] = subst_type(s, ty->params[i], tparams, targs, n);
        }
    }
    if (ty->type_arg_count > 0u) {
        out->type_args = (AstType **)arena_alloc(
            s->arena, ty->type_arg_count * sizeof(AstType *));
        for (size_t i = 0; i < ty->type_arg_count; ++i) {
            out->type_args[i] = subst_type(s, ty->type_args[i],
                                           tparams, targs, n);
        }
    }
    if (ty->kind == TY_NAMED && ty->type_arg_count > 0u) {
        s_resolve_type(s, out);
    }
    return out;
}

static AstStmt *clone_stmt(Sema *s, const AstStmt *st,
                           const char *const *tp, AstType *const *ta,
                           size_t n);

static AstExpr *clone_expr(Sema *s, const AstExpr *ex,
                           const char *const *tp, AstType *const *ta,
                           size_t n)
{
    if (!ex) return NULL;
    AstExpr *out = (AstExpr *)arena_alloc(s->arena, sizeof(AstExpr));
    *out = *ex;
    out->ty = NULL;
    out->resolved_fn = NULL;
    if (ex->target_type) {
        out->target_type = subst_type(s, ex->target_type, tp, ta, n);
    }
    out->a = clone_expr(s, ex->a, tp, ta, n);
    out->b = clone_expr(s, ex->b, tp, ta, n);
    out->c = clone_expr(s, ex->c, tp, ta, n);
    if (ex->arg_count > 0u) {
        out->args = (AstExpr **)arena_alloc(
            s->arena, ex->arg_count * sizeof(AstExpr *));
        for (size_t i = 0; i < ex->arg_count; ++i) {
            out->args[i] = clone_expr(s, ex->args[i], tp, ta, n);
        }
    }
    if (ex->type_arg_count > 0u) {
        out->type_args = (AstType **)arena_alloc(
            s->arena, ex->type_arg_count * sizeof(AstType *));
        for (size_t i = 0; i < ex->type_arg_count; ++i) {
            out->type_args[i] = subst_type(s, ex->type_args[i], tp, ta, n);
        }
    }
    if (ex->init_count > 0u) {
        out->inits = (InitItem *)arena_alloc(
            s->arena, ex->init_count * sizeof(InitItem));
        for (size_t i = 0; i < ex->init_count; ++i) {
            out->inits[i] = ex->inits[i];
            out->inits[i].index_expr = clone_expr(
                s, ex->inits[i].index_expr, tp, ta, n);
            out->inits[i].value = clone_expr(
                s, ex->inits[i].value, tp, ta, n);
        }
    }
    if (ex->part_count > 0u) {
        out->parts = (InterpPart *)arena_alloc(
            s->arena, ex->part_count * sizeof(InterpPart));
        for (size_t i = 0; i < ex->part_count; ++i) {
            out->parts[i] = ex->parts[i];
            out->parts[i].expr = clone_expr(s, ex->parts[i].expr, tp, ta, n);
        }
    }
    if (ex->arm_count > 0u) {
        out->arms = (SwitchArm *)arena_alloc(
            s->arena, ex->arm_count * sizeof(SwitchArm));
        for (size_t i = 0; i < ex->arm_count; ++i) {
            out->arms[i] = ex->arms[i];
            if (ex->arms[i].pat_count > 0u) {
                size_t pc = ex->arms[i].pat_count;
                out->arms[i].pats = (SwitchArmPat *)arena_alloc(
                    s->arena, pc * sizeof(SwitchArmPat));
                for (size_t j = 0; j < pc; ++j) {
                    out->arms[i].pats[j] = ex->arms[i].pats[j];
                    out->arms[i].pats[j].lo = clone_expr(
                        s, ex->arms[i].pats[j].lo, tp, ta, n);
                    out->arms[i].pats[j].hi = clone_expr(
                        s, ex->arms[i].pats[j].hi, tp, ta, n);
                    out->arms[i].pats[j].pat_type = subst_type(
                        s, ex->arms[i].pats[j].pat_type, tp, ta, n);
                    out->arms[i].pats[j].bind_type = subst_type(
                        s, ex->arms[i].pats[j].bind_type, tp, ta, n);
                }
            }
            out->arms[i].guard = clone_expr(s, ex->arms[i].guard, tp, ta, n);
            out->arms[i].body_expr = clone_expr(
                s, ex->arms[i].body_expr, tp, ta, n);
            out->arms[i].body_stmt = clone_stmt(
                s, ex->arms[i].body_stmt, tp, ta, n);
        }
    }
    out->catch_clause.err_type = subst_type(
        s, ex->catch_clause.err_type, tp, ta, n);
    out->catch_clause.fallback_expr = clone_expr(
        s, ex->catch_clause.fallback_expr, tp, ta, n);
    out->catch_clause.handler_stmt = clone_stmt(
        s, ex->catch_clause.handler_stmt, tp, ta, n);
    return out;
}

static AstStmt *clone_stmt(Sema *s, const AstStmt *st,
                           const char *const *tp, AstType *const *ta,
                           size_t n)
{
    if (!st) return NULL;
    AstStmt *out = (AstStmt *)arena_alloc(s->arena, sizeof(AstStmt));
    *out = *st;
    out->var_type = subst_type(s, st->var_type, tp, ta, n);
    out->var_type2 = subst_type(s, st->var_type2, tp, ta, n);
    out->expr = clone_expr(s, st->expr, tp, ta, n);
    out->init_expr = clone_expr(s, st->init_expr, tp, ta, n);
    out->cond_expr = clone_expr(s, st->cond_expr, tp, ta, n);
    out->step_expr = clone_expr(s, st->step_expr, tp, ta, n);
    out->init_stmt = clone_stmt(s, st->init_stmt, tp, ta, n);
    out->then_stmt = clone_stmt(s, st->then_stmt, tp, ta, n);
    out->else_stmt = clone_stmt(s, st->else_stmt, tp, ta, n);
    if (st->stmt_count > 0u) {
        out->stmts = (AstStmt **)arena_alloc(
            s->arena, st->stmt_count * sizeof(AstStmt *));
        for (size_t i = 0; i < st->stmt_count; ++i) {
            out->stmts[i] = clone_stmt(s, st->stmts[i], tp, ta, n);
        }
    }
    return out;
}

static void push_mono(Arena *a, AstDecl ***arr, size_t *cnt, size_t *cap,
                      AstDecl *d)
{
    if (*cnt == *cap) {
        size_t nc = *cap ? *cap * 2u : 8u;
        AstDecl **na = (AstDecl **)arena_alloc(a, nc * sizeof(AstDecl *));
        if (*cnt > 0u) memcpy(na, *arr, *cnt * sizeof(AstDecl *));
        *arr = na;
        *cap = nc;
    }
    (*arr)[(*cnt)++] = d;
}

static uint32_t fn_hash_cstr(const char *s)
{
    uint32_t h = 2166136261u;
    for (const unsigned char *p = (const unsigned char *)s; *p; ++p) {
        h ^= *p;
        h *= 16777619u;
    }
    return h;
}

static AstDecl *mono_fn_find(const Sema *s, const char *mname)
{
    if (!s->mono_fn_cap) return NULL;
    size_t mask = s->mono_fn_cap - 1u;
    size_t i = (size_t)fn_hash_cstr(mname) & mask;
    while (s->mono_fn_slots[i]) {
        if (strcmp(s->mono_fn_slots[i]->c_name, mname) == 0) {
            return s->mono_fn_slots[i];
        }
        i = (i + 1u) & mask;
    }
    return NULL;
}

static void mono_fn_put(Sema *s, AstDecl *d)
{
    if ((s->mono_func_count + 1u) * 2u >= s->mono_fn_cap) {
        size_t nc = s->mono_fn_cap ? s->mono_fn_cap * 2u : 64u;
        AstDecl **ns = (AstDecl **)arena_alloc_zero(
            s->arena, nc * sizeof(AstDecl *));
        for (size_t k = 0; k < s->mono_func_count; ++k) {
            size_t j = (size_t)fn_hash_cstr(s->mono_funcs[k]->c_name) &
                       (nc - 1u);
            while (ns[j]) j = (j + 1u) & (nc - 1u);
            ns[j] = s->mono_funcs[k];
        }
        s->mono_fn_slots = ns;
        s->mono_fn_cap = nc;
    }
    size_t i = (size_t)fn_hash_cstr(d->c_name) & (s->mono_fn_cap - 1u);
    while (s->mono_fn_slots[i]) i = (i + 1u) & (s->mono_fn_cap - 1u);
    s->mono_fn_slots[i] = d;
}

AstDecl *s_instantiate_struct(Sema *s, AstDecl *recipe,
                              AstType *const *targs, size_t n)
{
    const char *mname = mangle_generic(s->arena, recipe->name, targs, n);
    Symbol *existing = s_lookup_type(s, mname);
    if (existing && existing->decl) return existing->decl;
    AstDecl *inst = (AstDecl *)arena_alloc(s->arena, sizeof(AstDecl));
    *inst = *recipe;
    inst->name = mname;
    inst->c_name = mname;
    inst->type_params = NULL;
    inst->type_param_count = 0u;
    push_mono(s->arena, &s->mono_structs, &s->mono_struct_count,
              &s->mono_struct_cap, inst);
    s_add_sym(s, s->global, SYM_TYPE, mname, NULL, inst);
    if (recipe->field_count > 0u) {
        inst->fields = (Field *)arena_alloc(
            s->arena, recipe->field_count * sizeof(Field));
        for (size_t i = 0; i < recipe->field_count; ++i) {
            inst->fields[i] = recipe->fields[i];
            inst->fields[i].ty = subst_type(
                s, recipe->fields[i].ty, recipe->type_params, targs, n);
            std_mark_type(s->usage, inst->fields[i].ty);
        }
    }
    /* Instantiate methods declared for this generic struct recipe */
    for (size_t i = 0; i < s->recipe_method_count; ++i) {
        AstDecl *mr = s->recipe_methods[i];
        if (!mr->owner_type || strcmp(mr->owner_type, recipe->name) != 0) {
            continue;
        }
        if (mr->type_param_count != n && mr->type_param_count != 0u) continue;
        const char *const *mtp = mr->type_param_count ? mr->type_params
                                                      : recipe->type_params;
        AstDecl *mi = (AstDecl *)arena_alloc(s->arena, sizeof(AstDecl));
        *mi = *mr;
        mi->owner_type = mname;
        mi->type_params = NULL;
        mi->type_param_count = 0u;
        mi->is_static = true;
        mi->is_inline = true;
        StrBuf cn;
        sb_init(&cn);
        sb_printf(&cn, "%s__%s", mname, mr->name);
        mi->c_name = arena_strdup(s->arena, sb_cstr(&cn), cn.len);
        sb_free(&cn);
        mi->ty = subst_type(s, mr->ty, mtp, targs, n);
        std_mark_type(s->usage, mi->ty);
        if (mi->ty && mi->ty->kind == TY_RESULT) {
            std_req_result(s->usage, s->arena, mi->ty->base);
        }
        if (mr->param_count > 0u) {
            mi->params = (Param *)arena_alloc(
                s->arena, mr->param_count * sizeof(Param));
            for (size_t k = 0; k < mr->param_count; ++k) {
                mi->params[k] = mr->params[k];
                mi->params[k].ty = subst_type(s, mr->params[k].ty,
                                              mtp, targs, n);
                std_mark_type(s->usage, mi->params[k].ty);
            }
        }
        mi->body = clone_stmt(s, mr->body, mtp, targs, n);
        push_mono(s->arena, &s->mono_funcs, &s->mono_func_count,
                  &s->mono_func_cap, mi);
        mono_fn_put(s, mi);
        s_add_sym(s, s->global, SYM_METHOD, mi->name, mi->ty, mi);

        if (mi->body) {
            AstDecl *prev_fn = s->cur_fn;
            uint32_t prev_fid = s->cur_file_id;
            bool prev_mut = s->saw_self_mut;
            Scope *prev_sc = s->scope;
            size_t prev_base = s->local_base;

            s->cur_fn = mi;
            s->cur_file_id = mi->file_id;
            s->saw_self_mut = false;
            s->local_base = s->local_count;
            s_push_scope(s);
            AstType *st = s_make_type(s, TY_NAMED, mi->loc);
            st->name = mname;
            AstType *pt = s_make_type(s, TY_PTR, mi->loc);
            pt->base = st;
            s_add_sym(s, s->scope, SYM_VAR, "self", pt, NULL);
            for (size_t k = 0; k < mi->param_count; ++k) {
                s_add_sym(s, s->scope, SYM_VAR, mi->params[k].name,
                          mi->params[k].ty, NULL);
            }
            s_check_stmt(s, mi->body);
            if (!s->saw_self_mut) mi->is_method_const = true;
            s_pop_scope(s);

            s->local_base = prev_base;
            s->scope = prev_sc;
            s->saw_self_mut = prev_mut;
            s->cur_file_id = prev_fid;
            s->cur_fn = prev_fn;
        }
    }
    return inst;
}

AstType *s_resolve_type(Sema *s, AstType *ty)
{
    if (!ty) return NULL;
    if (ty->kind == TY_TYPEOF && ty->typeof_expr) {
        if (!ty->base) {
            AstType *et = s_check_expr(s, ty->typeof_expr, NULL);
            ty->base = et ? et : s_make_type(s, TY_INT, ty->loc);
        }
        return ty->base;
    }
    if (ty->kind == TY_PTR || ty->kind == TY_SLICE ||
        ty->kind == TY_ARRAY || ty->kind == TY_RESULT) {
        ty->base = s_resolve_type(s, ty->base);
        return ty;
    }
    if (ty->kind == TY_NAMED && ty->type_arg_count > 0u && ty->name) {
        for (size_t i = 0; i < ty->type_arg_count; ++i) {
            ty->type_args[i] = s_resolve_type(s, ty->type_args[i]);
        }
        Symbol *sym = s_lookup_type(s, ty->name);
        if (sym && sym->decl && sym->decl->type_param_count ==
            ty->type_arg_count) {
            AstDecl *inst = s_instantiate_struct(
                s, sym->decl, ty->type_args, ty->type_arg_count);
            ty->name = inst->name;
            ty->type_args = NULL;
            ty->type_arg_count = 0u;
        }
    }
    return ty;
}

static void infer_from_pair(Sema *s, const AstDecl *recipe,
                            const AstType *pty, AstType *aty,
                            AstType **bindings)
{
    if (!pty || !aty) return;
    if (pty->kind == TY_NAMED && pty->name && pty->type_arg_count == 0u) {
        for (size_t i = 0; i < recipe->type_param_count; ++i) {
            if (strcmp(pty->name, recipe->type_params[i]) == 0 &&
                !bindings[i]) {
                bindings[i] = aty;
                return;
            }
        }
    }
    if ((pty->kind == TY_PTR || pty->kind == TY_SLICE ||
         pty->kind == TY_ARRAY) && pty->kind == aty->kind) {
        infer_from_pair(s, recipe, pty->base, aty->base, bindings);
    }
}

bool s_infer_type_args(Sema *s, const AstDecl *recipe,
                       AstExpr *const *args, size_t arg_count,
                       AstType ***out_targs)
{
    size_t n = recipe->type_param_count;
    AstType **binds = (AstType **)arena_alloc_zero(
        s->arena, n * sizeof(AstType *));
    for (size_t i = 0; i < arg_count && i < recipe->param_count; ++i) {
        AstType *at = args[i]->ty ? args[i]->ty
                                  : s_check_expr(s, args[i], NULL);
        infer_from_pair(s, recipe, recipe->params[i].ty, at, binds);
    }
    for (size_t i = 0; i < n; ++i) {
        if (!binds[i]) return false;
    }
    *out_targs = binds;
    return true;
}

AstDecl *s_instantiate_fn(Sema *s, AstDecl *recipe,
                          AstType *const *targs, size_t n, SourceLoc call_loc)
{
    const char *mname = mangle_generic(s->arena, recipe->name, targs, n);
    AstDecl *found = mono_fn_find(s, mname);
    if (found) return found;
    if (n != recipe->type_param_count) {
        diag_error(s->diag, call_loc,
                   "wrong number of type arguments for '%s'", recipe->name);
        return NULL;
    }
    AstDecl *inst = (AstDecl *)arena_alloc(s->arena, sizeof(AstDecl));
    *inst = *recipe;
    inst->c_name = mname;
    inst->is_static = true;
    inst->is_inline = true;
    inst->type_params = NULL;
    inst->type_param_count = 0u;
    inst->ty = subst_type(s, recipe->ty, recipe->type_params, targs, n);
    std_mark_type(s->usage, inst->ty);
    if (inst->ty && inst->ty->kind == TY_RESULT) {
        std_req_result(s->usage, s->arena, inst->ty->base);
    }
    if (recipe->param_count > 0u) {
        inst->params = (Param *)arena_alloc(
            s->arena, recipe->param_count * sizeof(Param));
        for (size_t i = 0; i < recipe->param_count; ++i) {
            inst->params[i] = recipe->params[i];
            inst->params[i].ty = subst_type(
                s, recipe->params[i].ty, recipe->type_params, targs, n);
            inst->params[i].def_val = clone_expr(
                s, recipe->params[i].def_val, recipe->type_params, targs, n);
            std_mark_type(s->usage, inst->params[i].ty);
        }
    }
    inst->body = clone_stmt(s, recipe->body, recipe->type_params, targs, n);
    push_mono(s->arena, &s->mono_funcs, &s->mono_func_count,
              &s->mono_func_cap, inst);
    mono_fn_put(s, inst);

    /* Type-check instantiated body under substituted concrete types */
    AstDecl *prev_fn = s->cur_fn;
    uint32_t prev_fid = s->cur_file_id;
    bool prev_mut = s->saw_self_mut;
    Scope *prev_sc = s->scope;
    size_t prev_base = s->local_base;

    s->cur_fn = inst;
    s->cur_file_id = inst->file_id;
    s->saw_self_mut = false;
    s->local_base = s->local_count;
    s_push_scope(s);
    for (size_t i = 0; i < inst->param_count; ++i) {
        s_add_sym(s, s->scope, SYM_VAR, inst->params[i].name,
                  inst->params[i].ty, NULL);
    }
    s_check_stmt(s, inst->body);
    s_pop_scope(s);

    s->local_base = prev_base;
    s->scope = prev_sc;
    s->saw_self_mut = prev_mut;
    s->cur_file_id = prev_fid;
    s->cur_fn = prev_fn;
    return inst;
}
