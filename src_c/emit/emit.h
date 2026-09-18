#ifndef NEOC_EMIT_H
#define NEOC_EMIT_H

#include "arena.h"
#include "ast/ast.h"
#include "diag.h"
#include "loader/loader.h"
#include "sema/sema.h"
#include "std_map/std_map.h"
#include "str.h"

#include <stdbool.h>
#include <stddef.h>

typedef struct DeferItem {
    const AstStmt *stmt;
    const char *drop_fn;
    const char *drop_var;
} DeferItem;

typedef struct DeferScope {
    DeferItem *items;
    size_t count;
    size_t cap;
    bool is_loop;
    const char *label;
    struct DeferScope *parent;
} DeferScope;

typedef struct Emitter {
    Arena *arena;
    DiagEngine *diag;
    StdUsage *usage;
    LoadedUnit *unit;
    Sema *sema;
    StrBuf out;
    StrBuf pre;       /* hoisted statements for current stmt */
    StrBuf post;      /* temporary cleanup after current stmt */
    int tmp_id;
    int indent;
    bool is_test_mode;
    bool no_bounds_check;
    bool emit_lines;
    bool extern_errors;
    AstDecl *cur_fn;
    DeferScope *defer_top;
    uint32_t cur_file_id;
    uint32_t cur_line;
    const char *cur_file_path;
    const char *skip_defer_map;
} Emitter;

bool emit_unit_c(Arena *arena, DiagEngine *diag, StdUsage *usage,
                 LoadedUnit *unit, Sema *sema, bool is_test_mode,
                 bool no_bounds_check, StrBuf *out);
bool emit_unit_each(Arena *arena, DiagEngine *diag, StdUsage *usage,
                    LoadedUnit *unit, Sema *sema, bool no_bounds_check,
                    const char *out_dir);

/* Internal emitter helpers */
void em_prepare_usage(Arena *arena, StdUsage *usage);
void em_fn_sig(Emitter *e, StrBuf *o, const AstDecl *d);
void em_line(Emitter *e, SourceLoc loc);
void em_indent(Emitter *e, StrBuf *sb);
const char *em_tmp(Emitter *e, const char *prefix);
void em_type(Emitter *e, StrBuf *sb, const AstType *ty, const char *name);
void em_type_plain(Emitter *e, StrBuf *sb, const AstType *ty);
const char *em_slice_name(Emitter *e, const AstType *elem);
const char *em_res_name(Emitter *e, const AstType *val_ty);
void em_runtime_core(Emitter *e);
void em_runtime_post(Emitter *e);
void em_decl_fwd(Emitter *e);
void em_decl_bodies(Emitter *e);
void em_errors(Emitter *e);
void em_prototypes(Emitter *e);
void em_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
             const AstType *expected);
void em_stmt(Emitter *e, const AstStmt *st);
void em_flush_pre(Emitter *e);
void em_flush_post(Emitter *e);
void em_block(Emitter *e, const AstStmt *st, bool is_loop, const char *label);
void em_loop_stmt(Emitter *e, const AstStmt *st);
void em_defers(Emitter *e, bool stop_at_loop, const char *label);
void em_defers_into(Emitter *e, StrBuf *dst, bool stop_at_loop,
                    const char *label);
void em_stmt_into(Emitter *e, StrBuf *dst, const AstStmt *st);
void em_switch_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                    const AstType *expected);
void em_switch_stmt(Emitter *e, const AstStmt *st);
void em_catch_expr(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_call_expr(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_c_str_lit(StrBuf *sb, const char *s, size_t len, bool is_wide);
void em_raw_str_lit(StrBuf *sb, const char *s, size_t len);
void em_nc_str_lit(StrBuf *sb, const char *s, size_t len,
                   bool is_raw, bool omit_cast);
void em_int_lit(StrBuf *sb, const char *s, size_t len);
void em_slice_or_arr(Emitter *e, StrBuf *sb, const AstExpr *arg,
                     const AstType *elem_ty);
void em_arg_maybe_slice(Emitter *e, StrBuf *sb, const AstExpr *arg,
                        const AstType *param_ty);
bool em_sort_call(Emitter *e, StrBuf *sb, const AstExpr *call);
bool em_bsearch_call(Emitter *e, StrBuf *sb, const AstExpr *call);
void em_interp_call(Emitter *e, StrBuf *sb, const AstExpr *call);
const char *em_interp_fmt_spec(const AstType *ty, bool is_wide);
void em_interp_arg(Emitter *e, StrBuf *args, const AstExpr *se);
void em_str_runtime(Emitter *e);
bool em_is_str_lvalue(const AstExpr *ex);
bool em_is_str_rvalue(const AstExpr *ex);
void em_str_temp(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_standalone_interp(Emitter *e, StrBuf *sb, const AstExpr *ex);
bool em_str_call(Emitter *e, StrBuf *sb, const AstExpr *ex);
bool em_str_member(Emitter *e, StrBuf *sb, const AstExpr *ex);
bool em_str_binop(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_str_index(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_slice_expr(Emitter *e, StrBuf *sb, const AstExpr *ex,
                   const AstType *expected);
bool em_wrap_sat_binop(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_embed_data(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_zero_init(Emitter *e, StrBuf *sb, const AstType *ty);
void em_emit_test_runner(Emitter *e);
void em_maps(Emitter *e);
const char *em_map_name(Emitter *e, const AstType *mty);
void em_map_lit(Emitter *e, StrBuf *sb, const AstExpr *ex);
bool em_map_call(Emitter *e, StrBuf *sb, const AstExpr *ex);
void em_map_for(Emitter *e, const AstStmt *st);

#endif
