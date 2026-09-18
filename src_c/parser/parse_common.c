#include "parser/parser.h"

#include <string.h>

static const char *BUILTIN_C_TYPES[] = {
    "size_t", "ptrdiff_t", "time_t", "clock_t", "FILE", "wchar_t",
    "sig_atomic_t", "max_align_t", "jmp_buf", "int8_t", "int16_t", "int32_t",
    "int64_t", "uint8_t", "uint16_t", "uint32_t", "uint64_t", "intptr_t",
    "uintptr_t", "pthread_t", "pthread_mutex_t", "pthread_cond_t",
    "pthread_attr_t", "va_list", "DIR", "pid_t", "LARGE_INTEGER",
    "WIN32_FIND_DATAA", "HANDLE"
};

const Token *p_peek(const Parser *p, size_t ahead)
{
    size_t idx = p->pos + ahead;
    if (idx >= p->count) {
        return &p->toks[p->count - 1u];
    }
    return &p->toks[idx];
}

const Token *p_cur(const Parser *p) { return p_peek(p, 0u); }

const Token *p_advance(Parser *p)
{
    const Token *t = p_cur(p);
    if (p->pos + 1u < p->count) {
        p->pos++;
    }
    return t;
}

bool p_check(const Parser *p, TokenKind k) { return p_cur(p)->kind == k; }

bool p_match(Parser *p, TokenKind k)
{
    if (p_check(p, k)) {
        p_advance(p);
        return true;
    }
    return false;
}

const Token *p_expect(Parser *p, TokenKind k, const char *what)
{
    if (p_check(p, k)) {
        return p_advance(p);
    }
    diag_error(p->diag, p_cur(p)->loc, "expected %s", what);
    return p_cur(p);
}

static bool is_soft_name_kw(TokenKind k)
{
    switch (k) {
        case TOK_KW_I8: case TOK_KW_I16: case TOK_KW_I32: case TOK_KW_I64:
        case TOK_KW_U8: case TOK_KW_U16: case TOK_KW_U32: case TOK_KW_U64:
        case TOK_KW_ISIZE: case TOK_KW_USIZE: case TOK_KW_F32: case TOK_KW_F64:
        case TOK_KW_STR: case TOK_KW_WSTR: case TOK_KW_WCHAR:
        case TOK_KW_GUARD:
            return true;
        default:
            return false;
    }
}

const Token *p_expect_name(Parser *p, const char *what)
{
    const Token *t = p_cur(p);
    if (t->kind == TOK_IDENT || is_soft_name_kw(t->kind)) {
        return p_advance(p);
    }
    diag_error(p->diag, t->loc, "expected %s", what);
    return t;
}

bool p_is_prim_owner_kw(TokenKind k)
{
    switch (k) {
        case TOK_KW_I8: case TOK_KW_I16: case TOK_KW_I32: case TOK_KW_I64:
        case TOK_KW_U8: case TOK_KW_U16: case TOK_KW_U32: case TOK_KW_U64:
        case TOK_KW_ISIZE: case TOK_KW_USIZE: case TOK_KW_F32: case TOK_KW_F64:
        case TOK_KW_BOOL: case TOK_KW_CHAR: case TOK_KW_WCHAR:
        case TOK_KW_STR: case TOK_KW_WSTR:
            return true;
        default:
            return false;
    }
}

AstExpr *p_try_prim_owner_expr(Parser *p)
{
    const Token *t = p_cur(p);
    if (p_is_prim_owner_kw(t->kind) && p_peek(p, 1u)->kind == TOK_DOT) {
        p_advance(p);
        AstExpr *e = p_alloc_expr(p, EX_IDENT, t->loc);
        e->text = t->text;
        e->text_len = t->len;
        return e;
    }
    return NULL;
}

void p_skip_nl(Parser *p)
{
    while (p_check(p, TOK_NEWLINE)) {
        p_advance(p);
    }
}

bool p_at_term(const Parser *p)
{
    TokenKind k = p_cur(p)->kind;
    return k == TOK_NEWLINE || k == TOK_SEMI || k == TOK_RBRACE ||
           k == TOK_EOF;
}

void p_expect_term(Parser *p)
{
    if (p_match(p, TOK_SEMI) || p_match(p, TOK_NEWLINE)) {
        return;
    }
    if (p_check(p, TOK_RBRACE) || p_check(p, TOK_EOF)) {
        return;
    }
    diag_error(p->diag, p_cur(p)->loc, "expected ';' or newline");
}

AstDecl *p_alloc_decl(Parser *p, DeclKind kind, SourceLoc loc)
{
    AstDecl *d = (AstDecl *)arena_alloc_zero(p->arena, sizeof(AstDecl));
    d->kind = kind;
    d->loc = loc;
    d->file_id = p->file_id;
    return d;
}

void p_prescan_types(Parser *p)
{
    size_t n = sizeof(BUILTIN_C_TYPES) / sizeof(BUILTIN_C_TYPES[0]);
    for (size_t i = 0; i < n; ++i) {
        p_register_type(p, intern_cstr(p->intern, BUILTIN_C_TYPES[i]));
    }
    for (size_t i = 0; i + 1u < p->count; ++i) {
        TokenKind k = p->toks[i].kind;
        if (k == TOK_KW_TAGGED && i + 2u < p->count &&
            p->toks[i + 1u].kind == TOK_KW_UNION &&
            p->toks[i + 2u].kind == TOK_IDENT) {
            p_register_type(p, p->toks[i + 2u].text);
        } else if ((k == TOK_KW_STRUCT || k == TOK_KW_UNION ||
             k == TOK_KW_ENUM) &&
            p->toks[i + 1u].kind == TOK_IDENT) {
            p_register_type(p, p->toks[i + 1u].text);
        } else if (k == TOK_KW_TYPEDEF) {
            size_t j = i + 1u;
            const char *last = NULL;
            while (j < p->count && p->toks[j].kind != TOK_SEMI &&
                   p->toks[j].kind != TOK_NEWLINE &&
                   p->toks[j].kind != TOK_EOF) {
                if (p->toks[j].kind == TOK_IDENT) {
                    last = p->toks[j].text;
                }
                if (p->toks[j].kind == TOK_LBRACE) {
                    int dep = 1;
                    j++;
                    while (j < p->count && dep > 0) {
                        if (p->toks[j].kind == TOK_LBRACE) dep++;
                        else if (p->toks[j].kind == TOK_RBRACE) dep--;
                        j++;
                    }
                    continue;
                }
                j++;
            }
            if (last) p_register_type(p, last);
        }
    }
}
