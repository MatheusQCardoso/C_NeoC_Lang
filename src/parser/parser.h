#ifndef NEOC_PARSER_H
#define NEOC_PARSER_H

#include "arena.h"
#include "ast/ast.h"
#include "diag.h"
#include "lexer/lexer.h"
#include "str.h"

#include <stdbool.h>
#include <stddef.h>

typedef struct TypeNameSet {
    const char **names;
    size_t count;
    size_t cap;
    const char **buckets;
    size_t bucket_cap;
    size_t bucket_synced;
} TypeNameSet;

typedef struct Parser {
    Arena *arena;
    InternTable *intern;
    DiagEngine *diag;
    const Token *toks;
    size_t count;
    size_t pos;
    uint32_t file_id;
    TypeNameSet type_names;
    bool allow_brace_init;
    int panic_depth;
} Parser;

bool parse_file(Arena *arena, InternTable *intern, DiagEngine *diag,
                uint32_t file_id, const char *path,
                const TokenList *toks, AstFile *out);
bool parse_file_with_types(Arena *arena, InternTable *intern, DiagEngine *diag,
                           uint32_t file_id, const char *path,
                           const TokenList *toks,
                           const char *const *known_types, size_t known_count,
                           AstFile *out);

/* Internal parser helpers */
const Token *p_peek(const Parser *p, size_t ahead);
const Token *p_cur(const Parser *p);
const Token *p_advance(Parser *p);
bool p_check(const Parser *p, TokenKind k);
bool p_match(Parser *p, TokenKind k);
const Token *p_expect(Parser *p, TokenKind k, const char *what);
const Token *p_expect_name(Parser *p, const char *what);
bool p_is_prim_owner_kw(TokenKind k);
AstExpr *p_try_prim_owner_expr(Parser *p);
void p_skip_nl(Parser *p);
void p_expect_term(Parser *p);
bool p_at_term(const Parser *p);

void p_register_type(Parser *p, const char *name);
bool p_is_type_name(const Parser *p, const char *name);
bool p_is_type_start(const Parser *p, size_t offset);

AstType *p_alloc_type(Parser *p, TypeKind kind, SourceLoc loc);
AstExpr *p_alloc_expr(Parser *p, ExprKind kind, SourceLoc loc);
AstStmt *p_alloc_stmt(Parser *p, StmtKind kind, SourceLoc loc);
AstDecl *p_alloc_decl(Parser *p, DeclKind kind, SourceLoc loc);

AstType *p_parse_type(Parser *p);
AstType *p_parse_type_suffixes(Parser *p, AstType *base, const char **out_name);
AstType *p_parse_fn_type(Parser *p, SourceLoc loc);
void p_parse_tu_payload(Parser *p, EnumItem *it);
bool p_try_parse_type_args(Parser *p, AstType ***out_args, size_t *out_count,
                           bool require_lparen);

AstExpr *p_parse_expr(Parser *p, int min_prec);
AstExpr *p_parse_assign_expr(Parser *p);
AstExpr *p_parse_compound_lit(Parser *p, AstType *ty, SourceLoc loc);
AstExpr *p_parse_switch_expr(Parser *p, SourceLoc loc);
AstExpr *p_parse_interp(Parser *p, bool is_wide);
AstExpr *p_parse_comptime_switch(Parser *p, SourceLoc loc);
void p_concat_str_lits(Parser *p, TokenKind kind, const Token *first,
                       const char **out_text, size_t *out_len);

AstStmt *p_parse_stmt(Parser *p);
AstStmt *p_parse_block(Parser *p);
AstStmt *p_parse_var_stmt(Parser *p, bool is_static, bool is_const_hint);
SwitchArm *p_parse_switch_arms(Parser *p, bool is_expr, size_t *out_count);

AstDecl *p_parse_decl(Parser *p);
void p_prescan_types(Parser *p);

#endif
