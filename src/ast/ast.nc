/* NeoC self-hosted AST types */

include "../lexer/lexer"

enum TypeKind : u8 {
    TY_VOID = 0,
    TY_BOOL,
    TY_CHAR,
    TY_SCHAR,
    TY_UCHAR,
    TY_SHORT,
    TY_USHORT,
    TY_INT,
    TY_UINT,
    TY_LONG,
    TY_ULONG,
    TY_LLONG,
    TY_ULLONG,
    TY_I8,
    TY_I16,
    TY_I32,
    TY_I64,
    TY_U8,
    TY_U16,
    TY_U32,
    TY_U64,
    TY_ISIZE,
    TY_USIZE,
    TY_F32,
    TY_F64,
    TY_LDOUBLE,
    TY_WCHAR,
    TY_STR,
    TY_WSTR,
    TY_ERROR,
    TY_NAMED,
    TY_PTR,
    TY_SLICE,
    TY_ARRAY,
    TY_FN,
    TY_RESULT,
    TY_TYPEOF,
    TY_MAP,
}

struct AstType {
    const char *name
    AstType *base
    AstType *val_ty
    AstExpr *array_len
    AstExpr *typeof_expr
    AstType **params
    usize param_count
    AstType **type_args
    usize type_arg_count
    SourceLoc loc
    TypeKind kind
    bool is_const
    bool is_volatile
    bool is_restrict
    bool is_atomic
    bool is_complex
    u8 c_tag
}

enum ExprKind : u8 {
    EX_INT = 0,
    EX_FLOAT,
    EX_STRING,
    EX_RAW_STRING,
    EX_WSTRING,
    EX_CHAR,
    EX_WCHAR,
    EX_BOOL,
    EX_IDENT,
    EX_ENUM_LIT,
    EX_INTERP,
    EX_UNARY,
    EX_POSTFIX,
    EX_BINARY,
    EX_TERNARY,
    EX_CAST,
    EX_BITCAST,
    EX_SIZEOF_TYPE,
    EX_SIZEOF_EXPR,
    EX_ALIGNOF_TYPE,
    EX_CALL,
    EX_INDEX,
    EX_SLICE,
    EX_MEMBER,
    EX_COMPOUND,
    EX_ALLOC,
    EX_EMBED,
    EX_TODO,
    EX_VA_ARG,
    EX_CATCH,
    EX_SWITCH,
    EX_NAMEOF,
    EX_TYPEINFO,
    EX_COMPTIME_SWITCH,
    EX_MAP_LIT,
    EX_IN_RANGE,
}

struct InitItem {
    const char *field_name
    AstExpr *index_expr
    AstExpr *value
    bool is_designator_field
    bool is_designator_index
}

struct InterpPart {
    const char *text
    AstExpr *expr
    u32 text_len
}

struct SwitchArmPat {
    AstExpr *lo
    AstExpr *hi
    const char *bind_name
    AstType *bind_type
    const char **bind_names
    AstType **bind_types
    usize bind_count
    AstType *pat_type
    AstExpr *guard_expr
    bool is_default
    bool is_range
    bool is_inclusive
    bool is_open_low
}

struct SwitchArm {
    SwitchArmPat *pats
    usize pat_count
    AstExpr *guard_expr
    AstExpr *body_expr
    AstStmt *body_stmt
    bool is_default
}

struct CatchClause {
    const char *err_name
    AstType *err_type
    AstExpr *fallback_expr
    AstStmt *handler_stmt
    bool is_discard
    bool is_return
    bool is_fail
}

struct AstExpr {
    AstType *ty
    const char *text
    AstType *target_type
    AstExpr *a
    AstExpr *b
    AstExpr *c
    AstExpr **args
    usize arg_count
    const char **arg_names
    AstType **type_args
    usize type_arg_count
    InitItem *inits
    usize init_count
    InterpPart *parts
    usize part_count
    SwitchArm *arms
    usize arm_count
    CatchClause catch_clause
    const char *resolved_fn
    AstDecl *resolved_decl
    usize variadic_start
    AstType *variadic_elem
    const char *tagged_ctor
    SourceLoc loc
    u32 text_len
    u32 owner_file_id
    TokenKind op
    ExprKind kind
    bool is_wide
    bool is_arrow
    bool is_calloc
    bool is_inclusive
    bool is_c_cast
    bool is_method_call
    bool is_value_method
    bool is_static_ref
    bool is_c_array_decay
    bool is_slice_coerce
    bool is_map_set
    bool is_discard_assign
    bool auto_unwrap
    bool has_variadic_pack
}

enum StmtKind : u8 {
    ST_EMPTY = 0,
    ST_BLOCK,
    ST_VAR,
    ST_EXPR,
    ST_IF,
    ST_GUARD,
    ST_DEFER,
    ST_RETURN,
    ST_FAIL,
    ST_BREAK,
    ST_CONTINUE,
    ST_GOTO,
    ST_LABEL,
    ST_WHILE,
    ST_DO_WHILE,
    ST_FOR_C,
    ST_FOR_RANGE,
    ST_FOR_SLICE,
    ST_SWITCH_C,
    ST_SWITCH_PAT,
    ST_STATIC_ASSERT,
    ST_PREPROC,
}

struct CaseItem {
    AstExpr *val
    AstStmt **stmts
    usize stmt_count
    bool is_default
}

struct AstStmt {
    AstStmt **stmts
    usize stmt_count
    AstType *var_type
    const char *name
    const char *name2
    AstType *var_type2
    AstExpr *expr
    AstExpr *init_expr
    AstExpr *cond_expr
    AstExpr *step_expr
    AstStmt *init_stmt
    AstStmt *then_stmt
    AstStmt *else_stmt
    SwitchArm *arms
    usize arm_count
    CaseItem *cases
    usize case_count
    const char *msg
    SourceLoc loc
    StmtKind kind
    bool is_uninit
    bool is_static
    bool is_const
    bool is_inclusive
    bool is_unhandled_res
    bool is_map_local
    bool is_map_clone
    bool is_str_local
    bool is_str_clone
}

enum DeclKind : u8 {
    DK_INCLUDE = 0,
    DK_PREPROC,
    DK_STRUCT,
    DK_UNION,
    DK_TAGGED_UNION,
    DK_ENUM,
    DK_ERROR,
    DK_TYPEDEF,
    DK_VAR,
    DK_FUNC,
    DK_TEST,
    DK_STATIC_ASSERT,
}

struct Field {
    AstType *ty
    const char *name
    AstExpr *bit_width
    AstExpr *def_val
    AstExpr *align_expr
    AstType *align_type
    SourceLoc loc
}

struct EnumItem {
    const char *name
    AstExpr *val
    AstType *payload_ty
    AstType **payload_tys
    const char **payload_names
    usize payload_count
    SourceLoc loc
}

struct Param {
    AstType *ty
    const char *name
    AstExpr *def_val
    SourceLoc loc
    bool is_variadic
}

struct AstDecl {
    const char *name
    const char *owner_type
    AstType *owner_ty
    const char *text
    const char **type_params
    usize type_param_count
    AstExpr *align_expr
    AstType *ty
    Field *fields
    usize field_count
    EnumItem *items
    usize item_count
    Param *params
    usize param_count
    AstStmt *body
    AstExpr *init_expr
    const char *msg
    const char *c_name
    SourceLoc loc
    u32 file_id
    DeclKind kind
    bool is_angle
    bool is_static
    bool is_extern
    bool is_inline
    bool is_packed
    bool is_opaque
    bool is_uninit
    bool is_method_const
    bool is_c_varargs
    bool is_comptime
    bool is_thread_local
}

struct AstFile {
    const char *path
    AstDecl **decls
    usize decl_count
    u32 file_id
}
