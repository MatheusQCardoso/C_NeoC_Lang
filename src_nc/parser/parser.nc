/* NeoC self-hosted parser state & types */

include "../ast/ast"

struct TypeNameSet {
    const char **names
    usize count
    usize cap
}

struct Parser {
    Arena *arena
    InternTable *intern
    DiagEngine *diag
    const Token *toks
    usize count
    usize pos
    u32 file_id
    TypeNameSet type_names
    bool allow_brace_init
    i32 panic_depth
}
