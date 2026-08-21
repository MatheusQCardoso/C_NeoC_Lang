/* NeoC self-hosted semantic analyzer types */

include "../loader/loader"

enum SymKind : u8 {
    SYM_VAR = 0,
    SYM_FUNC,
    SYM_METHOD,
    SYM_TYPE,
    SYM_ENUM,
    SYM_ERROR,
}

struct Symbol {
    const char *name
    const char *owner_type
    const char *c_name
    AstType *ty
    AstDecl *decl
    u32 file_id
    u32 g_sym_next
    u32 g_type_next
    SymKind kind
    bool is_static
    bool is_const
}

struct SymHash {
    u32 *heads
    usize cap
    usize count
}

struct Scope {
    Symbol *syms
    usize count
    usize cap
    Scope *parent
}

struct Sema {
    Arena *arena
    InternTable *intern
    DiagEngine *diag
    StdUsage *usage
    LoadedUnit *unit
    Scope *global
    Scope *scope
    Scope local_sentinel
    Symbol *locals
    usize local_count
    usize local_cap
    usize[256] scope_marks
    usize scope_depth
    usize local_base
    SymHash g_syms
    SymHash g_types
    SymHash g_methods
    AstType *[32] prim_cache
    AstType *[32] prim_const_cache
    const char *id_self
    const char *id_nil
    const char *id_EmptyError
    const char *id_println
    const char *id_eprintln
    const char *id_wprintln
    const char *id_fmt_buf
    const char *id_wfmt_buf
    const char *id_len
    const char *id_ptr
    const char *id_to_cstr
    const char *id_exit
    const char *id_abort
    const char *id_nc_type_info
    AstDecl **recipe_methods
    usize recipe_method_count
    usize recipe_method_cap
    AstDecl *cur_fn
    u32 cur_file_id
    i32 loop_depth
    bool in_interp_call
    bool saw_self_mut
    AstDecl **mono_structs
    usize mono_struct_count
    usize mono_struct_cap
    AstDecl **mono_funcs
    usize mono_func_count
    usize mono_func_cap
    AstDecl **mono_fn_slots
    usize mono_fn_cap
}
