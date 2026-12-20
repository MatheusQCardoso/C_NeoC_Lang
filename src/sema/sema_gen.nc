/* NeoC self-hosted lazy generic instantiation and type queries */

include "sema_types"

static const char *nc_prim_pretty_name(TypeKind k) {
    switch (k) {
        case .TY_VOID: return "void"
        case .TY_BOOL: return "bool"
        case .TY_CHAR: return "char"
        case .TY_SCHAR: return "schar"
        case .TY_UCHAR: return "uchar"
        case .TY_SHORT: return "short"
        case .TY_USHORT: return "ushort"
        case .TY_INT: return "int"
        case .TY_UINT: return "uint"
        case .TY_LONG: return "long"
        case .TY_ULONG: return "ulong"
        case .TY_LLONG: return "long long"
        case .TY_ULLONG: return "unsigned long long"
        case .TY_I8: return "i8"
        case .TY_I16: return "i16"
        case .TY_I32: return "i32"
        case .TY_I64: return "i64"
        case .TY_U8: return "u8"
        case .TY_U16: return "u16"
        case .TY_U32: return "u32"
        case .TY_U64: return "u64"
        case .TY_ISIZE: return "isize"
        case .TY_USIZE: return "usize"
        case .TY_F32: return "f32"
        case .TY_F64: return "f64"
        case .TY_LDOUBLE: return "long double"
        case .TY_WCHAR: return "wchar"
        case .TY_STR: return "str"
        case .TY_WSTR: return "wstr"
        case .TY_ERROR: return "Error"
        default: return "unknown"
    }
}

const char *nc_s_pretty_type_name(Sema *s, const AstType *ty) {
    if (ty == nil) return "void"
    if (ty->kind == .TY_TYPEOF && ty->base != nil) {
        return nc_s_pretty_type_name(s, ty->base)
    }
    StrBuf sb
    nc_sb_init(&sb)
    if (ty->kind == .TY_NAMED && ty->name != nil) {
        nc_sb_append(&sb, ty->name)
    } else if (ty->kind == .TY_PTR) {
        nc_sb_append(&sb, nc_s_pretty_type_name(s, ty->base))
        nc_sb_append_c(&sb, '*')
    } else if (ty->kind == .TY_SLICE) {
        nc_sb_append(&sb, nc_s_pretty_type_name(s, ty->base))
        nc_sb_append(&sb, "[]")
    } else if (ty->kind == .TY_RESULT) {
        nc_sb_append(&sb, nc_s_pretty_type_name(s, ty->base))
        nc_sb_append_c(&sb, '!')
    } else {
        nc_sb_append(&sb, nc_prim_pretty_name(ty->kind))
    }
    char *copy = nc_arena_strdup(s->arena, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
    return copy
}

i32 nc_s_typeinfo_kind(const AstType *ty) {
    if (ty == nil) return 0
    if (ty->kind == .TY_TYPEOF && ty->base != nil) {
        return nc_s_typeinfo_kind(ty->base)
    }
    return (i32)ty->kind
}

bool nc_s_type_eq(Sema *s, const AstType *a, const AstType *b) {
    if (a == nil || b == nil) return a == b
    while (a != nil && a->kind == .TY_TYPEOF && a->base != nil) a = a->base
    while (b != nil && b->kind == .TY_TYPEOF && b->base != nil) b = b->base
    AstType *ua = nc_s_unwrap_typedef(s, (AstType *)a)
    AstType *ub = nc_s_unwrap_typedef(s, (AstType *)b)
    if (ua == nil || ub == nil) return ua == ub
    if (ua->kind != ub->kind) return false
    if (ua->kind == .TY_NAMED) {
        return ua->name != nil && ub->name != nil &&
               strcmp(ua->name, ub->name) == 0
    }
    if (ua->kind == .TY_PTR || ua->kind == .TY_SLICE ||
        ua->kind == .TY_RESULT || ua->kind == .TY_ARRAY) {
        return nc_s_type_eq(s, ua->base, ub->base)
    }
    if (ua->kind == .TY_FN) {
        if (ua->param_count != ub->param_count) return false
        if (!nc_s_type_eq(s, ua->base, ub->base)) return false
        for (usize i = 0; i < ua->param_count; ++i) {
            if (!nc_s_type_eq(s, ua->params[i], ub->params[i])) return false
        }
        return true
    }
    return true
}

static const char *nc_mangle_generic(Arena *a, const char *base,
                                     AstType *const *targs, usize n) {
    StrBuf sb
    nc_sb_init(&sb)
    nc_sb_append(&sb, base)
    for (usize i = 0; i < n; ++i) {
        nc_sb_append(&sb, "__")
        nc_sb_append(&sb, nc_std_type_key(a, targs[i]))
    }
    char *copy = nc_arena_strdup(a, nc_sb_cstr(&sb), sb.len)
    nc_sb_free(&sb)
    return copy
}

static void nc_push_mono(Arena *a, AstDecl ***arr, usize *cnt, usize *cap,
                         AstDecl *d) {
    if (*cnt == *cap) {
        usize nc = *cap ? *cap * 2 : 8
        AstDecl **na = (AstDecl **)nc_arena_alloc(a, nc * sizeof(AstDecl *))
        if (*cnt > 0) memcpy(na, *arr, *cnt * sizeof(AstDecl *))
        *arr = na
        *cap = nc
    }
    (*arr)[*cnt] = d
    *cnt += 1
}

static u32 nc_fn_hash_cstr(const char *s) {
    u32 h = 2166136261u
    for (const u8 *p = (const u8 *)s; *p != 0; ++p) {
        h ^= *p
        h *= 16777619u
    }
    return h
}

static AstDecl *nc_mono_fn_find(const Sema *s, const char *mname) {
    if (s->mono_fn_cap == 0) return nil
    usize mask = s->mono_fn_cap - 1
    usize i = (usize)nc_fn_hash_cstr(mname) & mask
    while (s->mono_fn_slots[i] != nil) {
        if (strcmp(s->mono_fn_slots[i]->c_name, mname) == 0) {
            return s->mono_fn_slots[i]
        }
        i = (i + 1) & mask
    }
    return nil
}

static void nc_mono_fn_put(Sema *s, AstDecl *d) {
    if ((s->mono_func_count + 1) * 2 >= s->mono_fn_cap) {
        usize nc = s->mono_fn_cap ? s->mono_fn_cap * 2 : 64
        AstDecl **ns = (AstDecl **)nc_arena_alloc_zero(
            s->arena, nc * sizeof(AstDecl *))
        for (usize k = 0; k < s->mono_func_count; ++k) {
            usize j = (usize)nc_fn_hash_cstr(s->mono_funcs[k]->c_name) &
                      (nc - 1)
            while (ns[j] != nil) j = (j + 1) & (nc - 1)
            ns[j] = s->mono_funcs[k]
        }
        s->mono_fn_slots = ns
        s->mono_fn_cap = nc
    }
    usize i = (usize)nc_fn_hash_cstr(d->c_name) & (s->mono_fn_cap - 1)
    while (s->mono_fn_slots[i] != nil) i = (i + 1) & (s->mono_fn_cap - 1)
    s->mono_fn_slots[i] = d
}

AstDecl *nc_s_instantiate_struct(Sema *s, AstDecl *recipe,
                                 AstType *const *targs, usize n) {
    const char *mname = nc_mangle_generic(s->arena, recipe->name, targs, n)
    Symbol *existing = nc_s_lookup_type(s, mname)
    if (existing != nil && existing->decl != nil) return existing->decl
    AstDecl *inst = (AstDecl *)nc_arena_alloc(s->arena, sizeof(AstDecl))
    *inst = *recipe
    inst->name = mname
    inst->c_name = mname
    inst->type_params = nil
    inst->type_param_count = 0
    nc_push_mono(s->arena, &s->mono_structs, &s->mono_struct_count,
                 &s->mono_struct_cap, inst)
    nc_s_add_sym(s, s->global, .SYM_TYPE, mname, nil, inst)
    if (recipe->field_count > 0) {
        inst->fields = (Field *)nc_arena_alloc(
            s->arena, recipe->field_count * sizeof(Field))
        for (usize i = 0; i < recipe->field_count; ++i) {
            inst->fields[i] = recipe->fields[i]
            inst->fields[i].ty = nc_s_subst_type(
                s, recipe->fields[i].ty, recipe->type_params, targs, n)
            nc_std_mark_type(s->usage, inst->fields[i].ty)
            if (inst->fields[i].ty != nil &&
                inst->fields[i].ty->kind == .TY_MAP) {
                nc_std_req_map(s->usage, s->arena, inst->fields[i].ty->base,
                               inst->fields[i].ty->val_ty)
            } else if (inst->fields[i].ty != nil &&
                       inst->fields[i].ty->kind == .TY_SLICE) {
                nc_std_req_slice(s->usage, s->arena, inst->fields[i].ty->base)
            } else if (inst->fields[i].ty != nil &&
                       inst->fields[i].ty->kind == .TY_RESULT) {
                nc_std_req_result(s->usage, s->arena, inst->fields[i].ty->base)
            }
        }
    }
    for (usize i = 0; i < s->recipe_method_count; ++i) {
        AstDecl *mr = s->recipe_methods[i]
        if (mr->owner_type == nil ||
            strcmp(mr->owner_type, recipe->name) != 0) {
            continue
        }
        if (mr->type_param_count != n && mr->type_param_count != 0) continue
        const char *const *mtp = recipe->type_params
        if (mr->type_param_count > 0) mtp = mr->type_params
        AstDecl *mi = (AstDecl *)nc_arena_alloc(s->arena, sizeof(AstDecl))
        *mi = *mr
        mi->owner_type = mname
        mi->type_params = nil
        mi->type_param_count = 0
        mi->is_static = true
        mi->is_inline = true
        StrBuf cn
        nc_sb_init(&cn)
        nc_sb_printf(&cn, "%s__%s", mname, mr->name)
        mi->c_name = nc_arena_strdup(s->arena, nc_sb_cstr(&cn), cn.len)
        nc_sb_free(&cn)
        mi->ty = nc_s_subst_type(s, mr->ty, mtp, targs, n)
        nc_std_mark_type(s->usage, mi->ty)
        if (mi->ty != nil && mi->ty->kind == .TY_RESULT) {
            nc_std_req_result(s->usage, s->arena, mi->ty->base)
        } else if (mi->ty != nil && mi->ty->kind == .TY_SLICE) {
            nc_std_req_slice(s->usage, s->arena, mi->ty->base)
        } else if (mi->ty != nil && mi->ty->kind == .TY_MAP) {
            nc_std_req_map(s->usage, s->arena, mi->ty->base, mi->ty->val_ty)
        }
        if (mr->param_count > 0) {
            mi->params = (Param *)nc_arena_alloc(
                s->arena, mr->param_count * sizeof(Param))
            for (usize k = 0; k < mr->param_count; ++k) {
                mi->params[k] = mr->params[k]
                mi->params[k].ty = nc_s_subst_type(
                    s, mr->params[k].ty, mtp, targs, n)
                nc_std_mark_type(s->usage, mi->params[k].ty)
                if (mi->params[k].ty != nil &&
                    mi->params[k].ty->kind == .TY_SLICE) {
                    nc_std_req_slice(s->usage, s->arena,
                                     mi->params[k].ty->base)
                } else if (mi->params[k].ty != nil &&
                           mi->params[k].ty->kind == .TY_RESULT) {
                    nc_std_req_result(s->usage, s->arena,
                                      mi->params[k].ty->base)
                }
            }
        }
        mi->body = nc_s_clone_stmt(s, mr->body, mtp, targs, n)
        nc_push_mono(s->arena, &s->mono_funcs, &s->mono_func_count,
                     &s->mono_func_cap, mi)
        nc_mono_fn_put(s, mi)
        nc_s_add_sym(s, s->global, .SYM_METHOD, mi->name, mi->ty, mi)

        if (mi->body != nil) {
            AstDecl *prev_fn = s->cur_fn
            u32 prev_fid = s->cur_file_id
            bool prev_mut = s->saw_self_mut
            Scope *prev_sc = s->scope
            usize prev_base = s->local_base
            s->cur_fn = mi
            s->cur_file_id = mi->file_id
            s->saw_self_mut = false
            s->local_base = s->local_count
            nc_s_push_scope(s)
            AstType *st = nc_s_make_type(s, .TY_NAMED, mi->loc)
            st->name = mname
            AstType *pt = nc_s_make_type(s, .TY_PTR, mi->loc)
            pt->base = st
            nc_s_add_sym(s, s->scope, .SYM_VAR, "self", pt, nil)
            for (usize k = 0; k < mi->param_count; ++k) {
                nc_s_add_sym(s, s->scope, .SYM_VAR, mi->params[k].name,
                             mi->params[k].ty, nil)
            }
            nc_s_check_stmt(s, mi->body)
            if (!s->saw_self_mut) mi->is_method_const = true
            nc_s_pop_scope(s)
            s->local_base = prev_base
            s->scope = prev_sc
            s->saw_self_mut = prev_mut
            s->cur_file_id = prev_fid
            s->cur_fn = prev_fn
        }
    }
    return inst
}

AstType *nc_s_resolve_type(Sema *s, AstType *ty) {
    if (ty == nil) return nil
    if (ty->kind == .TY_TYPEOF && ty->typeof_expr != nil) {
        if (ty->base == nil) {
            AstType *et = nc_s_check_expr(s, ty->typeof_expr, nil)
            ty->base = (et != nil) ? et : nc_s_make_type(s, .TY_INT, ty->loc)
        }
        return ty->base
    }
    if (ty->kind == .TY_MAP) {
        ty->base = nc_s_resolve_type(s, ty->base)
        ty->val_ty = nc_s_resolve_type(s, ty->val_ty)
        nc_std_req_map(s->usage, s->arena, ty->base, ty->val_ty)
        return ty
    }
    if (ty->kind == .TY_PTR || ty->kind == .TY_SLICE ||
        ty->kind == .TY_ARRAY || ty->kind == .TY_RESULT) {
        ty->base = nc_s_resolve_type(s, ty->base)
        return ty
    }
    if (ty->kind == .TY_NAMED && ty->type_arg_count > 0 && ty->name != nil) {
        for (usize i = 0; i < ty->type_arg_count; ++i) {
            ty->type_args[i] = nc_s_resolve_type(s, ty->type_args[i])
        }
        Symbol *sym = nc_s_lookup_type(s, ty->name)
        if (sym != nil && sym->decl != nil &&
            sym->decl->type_param_count == ty->type_arg_count) {
            AstDecl *inst = nc_s_instantiate_struct(
                s, sym->decl, ty->type_args, ty->type_arg_count)
            ty->name = inst->name
            ty->type_args = nil
            ty->type_arg_count = 0
        }
    }
    return ty
}

static void nc_infer_from_pair(Sema *s, const AstDecl *recipe,
                               const AstType *pty, AstType *aty,
                               AstType **bindings) {
    if (pty == nil || aty == nil) return
    if (pty->kind == .TY_NAMED && pty->name != nil &&
        pty->type_arg_count == 0) {
        for (usize i = 0; i < recipe->type_param_count; ++i) {
            if (strcmp(pty->name, recipe->type_params[i]) == 0 &&
                bindings[i] == nil) {
                if (pty->is_const && aty->is_const) {
                    AstType *cp = (AstType *)nc_arena_alloc(
                        s->arena, sizeof(AstType))
                    *cp = *aty
                    cp->is_const = false
                    bindings[i] = cp
                } else {
                    bindings[i] = aty
                }
                return
            }
        }
    }
    if ((pty->kind == .TY_PTR || pty->kind == .TY_SLICE ||
         pty->kind == .TY_ARRAY) && pty->kind == aty->kind) {
        nc_infer_from_pair(s, recipe, pty->base, aty->base, bindings)
    } else if (pty->kind == .TY_SLICE && aty->kind == .TY_ARRAY) {
        nc_infer_from_pair(s, recipe, pty->base, aty->base, bindings)
    } else if (pty->kind == .TY_MAP && aty->kind == .TY_MAP) {
        nc_infer_from_pair(s, recipe, pty->base, aty->base, bindings)
        nc_infer_from_pair(s, recipe, pty->val_ty, aty->val_ty, bindings)
    } else if (pty->kind == .TY_FN && aty->kind == .TY_FN) {
        nc_infer_from_pair(s, recipe, pty->base, aty->base, bindings)
        for (usize k = 0; k < pty->param_count && k < aty->param_count; ++k) {
            nc_infer_from_pair(s, recipe, pty->params[k], aty->params[k],
                               bindings)
        }
    }
}

bool nc_s_type_uses_tparam(const AstDecl *recipe, const AstType *ty) {
    if (recipe == nil || ty == nil || recipe->type_param_count == 0) {
        return false
    }
    if (ty->kind == .TY_NAMED) {
        if (ty->type_arg_count == 0 && ty->name != nil) {
            for (usize i = 0; i < recipe->type_param_count; ++i) {
                if (strcmp(ty->name, recipe->type_params[i]) == 0) {
                    return true
                }
            }
            return false
        }
        for (usize i = 0; i < ty->type_arg_count; ++i) {
            if (nc_s_type_uses_tparam(recipe, ty->type_args[i])) return true
        }
        return false
    }
    if (ty->kind == .TY_PTR || ty->kind == .TY_SLICE ||
        ty->kind == .TY_ARRAY || ty->kind == .TY_RESULT) {
        return nc_s_type_uses_tparam(recipe, ty->base)
    }
    if (ty->kind == .TY_MAP) {
        return nc_s_type_uses_tparam(recipe, ty->base) ||
               nc_s_type_uses_tparam(recipe, ty->val_ty)
    }
    if (ty->kind == .TY_FN) {
        if (nc_s_type_uses_tparam(recipe, ty->base)) return true
        for (usize i = 0; i < ty->param_count; ++i) {
            if (nc_s_type_uses_tparam(recipe, ty->params[i])) return true
        }
    }
    return false
}

bool nc_s_infer_type_args(Sema *s, const AstDecl *recipe,
                          AstExpr *const *args, usize arg_count,
                          AstType ***out_targs) {
    usize n = recipe->type_param_count
    AstType **binds = (AstType **)nc_arena_alloc_zero(
        s->arena, n * sizeof(AstType *))
    for (usize i = 0; i < arg_count && i < recipe->param_count; ++i) {
        AstType *pty = recipe->params[i].ty
        if (pty == nil || !nc_s_type_uses_tparam(recipe, pty)) continue
        if (pty->kind == .TY_FN && args[i]->kind == .EX_IDENT) {
            Symbol *fs = nc_s_lookup(s, args[i]->text)
            if (fs != nil && fs->kind == .SYM_FUNC && fs->decl != nil) {
                nc_infer_from_pair(s, recipe, pty->base, fs->decl->ty, binds)
                for (usize k = 0;
                     k < pty->param_count && k < fs->decl->param_count; ++k) {
                    nc_infer_from_pair(s, recipe, pty->params[k],
                                       fs->decl->params[k].ty, binds)
                }
                continue
            }
        }
        AstType *at = args[i]->ty
        if (at == nil) {
            if (args[i]->kind == .EX_ENUM_LIT ||
                args[i]->kind == .EX_COMPOUND ||
                (args[i]->kind == .EX_CALL && args[i]->a != nil &&
                 args[i]->a->kind == .EX_ENUM_LIT)) {
                continue
            }
            at = nc_s_check_expr(s, args[i], nil)
        }
        nc_infer_from_pair(s, recipe, pty, at, binds)
    }
    for (usize i = 0; i < n; ++i) {
        if (binds[i] == nil) return false
    }
    *out_targs = binds
    return true
}

AstDecl *nc_s_instantiate_fn(Sema *s, AstDecl *recipe,
                             AstType *const *targs, usize n,
                             SourceLoc call_loc) {
    const char *mname = nc_mangle_generic(s->arena, recipe->name, targs, n)
    AstDecl *found = nc_mono_fn_find(s, mname)
    if (found != nil) return found
    if (n != recipe->type_param_count) {
        nc_diag_errorf(s->diag, call_loc,
                       "wrong number of type arguments for '%s'",
                       recipe->name)
        return nil
    }
    AstDecl *inst = (AstDecl *)nc_arena_alloc(s->arena, sizeof(AstDecl))
    *inst = *recipe
    inst->c_name = mname
    inst->is_static = true
    inst->is_inline = true
    inst->type_params = nil
    inst->type_param_count = 0
    inst->ty = nc_s_subst_type(s, recipe->ty, recipe->type_params, targs, n)
    nc_std_mark_type(s->usage, inst->ty)
    if (inst->ty != nil && inst->ty->kind == .TY_RESULT) {
        nc_std_req_result(s->usage, s->arena, inst->ty->base)
    } else if (inst->ty != nil && inst->ty->kind == .TY_SLICE) {
        nc_std_req_slice(s->usage, s->arena, inst->ty->base)
    } else if (inst->ty != nil && inst->ty->kind == .TY_MAP) {
        nc_std_req_map(s->usage, s->arena, inst->ty->base, inst->ty->val_ty)
    } else if (inst->ty != nil && inst->ty->kind == .TY_PTR &&
               inst->ty->base != nil && inst->ty->base->kind == .TY_MAP) {
        nc_std_req_map(s->usage, s->arena, inst->ty->base->base,
                       inst->ty->base->val_ty)
    }
    if (recipe->param_count > 0) {
        inst->params = (Param *)nc_arena_alloc(
            s->arena, recipe->param_count * sizeof(Param))
        for (usize i = 0; i < recipe->param_count; ++i) {
            inst->params[i] = recipe->params[i]
            inst->params[i].ty = nc_s_subst_type(
                s, recipe->params[i].ty, recipe->type_params, targs, n)
            inst->params[i].def_val = nc_s_clone_expr(
                s, recipe->params[i].def_val, recipe->type_params, targs, n)
            nc_std_mark_type(s->usage, inst->params[i].ty)
            if (inst->params[i].ty != nil &&
                inst->params[i].ty->kind == .TY_SLICE) {
                nc_std_req_slice(s->usage, s->arena, inst->params[i].ty->base)
            } else if (inst->params[i].ty != nil &&
                       inst->params[i].ty->kind == .TY_RESULT) {
                nc_std_req_result(s->usage, s->arena, inst->params[i].ty->base)
            } else if (inst->params[i].ty != nil &&
                       inst->params[i].ty->kind == .TY_MAP) {
                nc_std_req_map(s->usage, s->arena, inst->params[i].ty->base,
                               inst->params[i].ty->val_ty)
            } else if (inst->params[i].ty != nil &&
                       inst->params[i].ty->kind == .TY_PTR &&
                       inst->params[i].ty->base != nil &&
                       inst->params[i].ty->base->kind == .TY_MAP) {
                nc_std_req_map(s->usage, s->arena,
                               inst->params[i].ty->base->base,
                               inst->params[i].ty->base->val_ty)
            }
        }
    }
    inst->body = nc_s_clone_stmt(s, recipe->body, recipe->type_params,
                                 targs, n)
    nc_push_mono(s->arena, &s->mono_funcs, &s->mono_func_count,
                 &s->mono_func_cap, inst)
    nc_mono_fn_put(s, inst)

    AstDecl *prev_fn = s->cur_fn
    u32 prev_fid = s->cur_file_id
    bool prev_mut = s->saw_self_mut
    Scope *prev_sc = s->scope
    usize prev_base = s->local_base
    s->cur_fn = inst
    s->cur_file_id = inst->file_id
    s->saw_self_mut = false
    s->local_base = s->local_count
    nc_s_push_scope(s)
    for (usize i = 0; i < inst->param_count; ++i) {
        nc_s_add_sym(s, s->scope, .SYM_VAR, inst->params[i].name,
                     inst->params[i].ty, nil)
    }
    nc_s_check_stmt(s, inst->body)
    nc_s_pop_scope(s)
    s->local_base = prev_base
    s->scope = prev_sc
    s->saw_self_mut = prev_mut
    s->cur_file_id = prev_fid
    s->cur_fn = prev_fn
    return inst
}
