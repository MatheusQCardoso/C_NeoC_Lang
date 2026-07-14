#ifndef NEOC_SEMA_H
#define NEOC_SEMA_H

#include "arena.h"
#include "ast/ast.h"
#include "diag.h"
#include "loader/loader.h"
#include "std_map/std_map.h"
#include "str.h"

#include <stdbool.h>
#include <stddef.h>

typedef enum SymKind {
    SYM_VAR,
    SYM_FUNC,
    SYM_METHOD,
    SYM_TYPE,
    SYM_ENUM,
    SYM_ERROR
} SymKind;

typedef struct Symbol {
    const char *name;
    const char *owner_type;
    const char *c_name;
    AstType *ty;
    AstDecl *decl;
    uint32_t file_id;
    uint32_t g_sym_next;
    uint32_t g_type_next;
    uint8_t kind;
    bool is_static;
    bool is_const;
} Symbol;

typedef struct SymHash {
    uint32_t *heads;
    size_t cap;
    size_t count;
} SymHash;

typedef struct Scope {
    Symbol *syms;
    size_t count;
    size_t cap;
    struct Scope *parent;
} Scope;

typedef struct Sema {
    Arena *arena;
    InternTable *intern;
    DiagEngine *diag;
    StdUsage *usage;
    LoadedUnit *unit;
    Scope *global;
    Scope *scope;
    Scope local_sentinel;
    Symbol *locals;
    size_t local_count;
    size_t local_cap;
    size_t scope_marks[256];
    size_t scope_depth;
    size_t local_base;
    SymHash g_syms;
    SymHash g_types;
    SymHash g_methods;
    AstType *prim_cache[TY_ERROR + 1];
    AstType *prim_const_cache[TY_ERROR + 1];
    const char *id_self;
    const char *id_nil;
    const char *id_EmptyError;
    const char *id_println;
    const char *id_eprintln;
    const char *id_wprintln;
    const char *id_fmt_buf;
    const char *id_wfmt_buf;
    const char *id_len;
    const char *id_ptr;
    const char *id_to_cstr;
    const char *id_exit;
    const char *id_abort;
    const char *id_nc_type_info;
    AstDecl **recipe_methods;
    size_t recipe_method_count;
    size_t recipe_method_cap;
    AstDecl *cur_fn;
    uint32_t cur_file_id;
    int loop_depth;
    bool in_interp_call;
    bool saw_self_mut;
    AstDecl **mono_structs;
    size_t mono_struct_count;
    size_t mono_struct_cap;
    AstDecl **mono_funcs;
    size_t mono_func_count;
    size_t mono_func_cap;
    AstDecl **mono_fn_slots;
    size_t mono_fn_cap;
} Sema;

bool sema_check_unit(Sema *s, Arena *arena, InternTable *intern,
                     DiagEngine *diag, StdUsage *usage, LoadedUnit *unit);

/* Internal helpers */
void s_push_scope(Sema *s);
void s_pop_scope(Sema *s);
Symbol *s_add_sym(Sema *s, Scope *sc, SymKind kind, const char *name,
                  AstType *ty, AstDecl *decl);
Symbol *s_lookup(Sema *s, const char *name);
Symbol *s_lookup_method(Sema *s, const char *owner, const char *name);
Symbol *s_lookup_type(Sema *s, const char *name);
AstDecl *s_resolve_type_decl(Sema *s, const AstType *ty);
AstType *s_unwrap_typedef(Sema *s, AstType *ty);
AstType *s_make_type(Sema *s, TypeKind kind, SourceLoc loc);
AstType *s_prim_type(Sema *s, TypeKind kind);
AstType *s_prim_const_type(Sema *s, TypeKind kind);
bool s_is_numeric(const AstType *ty);
bool s_is_ptr(const AstType *ty);
bool s_is_nil_expr(const AstExpr *e);
TypeKind s_prim_owner_kind(const char *owner);
const char *s_prim_type_name(TypeKind k);
bool s_is_builtin_prim_member(TypeKind k, const char *name);
bool s_stmt_always_exits(const AstStmt *st);

void s_check_stmt(Sema *s, AstStmt *st);
void s_check_switch_dups(Sema *s, const SwitchArm *arms, size_t arm_count,
                         const AstType *st_ty, SourceLoc sw_loc);
void s_bind_switch_pat(Sema *s, const AstType *st_ty,
                       const SwitchArmPat *pat);
void s_check_const_mut(Sema *s, const AstExpr *lhs, SourceLoc loc);
uint32_t s_sat_bit(TypeKind k);
TypeKind s_int_lit_kind(const char *s, size_t len);
AstType *s_check_expr(Sema *s, AstExpr *e, AstType *expected);
AstType *s_check_member(Sema *s, AstExpr *e, bool is_callee);
AstType *s_check_call(Sema *s, AstExpr *e, AstType *expected);
bool ex_is_pure_str_interp(const AstExpr *ex);
AstType *s_check_interp(Sema *s, AstExpr *e, AstType *expected);

/* Lazy generics & comptime helpers (sema_gen.c) */
bool s_type_eq(Sema *s, const AstType *a, const AstType *b);
AstType *s_resolve_type(Sema *s, AstType *ty);
AstType *s_subst_type(Sema *s, const AstType *ty,
                      const char *const *tparams,
                      AstType *const *targs, size_t n);
AstExpr *s_clone_expr(Sema *s, const AstExpr *ex,
                      const char *const *tp, AstType *const *ta, size_t n);
AstStmt *s_clone_stmt(Sema *s, const AstStmt *st,
                      const char *const *tp, AstType *const *ta, size_t n);
AstDecl *s_instantiate_struct(Sema *s, AstDecl *recipe,
                              AstType *const *targs, size_t n);
AstDecl *s_instantiate_fn(Sema *s, AstDecl *recipe,
                          AstType *const *targs, size_t n, SourceLoc call_loc);
bool s_infer_type_args(Sema *s, const AstDecl *recipe,
                       AstExpr *const *args, size_t arg_count,
                       AstType ***out_targs);
const char *s_pretty_type_name(Sema *s, const AstType *ty);
int s_typeinfo_kind(const AstType *ty);

#endif
