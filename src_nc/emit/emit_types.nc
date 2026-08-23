/* NeoC self-hosted C11 emitter types & helpers */

include "../sema/sema"

struct DeferItem {
    const AstStmt *stmt
    const char *drop_fn
    const char *drop_var
}

struct DeferScope {
    DeferItem *items
    usize count
    usize cap
    bool is_loop
    const char *label
    DeferScope *parent
}

struct Emitter {
    Arena *arena
    DiagEngine *diag
    StdUsage *usage
    LoadedUnit *unit
    Sema *sema
    StrBuf out
    StrBuf pre
    StrBuf post
    i32 tmp_id
    i32 indent
    bool is_test_mode
    bool no_bounds_check
    bool emit_lines
    bool extern_errors
    AstDecl *cur_fn
    DeferScope *defer_top
    u32 cur_file_id
    u32 cur_line
    const char *cur_file_path
    const char *skip_defer_map
}

void nc_em_lines(StrBuf *o, const char *const *lines, usize n) {
    for (usize i = 0; i < n; ++i) {
        nc_sb_append(o, lines[i])
        nc_sb_append_c(o, '\n')
    }
}
