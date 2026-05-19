/* NeoC self-hosted lexer types & declarations */

include "../diag"

enum TokenKind : u16 {
    TOK_EOF = 0,
    TOK_NEWLINE,
    TOK_PREPROC,
    TOK_IDENT,

    TOK_INT,
    TOK_FLOAT,
    TOK_STRING,
    TOK_RAW_STRING,
    TOK_WSTRING,
    TOK_CHAR,
    TOK_WCHAR,
    TOK_INTERP_START,
    TOK_INTERP_MID,
    TOK_INTERP_END,
    TOK_WINTERP_START,
    TOK_WINTERP_MID,
    TOK_WINTERP_END,

    TOK_LPAREN,
    TOK_RPAREN,
    TOK_LBRACE,
    TOK_RBRACE,
    TOK_LBRACKET,
    TOK_RBRACKET,
    TOK_SEMI,
    TOK_COMMA,
    TOK_DOT,
    TOK_DOTDOTLT,
    TOK_ELLIPSIS,
    TOK_COLON,
    TOK_QUESTION,
    TOK_QQUESTION,
    TOK_BANG,
    TOK_ARROW,
    TOK_FATARROW,
    TOK_TILDE,

    TOK_PLUS,
    TOK_MINUS,
    TOK_STAR,
    TOK_SLASH,
    TOK_PERCENT,
    TOK_PLUS_PCT,
    TOK_MINUS_PCT,
    TOK_STAR_PCT,
    TOK_PLUS_PIPE,
    TOK_MINUS_PIPE,
    TOK_STAR_PIPE,

    TOK_AMP,
    TOK_PIPE,
    TOK_CARET,
    TOK_LSHIFT,
    TOK_RSHIFT,
    TOK_PLUSPLUS,
    TOK_MINUSMINUS,

    TOK_EQ,
    TOK_EQEQ,
    TOK_BANGEQ,
    TOK_LT,
    TOK_LTEQ,
    TOK_GT,
    TOK_GTEQ,
    TOK_AMPAMP,
    TOK_PIPEPIPE,

    TOK_PLUSEQ,
    TOK_MINUSEQ,
    TOK_STAREQ,
    TOK_SLASHEQ,
    TOK_PERCENTEQ,
    TOK_AMPEQ,
    TOK_PIPEEQ,
    TOK_CARETEQ,
    TOK_LSHIFTEQ,
    TOK_RSHIFTEQ,

    TOK_KW_AUTO,
    TOK_KW_BREAK,
    TOK_KW_CASE,
    TOK_KW_CHAR,
    TOK_KW_CONST,
    TOK_KW_CONTINUE,
    TOK_KW_DEFAULT,
    TOK_KW_DO,
    TOK_KW_DOUBLE,
    TOK_KW_ELSE,
    TOK_KW_ENUM,
    TOK_KW_EXTERN,
    TOK_KW_FLOAT,
    TOK_KW_FOR,
    TOK_KW_GOTO,
    TOK_KW_IF,
    TOK_KW_INLINE,
    TOK_KW_INT,
    TOK_KW_LONG,
    TOK_KW_REGISTER,
    TOK_KW_RESTRICT,
    TOK_KW_RETURN,
    TOK_KW_SHORT,
    TOK_KW_SIGNED,
    TOK_KW_SIZEOF,
    TOK_KW_STATIC,
    TOK_KW_STRUCT,
    TOK_KW_SWITCH,
    TOK_KW_TYPEDEF,
    TOK_KW_UNION,
    TOK_KW_UNSIGNED,
    TOK_KW_VOID,
    TOK_KW_VOLATILE,
    TOK_KW_WHILE,
    TOK_KW_ATOMIC,
    TOK_KW_COMPLEX,
    TOK_KW_NORETURN,
    TOK_KW_ALIGNAS_C,
    TOK_KW_ALIGNOF_C,
    TOK_KW_STATIC_ASSERT_C,
    TOK_KW_THREAD_LOCAL_C,
    TOK_KW_BOOL_C,

    TOK_KW_INCLUDE,
    TOK_KW_I8,
    TOK_KW_I16,
    TOK_KW_I32,
    TOK_KW_I64,
    TOK_KW_U8,
    TOK_KW_U16,
    TOK_KW_U32,
    TOK_KW_U64,
    TOK_KW_ISIZE,
    TOK_KW_USIZE,
    TOK_KW_F32,
    TOK_KW_F64,
    TOK_KW_BOOL,
    TOK_KW_WCHAR,
    TOK_KW_STR,
    TOK_KW_WSTR,
    TOK_KW_TRUE,
    TOK_KW_FALSE,
    TOK_KW_FN,
    TOK_KW_FAIL,
    TOK_KW_CATCH,
    TOK_KW_DEFER,
    TOK_KW_GUARD,
    TOK_KW_IN,
    TOK_KW_TAGGED,
    TOK_KW_PACKED,
    TOK_KW_ALIGNAS,
    TOK_KW_ALIGNOF,
    TOK_KW_STATIC_ASSERT,
    TOK_KW_THREAD_LOCAL,
    TOK_KW_AS,
    TOK_KW_BITCAST,
    TOK_KW_UNINIT,
    TOK_KW_COMPTIME,
    TOK_KW_TYPEOF,
    TOK_KW_NAMEOF,
    TOK_KW_TYPEINFO,
    TOK_KW_EMBED,
    TOK_KW_TEST,
    TOK_KW_TODO,
    TOK_KW_MAP,
    TOK_KW_ERROR_TYPE,
    TOK_KW_STRING_TYPE,
    TOK_KW_ANY,
}

struct Token {
    TokenKind kind
    SourceLoc loc
    const char *text
    usize len
}

struct TokenList {
    Token *items
    usize count
    usize cap
}

struct InterpFrame {
    bool is_wide
    i32 brace_depth
}

struct Lexer {
    const char *src
    usize len
    usize pos
    u32 file_id
    u32 line
    u32 col
    bool at_line_start
    i32 paren_depth
    i32 bracket_depth
    TokenKind prev_kind
    InterpFrame[32] interp_stack
    i32 interp_top
    Arena *arena
    InternTable *intern
    DiagEngine *diag
}
