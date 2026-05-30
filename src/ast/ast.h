#ifndef NEOC_AST_H
#define NEOC_AST_H

#include "diag.h"
#include "lexer/lexer.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct AstType AstType;
typedef struct AstExpr AstExpr;
typedef struct AstStmt AstStmt;
typedef struct AstDecl AstDecl;

typedef enum TypeKind {
    TY_VOID,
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
    TY_MAP
} TypeKind;

struct AstType {
    TypeKind kind;
    SourceLoc loc;
    bool is_const;
    bool is_volatile;
    bool is_restrict;
    bool is_atomic;
    bool is_complex;
    const char *name;        /* TY_NAMED */
    AstType *base;           /* PTR, SLICE, ARRAY, RESULT, FN, TYPEOF, MAP K */
    AstType *val_ty;         /* TY_MAP V */
    AstExpr *array_len;      /* TY_ARRAY (NULL for flexible []) */
    AstExpr *typeof_expr;    /* TY_TYPEOF */
    AstType **params;        /* TY_FN */
    size_t param_count;
    AstType **type_args;     /* TY_NAMED<T...> */
    size_t type_arg_count;
};

typedef enum ExprKind {
    EX_INT,
    EX_FLOAT,
    EX_STRING,
    EX_RAW_STRING,
    EX_WSTRING,
    EX_CHAR,
    EX_WCHAR,
    EX_BOOL,
    EX_IDENT,
    EX_ENUM_LIT,      /* .Variant */
    EX_INTERP,        /* "a ${x} b" / L"..." */
    EX_UNARY,
    EX_POSTFIX,       /* x++, x--, x? */
    EX_BINARY,
    EX_TERNARY,
    EX_CAST,          /* (T)e or e as T */
    EX_BITCAST,       /* bitcast<T>(e) */
    EX_SIZEOF_TYPE,
    EX_SIZEOF_EXPR,
    EX_ALIGNOF_TYPE,
    EX_CALL,
    EX_INDEX,
    EX_SLICE,         /* a[lo..<hi] or a[lo...hi] */
    EX_MEMBER,        /* a.b or a->b */
    EX_COMPOUND,      /* Type{...}, (Type){...}, {...} */
    EX_ALLOC,         /* malloc<T>(n) / calloc<T>(n[, init]) */
    EX_EMBED,         /* embed("path") */
    EX_TODO,          /* todo() */
    EX_CATCH,         /* expr catch ... */
    EX_SWITCH,        /* expr switch */
    EX_NAMEOF,        /* nameof(expr) */
    EX_TYPEINFO,      /* typeinfo(T) */
    EX_COMPTIME_SWITCH,/* comptime switch (T) { ... } */
    EX_MAP_LIT,       /* { "a": 1, "b": 2 } */
    EX_IN_RANGE       /* a in lo...hi / a in lo..<hi */
} ExprKind;

typedef struct InitItem {
    bool is_designator_field;
    bool is_designator_index;
    const char *field_name;
    AstExpr *index_expr;
    AstExpr *value;
} InitItem;

typedef struct InterpPart {
    const char *text;
    size_t text_len;
    AstExpr *expr;    /* NULL for trailing segment */
} InterpPart;

typedef struct SwitchArmPat {
    bool is_default;
    bool is_range;
    bool is_inclusive;
    bool is_open_low;
    AstExpr *lo;
    AstExpr *hi;
    const char *bind_name;
    AstType *bind_type;
    const char **bind_names;
    AstType **bind_types;
    size_t bind_count;
    AstType *pat_type;    /* comptime switch (T) arm type */
    AstExpr *guard;
} SwitchArmPat;

typedef struct SwitchArm {
    SwitchArmPat *pats;
    size_t pat_count;
    bool is_default;
    AstExpr *guard;
    AstExpr *body_expr;   /* non-NULL for expr arm */
    AstStmt *body_stmt;   /* non-NULL for stmt arm */
} SwitchArm;

typedef struct CatchClause {
    const char *err_name;
    AstType *err_type;
    AstExpr *fallback_expr;
    AstStmt *handler_stmt;
    bool is_discard;      /* catch {} */
    bool is_return;       /* catch return ... */
    bool is_fail;         /* catch fail ... */
} CatchClause;

struct AstExpr {
    ExprKind kind;
    SourceLoc loc;
    AstType *ty;          /* filled by sema */
    bool is_wide;         /* EX_INTERP */
    bool is_arrow;        /* EX_MEMBER */
    bool is_calloc;       /* EX_ALLOC */
    bool is_inclusive;    /* EX_SLICE */
    bool is_c_cast;       /* EX_CAST */
    TokenKind op;         /* UNARY, POSTFIX, BINARY */
    const char *text;     /* literals, ident, member, enum lit, embed path */
    size_t text_len;
    AstType *target_type; /* CAST, BITCAST, SIZEOF/ALIGNOF, COMPOUND, ALLOC */
    AstExpr *a;           /* lhs / operand / cond / callee / base */
    AstExpr *b;           /* rhs / then / lo */
    AstExpr *c;           /* else / hi */
    AstExpr **args;
    size_t arg_count;
    const char **arg_names; /* optional named call args (.name = val) */
    AstType **type_args;  /* EX_CALL explicit <T...> */
    size_t type_arg_count;
    InitItem *inits;
    size_t init_count;
    InterpPart *parts;
    size_t part_count;
    SwitchArm *arms;
    size_t arm_count;
    CatchClause catch_clause;
    /* Resolved metadata filled by sema */
    const char *resolved_fn;
    bool is_method_call;
    bool is_value_method;
    bool is_static_ref;
    uint32_t owner_file_id;
    bool is_c_array_decay;
    bool is_slice_coerce;
    bool is_map_set;
    bool is_discard_assign;
    bool auto_unwrap;
    bool has_variadic_pack;
    size_t variadic_start;
    AstType *variadic_elem;
    const char *tagged_ctor; /* Type__Variant */
};

typedef enum StmtKind {
    ST_EMPTY,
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
    ST_PREPROC
} StmtKind;

typedef struct CaseItem {
    bool is_default;
    AstExpr *val;
    AstStmt **stmts;
    size_t stmt_count;
} CaseItem;

struct AstStmt {
    StmtKind kind;
    SourceLoc loc;
    AstStmt **stmts;      /* ST_BLOCK */
    size_t stmt_count;
    AstType *var_type;    /* ST_VAR, FOR_* */
    const char *name;     /* ST_VAR, label, goto, break/continue label */
    const char *name2;    /* ST_FOR_SLICE value name when indexed */
    AstType *var_type2;   /* ST_FOR_SLICE value type when indexed */
    bool is_uninit;
    bool is_static;
    bool is_const;
    bool is_inclusive;    /* ST_FOR_RANGE */
    AstExpr *expr;        /* ST_EXPR, IF/GUARD/WHILE cond, RETURN/FAIL */
    AstExpr *init_expr;   /* ST_VAR, ST_FOR_C init, ST_FOR_RANGE lo */
    AstExpr *cond_expr;   /* ST_FOR_C cond, ST_FOR_RANGE hi */
    AstExpr *step_expr;   /* ST_FOR_C step */
    AstStmt *init_stmt;   /* ST_FOR_C typed var init */
    AstStmt *then_stmt;   /* IF, DEFER, WHILE, DO_WHILE, FOR_*, LABEL */
    AstStmt *else_stmt;   /* IF, GUARD */
    SwitchArm *arms;      /* ST_SWITCH_PAT */
    size_t arm_count;
    CaseItem *cases;      /* ST_SWITCH_C */
    size_t case_count;
    const char *msg;      /* ST_STATIC_ASSERT */
    bool is_unhandled_res;/* ST_EXPR returning ReturnType! */
    bool is_map_local;    /* auto-free local mutable map value */
    bool is_map_clone;    /* deep clone from another map value */
    bool is_str_local;    /* auto-free local str if owned (cap > 0) */
    bool is_str_clone;    /* clone str if owned (cap > 0) */
};

typedef enum DeclKind {
    DK_INCLUDE,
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
    DK_STATIC_ASSERT
} DeclKind;

typedef struct Field {
    SourceLoc loc;
    AstType *ty;
    const char *name;
    AstExpr *bit_width;
    AstExpr *def_val;
    AstExpr *align_expr;
    AstType *align_type;
} Field;

typedef struct EnumItem {
    SourceLoc loc;
    const char *name;
    AstExpr *val;
    AstType *payload_ty;  /* DK_TAGGED_UNION single-field payload */
    AstType **payload_tys;
    const char **payload_names;
    size_t payload_count;
} EnumItem;

typedef struct Param {
    SourceLoc loc;
    AstType *ty;
    const char *name;
    AstExpr *def_val;
    bool is_variadic;
} Param;

struct AstDecl {
    DeclKind kind;
    SourceLoc loc;
    uint32_t file_id;
    const char *name;
    const char *owner_type;  /* Struct.method / prim.method */
    AstType *owner_ty;       /* non-NULL for NeoC primitive receivers */
    const char *text;        /* DK_INCLUDE, DK_PREPROC, DK_TEST name */
    bool is_angle;           /* DK_INCLUDE <...> */
    bool is_static;
    bool is_extern;
    bool is_inline;
    bool is_packed;
    bool is_opaque;
    bool is_uninit;
    bool is_method_const;    /* bodyless prototype or inferred by sema */
    bool is_c_varargs;
    bool is_comptime;
    bool is_thread_local;
    const char **type_params;
    size_t type_param_count;
    AstExpr *align_expr;
    AstType *ty;             /* DK_TYPEDEF, DK_VAR, DK_ENUM base, DK_FUNC ret */
    Field *fields;
    size_t field_count;
    EnumItem *items;
    size_t item_count;
    Param *params;
    size_t param_count;
    AstStmt *body;           /* DK_FUNC, DK_TEST */
    AstExpr *init_expr;      /* DK_VAR, DK_STATIC_ASSERT */
    const char *msg;         /* DK_STATIC_ASSERT */
    const char *c_name;      /* mangled name filled by sema */
};

typedef struct AstFile {
    uint32_t file_id;
    const char *path;
    AstDecl **decls;
    size_t decl_count;
} AstFile;

#endif
