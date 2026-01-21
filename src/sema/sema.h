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
    SymKind kind;
    const char *name;
    const char *owner_type;
    const char *c_name;
    uint32_t file_id;
    bool is_static;
    bool is_const;
    AstType *ty;
    AstDecl *decl;
} Symbol;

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
    AstDecl *cur_fn;
    uint32_t cur_file_id;
    int loop_depth;
    bool in_interp_call;
    bool saw_self_mut;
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
bool s_is_numeric(const AstType *ty);
bool s_is_ptr(const AstType *ty);
bool s_is_nil_expr(const AstExpr *e);
bool s_stmt_always_exits(const AstStmt *st);

void s_check_stmt(Sema *s, AstStmt *st);
AstType *s_check_expr(Sema *s, AstExpr *e, AstType *expected);
void s_check_interp(Sema *s, AstExpr *e);

#endif
