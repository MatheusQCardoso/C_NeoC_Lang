#include "emit/emit.h"
#include "platform.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void em_c_str_lit(StrBuf *sb, const char *s, size_t len, bool is_wide)
{
    if (is_wide) sb_append_c(sb, 'L');
    sb_append_c(sb, '"');
    for (size_t i = 0; i < len; ++i) {
        if (s[i] == '\n') sb_append(sb, "\\n");
        else if (s[i] == '\r') sb_append(sb, "\\r");
        else sb_append_c(sb, s[i]);
    }
    sb_append_c(sb, '"');
}

void em_raw_str_lit(StrBuf *sb, const char *s, size_t len)
{
    sb_append_c(sb, '"');
    for (size_t i = 0; i < len; ++i) {
        if (s[i] == '\\' || s[i] == '"') sb_append_c(sb, '\\');
        if (s[i] == '\n') sb_append(sb, "\\n");
        else if (s[i] == '\r') sb_append(sb, "\\r");
        else sb_append_c(sb, s[i]);
    }
    sb_append_c(sb, '"');
}

void em_nc_str_lit(StrBuf *sb, const char *s, size_t len,
                   bool is_raw, bool omit_cast)
{
    sb_append(sb, omit_cast ? "{ (const uint8_t *)"
                            : "(nc_str){ (const uint8_t *)");
    if (is_raw) em_raw_str_lit(sb, s, len);
    else em_c_str_lit(sb, s, len, false);
    if (is_raw || memchr(s, '\\', len) == NULL) {
        sb_printf(sb, ", %zu, 0 }", len);
    } else {
        sb_append(sb, ", sizeof(");
        em_c_str_lit(sb, s, len, false);
        sb_append(sb, ") - 1, 0 }");
    }
}

static const char *map_int_suffix(const char *suf, size_t slen,
                                  const char **out_c_suf)
{
    static const struct { const char *ns, *ct, *cs; } T[] = {
        { "u8", "uint8_t", "u" }, { "u16", "uint16_t", "u" },
        { "u32", "uint32_t", "u" }, { "u64", "uint64_t", "ULL" },
        { "i8", "int8_t", "" }, { "i16", "int16_t", "" },
        { "i32", "int32_t", "" }, { "i64", "int64_t", "LL" },
        { "usize", "size_t", "u" }, { "isize", "ptrdiff_t", "" }
    };
    *out_c_suf = "";
    for (size_t i = 0; i < sizeof(T) / sizeof(T[0]); ++i) {
        if (strlen(T[i].ns) == slen && memcmp(suf, T[i].ns, slen) == 0) {
            *out_c_suf = T[i].cs;
            return T[i].ct;
        }
    }
    return NULL;
}

void em_int_lit(StrBuf *sb, const char *s, size_t len)
{
    if (!s || len == 0u) {
        sb_append_c(sb, '0');
        return;
    }
    bool is_bin = (len >= 2u && s[0] == '0' && (s[1] == 'b' || s[1] == 'B'));
    bool is_hex = (len >= 2u && s[0] == '0' && (s[1] == 'x' || s[1] == 'X'));
    size_t dstart = (is_bin || is_hex) ? 2u : 0u;
    size_t dend = dstart;
    if (is_bin) {
        while (dend < len && (s[dend] == '0' || s[dend] == '1')) dend++;
    } else if (is_hex) {
        while (dend < len &&
               ((s[dend] >= '0' && s[dend] <= '9') ||
                (s[dend] >= 'a' && s[dend] <= 'f') ||
                (s[dend] >= 'A' && s[dend] <= 'F'))) {
            dend++;
        }
    } else {
        while (dend < len && s[dend] >= '0' && s[dend] <= '9') dend++;
    }

    const char *suf = s + dend;
    size_t slen = len - dend;
    const char *c_suf = "";
    const char *cast_ty = map_int_suffix(suf, slen, &c_suf);

    if (cast_ty) sb_printf(sb, "((%s)", cast_ty);
    if (is_bin) {
        uint64_t val = 0u;
        for (size_t i = dstart; i < dend; ++i) {
            val = (val << 1) | (uint64_t)(s[i] - '0');
        }
        sb_printf(sb, "0x%llX", (unsigned long long)val);
    } else {
        sb_append_n(sb, s, dend);
    }
    if (cast_ty) {
        sb_append(sb, c_suf);
        sb_append_c(sb, ')');
    } else {
        sb_append_n(sb, suf, slen);
    }
}

void em_slice_or_arr(Emitter *e, StrBuf *sb, const AstExpr *arg,
                     const AstType *elem_ty)
{
    if (arg && arg->ty && arg->ty->kind == TY_ARRAY) {
        const char *sl_name = em_slice_name(e, elem_ty);
        sb_printf(sb, "(%s){ ", sl_name);
        em_expr(e, sb, arg, NULL);
        sb_append(sb, ", ");
        if (arg->ty->array_len) {
            em_expr(e, sb, arg->ty->array_len, NULL);
        } else {
            sb_append(sb, "(sizeof(");
            em_expr(e, sb, arg, NULL);
            sb_append(sb, ") / sizeof((");
            em_expr(e, sb, arg, NULL);
            sb_append(sb, ")[0]))");
        }
        sb_append(sb, " }");
        return;
    }
    em_expr(e, sb, arg, NULL);
}

void em_arg_maybe_slice(Emitter *e, StrBuf *sb, const AstExpr *arg,
                        const AstType *param_ty)
{
    if (param_ty && param_ty->kind == TY_SLICE && arg->ty &&
        arg->ty->kind == TY_ARRAY) {
        em_slice_or_arr(e, sb, arg, param_ty->base);
        return;
    }
    if (param_ty && param_ty->kind == TY_STR && arg && arg->ty &&
        arg->ty->kind == TY_STR && e->usage->rt_str_own) {
        em_str_temp(e, sb, arg);
        return;
    }
    em_expr(e, sb, arg, param_ty);
}

const char *em_interp_fmt_spec(const AstType *ty, bool is_wide)
{
    if (!ty) return "%d";
    (void)is_wide;
    switch (ty->kind) {
        case TY_STR:     return "%.*s";
        case TY_WSTR:    return "%.*ls";
        case TY_F32:
        case TY_F64:     return "%g";
        case TY_LDOUBLE: return "%Lg";
        case TY_BOOL:    return "%s";
        case TY_CHAR:
        case TY_SCHAR:   return "%c";
        case TY_WCHAR:   return "%lc";
        case TY_I64:
        case TY_LLONG:   return "%lld";
        case TY_U64:
        case TY_ULLONG:  return "%llu";
        case TY_USIZE:   return "%zu";
        case TY_ISIZE:   return "%td";
        case TY_U8: case TY_U16: case TY_U32: case TY_UINT: return "%u";
        case TY_LONG:    return "%ld";
        case TY_ULONG:   return "%lu";
        case TY_PTR:     return "%p";
        case TY_ERROR:   return "%s";
        default:         return "%d";
    }
}

void em_interp_arg(Emitter *e, StrBuf *args, const AstExpr *se)
{
    const AstType *st = se->ty;
    sb_append(args, ", ");
    if (st && st->kind == TY_STR) {
        if (se->kind == EX_IDENT) {
            sb_printf(args, "(int)%s.len, (const char *)%s.ptr",
                      se->text, se->text);
        } else if (e->usage->rt_str_own && em_is_str_rvalue(se)) {
            StrBuf sbuf;
            sb_init(&sbuf);
            em_str_temp(e, &sbuf, se);
            const char *t = sb_cstr(&sbuf);
            sb_printf(args, "(int)%s.len, (const char *)%s.ptr", t, t);
            sb_free(&sbuf);
        } else {
            const char *t = em_tmp(e, "sp");
            StrBuf sbuf;
            sb_init(&sbuf);
            em_expr(e, &sbuf, se, NULL);
            em_indent(e, &e->pre);
            sb_printf(&e->pre, "nc_str %s = %s;\n", t, sb_cstr(&sbuf));
            sb_free(&sbuf);
            sb_printf(args, "(int)%s.len, (const char *)%s.ptr", t, t);
        }
    } else if (st && st->kind == TY_WSTR) {
        const char *t = em_tmp(e, "wp");
        StrBuf wbuf;
        sb_init(&wbuf);
        em_expr(e, &wbuf, se, NULL);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "nc_wstr %s = %s;\n", t, sb_cstr(&wbuf));
        sb_free(&wbuf);
        sb_printf(args, "(int)%s.len, %s.ptr", t, t);
    } else if (st && st->kind == TY_BOOL) {
        sb_append(args, "(");
        em_expr(e, args, se, NULL);
        sb_append(args, ") ? \"true\" : \"false\"");
    } else if (st && st->kind == TY_ERROR) {
        sb_append(args, "(");
        em_expr(e, args, se, NULL);
        sb_append(args, ")->name");
    } else if (st && (st->kind == TY_I64 || st->kind == TY_LLONG)) {
        sb_append(args, "(long long)(");
        em_expr(e, args, se, NULL);
        sb_append_c(args, ')');
    } else if (st && (st->kind == TY_U64 || st->kind == TY_ULLONG)) {
        sb_append(args, "(unsigned long long)(");
        em_expr(e, args, se, NULL);
        sb_append_c(args, ')');
    } else {
        em_expr(e, args, se, NULL);
    }
}

void em_interp_call(Emitter *e, StrBuf *sb, const AstExpr *call)
{
    const char *fn = call->a->text;
    bool is_fmt = (strcmp(fn, "fmt_buf") == 0);
    bool is_wfmt = (strcmp(fn, "wfmt_buf") == 0);
    bool is_w = (strcmp(fn, "wprintln") == 0 || is_wfmt);
    bool is_err = (strcmp(fn, "eprintln") == 0);

    size_t fmt_idx = (is_fmt || is_wfmt) ? 1u : 0u;
    if (call->arg_count <= fmt_idx) {
        sb_append(sb, is_w ? "wprintf(L\"\\n\")" : "printf(\"\\n\")");
        return;
    }

    const AstExpr *farg = call->args[fmt_idx];
    StrBuf fmt;
    StrBuf args;
    sb_init(&fmt);
    sb_init(&args);

    if (farg->kind == EX_INTERP) {
        for (size_t i = 0; i < farg->part_count; ++i) {
            sb_append_n(&fmt, farg->parts[i].text, farg->parts[i].text_len);
            const AstExpr *se = farg->parts[i].expr;
            if (!se) continue;
            sb_append(&fmt, em_interp_fmt_spec(se->ty, is_w));
            em_interp_arg(e, &args, se);
        }
    } else if (farg->kind == EX_STRING || farg->kind == EX_RAW_STRING ||
               farg->kind == EX_WSTRING) {
        sb_append_n(&fmt, farg->text, farg->text_len);
    }

    if (is_fmt || is_wfmt) {
        const char *t_buf = em_tmp(e, "fb");
        const char *t_n = em_tmp(e, "fn");
        AstType elem;
        memset(&elem, 0, sizeof(elem));
        elem.kind = is_wfmt ? TY_WCHAR : TY_U8;

        StrBuf bbuf;
        sb_init(&bbuf);
        em_slice_or_arr(e, &bbuf, call->args[0], &elem);
        em_indent(e, &e->pre);
        sb_printf(&e->pre, "%s %s = %s;\n",
                  is_wfmt ? "nc_slice_wchar" : "nc_slice_u8", t_buf,
                  sb_cstr(&bbuf));
        sb_free(&bbuf);
        em_indent(e, &e->pre);
        if (is_wfmt) {
            sb_printf(&e->pre, "int %s = swprintf(%s.ptr, %s.len, L\"",
                      t_n, t_buf, t_buf);
        } else {
            sb_printf(&e->pre,
                      "int %s = snprintf((char *)%s.ptr, %s.len, \"",
                      t_n, t_buf, t_buf);
        }
        sb_append_n(&e->pre, sb_cstr(&fmt), fmt.len);
        sb_append(&e->pre, "\"");
        sb_append_n(&e->pre, sb_cstr(&args), args.len);
        sb_append(&e->pre, ");\n");
        em_indent(e, &e->pre);
        sb_printf(&e->pre,
                  "size_t %s_len = (%s < 0) ? 0 : "
                  "((size_t)%s >= %s.len ? (%s.len ? %s.len - 1 : 0) : "
                  "(size_t)%s);\n",
                  t_n, t_n, t_n, t_buf, t_buf, t_buf, t_n);
        sb_printf(sb, is_wfmt ? "(nc_wstr){ %s.ptr, %s_len }"
                              : "(nc_str){ %s.ptr, %s_len, 0 }",
                  t_buf, t_n);
    } else if (is_w) {
        sb_append(sb, "wprintf(L\"");
        sb_append_n(sb, sb_cstr(&fmt), fmt.len);
        sb_append(sb, "\\n\"");
        sb_append_n(sb, sb_cstr(&args), args.len);
        sb_append_c(sb, ')');
    } else if (is_err) {
        sb_append(sb, "fprintf(stderr, \"");
        sb_append_n(sb, sb_cstr(&fmt), fmt.len);
        sb_append(sb, "\\n\"");
        sb_append_n(sb, sb_cstr(&args), args.len);
        sb_append_c(sb, ')');
    } else {
        sb_append(sb, "printf(\"");
        sb_append_n(sb, sb_cstr(&fmt), fmt.len);
        sb_append(sb, "\\n\"");
        sb_append_n(sb, sb_cstr(&args), args.len);
        sb_append_c(sb, ')');
    }

    sb_free(&fmt);
    sb_free(&args);
}

void em_embed_data(Emitter *e, StrBuf *sb, const AstExpr *ex)
{
    StrBuf full;
    sb_init(&full);
    const char *slash = strrchr(e->cur_file_path ? e->cur_file_path : "", '/');
    if (slash && ex->text[0] != '/') {
        sb_append_n(&full, e->cur_file_path,
                    (size_t)(slash - e->cur_file_path));
        sb_printf(&full, "/%s", ex->text);
    } else {
        sb_append(&full, ex->text);
    }

    size_t flen = 0u;
    char *data = plat_read_file(sb_cstr(&full), &flen);
    if (!data) {
        data = plat_read_file(ex->text, &flen);
    }
    sb_free(&full);

    if (!data) {
        diag_error(e->diag, ex->loc, "cannot embed file '%s'", ex->text);
        sb_append(sb, "(nc_slice_c_u8){ NULL, 0 }");
        return;
    }

    const char *arr_t = em_tmp(e, "emb");
    em_indent(e, &e->pre);
    sb_printf(&e->pre, "static const uint8_t %s[%zu] = {",
              arr_t, flen ? flen : 1u);
    for (size_t i = 0; i < flen; ++i) {
        if (i % 16u == 0u) sb_append(&e->pre, "\n");
        sb_printf(&e->pre, "0x%02X,", (unsigned char)data[i]);
    }
    if (flen == 0u) sb_append(&e->pre, "0");
    sb_append(&e->pre, "};\n");
    free(data);

    sb_printf(sb, "(nc_slice_c_u8){ %s, %zu }", arr_t, flen);
}
