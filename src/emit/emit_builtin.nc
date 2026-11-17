/* NeoC self-hosted builtin, literal, interp, and embed emitter */

include "emit_types"

struct IntSufEntry {
    const char *ns
    const char *ct
    const char *cs
}

void nc_em_c_str_lit(StrBuf *sb, const char *s, usize len, bool is_wide) {
    if (is_wide) nc_sb_append_c(sb, 'L')
    nc_sb_append_c(sb, '"')
    for (usize i = 0; i < len; ++i) {
        if (s[i] == '\n') nc_sb_append(sb, "\\n")
        else if (s[i] == '\r') nc_sb_append(sb, "\\r")
        else nc_sb_append_c(sb, s[i])
    }
    nc_sb_append_c(sb, '"')
}

void nc_em_raw_str_lit(StrBuf *sb, const char *s, usize len) {
    nc_sb_append_c(sb, '"')
    for (usize i = 0; i < len; ++i) {
        if (s[i] == '\\' || s[i] == '"') nc_sb_append_c(sb, '\\')
        if (s[i] == '\n') nc_sb_append(sb, "\\n")
        else if (s[i] == '\r') nc_sb_append(sb, "\\r")
        else nc_sb_append_c(sb, s[i])
    }
    nc_sb_append_c(sb, '"')
}

void nc_em_nc_str_lit(StrBuf *sb, const char *s, usize len,
                      bool is_raw, bool omit_cast) {
    if (omit_cast) nc_sb_append(sb, "{ (const uint8_t *)")
    else nc_sb_append(sb, "(nc_str){ (const uint8_t *)")
    if (is_raw) nc_em_raw_str_lit(sb, s, len)
    else nc_em_c_str_lit(sb, s, len, false)
    if (is_raw || memchr(s, '\\', len) == nil) {
        nc_sb_printf(sb, ", %zu, 0 }", len)
    } else {
        nc_sb_append(sb, ", sizeof(")
        nc_em_c_str_lit(sb, s, len, false)
        nc_sb_append(sb, ") - 1, 0 }")
    }
}

static const char *nc_map_int_suffix(const char *suf, usize slen,
                                     const char **out_c_suf) {
    static const IntSufEntry tbl[10] = {
        { "u8", "uint8_t", "u" }, { "u16", "uint16_t", "u" },
        { "u32", "uint32_t", "u" }, { "u64", "uint64_t", "ULL" },
        { "i8", "int8_t", "" }, { "i16", "int16_t", "" },
        { "i32", "int32_t", "" }, { "i64", "int64_t", "LL" },
        { "usize", "size_t", "u" }, { "isize", "ptrdiff_t", "" },
    }
    *out_c_suf = ""
    for (usize i = 0; i < 10; ++i) {
        if (strlen(tbl[i].ns) == slen && memcmp(suf, tbl[i].ns, slen) == 0) {
            *out_c_suf = tbl[i].cs
            return tbl[i].ct
        }
    }
    return nil
}

void nc_em_int_lit(StrBuf *sb, const char *s, usize len) {
    if (s == nil || len == 0) { nc_sb_append_c(sb, '0'); return }
    bool is_bin = (len >= 2 && s[0] == '0' && (s[1] == 'b' || s[1] == 'B'))
    bool is_hex = (len >= 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X'))
    usize dstart = (is_bin || is_hex) ? 2 : 0
    usize dend = dstart
    if (is_bin) {
        while (dend < len && (s[dend] == '0' || s[dend] == '1')) dend += 1
    } else if (is_hex) {
        while (dend < len &&
               ((s[dend] >= '0' && s[dend] <= '9') ||
                (s[dend] >= 'a' && s[dend] <= 'f') ||
                (s[dend] >= 'A' && s[dend] <= 'F'))) dend += 1
    } else {
        while (dend < len && s[dend] >= '0' && s[dend] <= '9') dend += 1
    }
    const char *suf = s + dend
    usize slen = len - dend
    const char *c_suf = ""
    const char *cast_ty = nc_map_int_suffix(suf, slen, &c_suf)
    if (cast_ty != nil) nc_sb_printf(sb, "((%s)", cast_ty)
    if (is_bin) {
        u64 val = 0
        for (usize i = dstart; i < dend; ++i) {
            val = (val << 1) | (u64)(s[i] - '0')
        }
        nc_sb_printf(sb, "0x%llX", (unsigned long long)val)
    } else {
        nc_sb_append_n(sb, s, dend)
    }
    if (cast_ty != nil) {
        nc_sb_append(sb, c_suf)
        nc_sb_append_c(sb, ')')
    } else {
        nc_sb_append_n(sb, suf, slen)
    }
}

void nc_em_slice_or_arr(Emitter *e, StrBuf *sb, const AstExpr *arg,
                        const AstType *elem_ty) {
    if (arg != nil && arg->ty != nil && arg->ty->kind == .TY_ARRAY) {
        const char *sl_name = nc_em_slice_name(e, elem_ty)
        nc_sb_printf(sb, "(%s){ ", sl_name)
        nc_em_expr(e, sb, arg, nil)
        nc_sb_append(sb, ", ")
        if (arg->ty->array_len != nil) {
            nc_em_expr(e, sb, arg->ty->array_len, nil)
        } else {
            nc_sb_append(sb, "(sizeof(")
            nc_em_expr(e, sb, arg, nil)
            nc_sb_append(sb, ") / sizeof((")
            nc_em_expr(e, sb, arg, nil)
            nc_sb_append(sb, ")[0]))")
        }
        nc_sb_append(sb, " }")
        return
    }
    nc_em_expr(e, sb, arg, nil)
}

void nc_em_arg_maybe_slice(Emitter *e, StrBuf *sb, const AstExpr *arg,
                           const AstType *param_ty) {
    if (param_ty != nil && param_ty->kind == .TY_SLICE &&
        arg != nil && arg->ty != nil && arg->ty->kind == .TY_ARRAY) {
        nc_em_slice_or_arr(e, sb, arg, param_ty->base)
        return
    }
    if (param_ty != nil && param_ty->kind == .TY_SLICE &&
        arg != nil && arg->ty != nil && arg->ty->kind == .TY_SLICE &&
        param_ty->base != nil && param_ty->base->is_const &&
        arg->ty->base != nil && !arg->ty->base->is_const) {
        const char *stmp = nc_em_tmp(e, "sl")
        const char *sn = nc_em_slice_name(e, param_ty->base)
        StrBuf aex
        nc_sb_init(&aex)
        nc_em_expr(e, &aex, arg, nil)
        nc_em_indent(e, &e->pre)
        nc_em_type(e, &e->pre, arg->ty, stmp)
        nc_sb_append(&e->pre, " = ")
        nc_sb_append_n(&e->pre, nc_sb_cstr(&aex), aex.len)
        nc_sb_append(&e->pre, ";\n")
        nc_sb_free(&aex)
        nc_sb_printf(sb, "(%s){ %s.ptr, %s.len }", sn, stmp, stmp)
        return
    }
    if (param_ty != nil && param_ty->kind == .TY_STR && arg != nil &&
        arg->ty != nil && arg->ty->kind == .TY_STR && e->usage->rt_str_own) {
        nc_em_str_temp(e, sb, arg)
        return
    }
    nc_em_expr(e, sb, arg, param_ty)
}

const char *nc_em_interp_fmt_spec(const AstType *ty, bool _) {
    if (ty == nil) return "%d"
    switch (ty->kind) {
        case .TY_STR: return "%.*s"
        case .TY_WSTR: return "%.*ls"
        case .TY_F32: case .TY_F64: return "%g"
        case .TY_LDOUBLE: return "%Lg"
        case .TY_BOOL: case .TY_ERROR: return "%s"
        case .TY_CHAR: case .TY_SCHAR: return "%c"
        case .TY_WCHAR: return "%lc"
        case .TY_I64: case .TY_LLONG: return "%lld"
        case .TY_U64: case .TY_ULLONG: return "%llu"
        case .TY_USIZE: return "%zu"
        case .TY_ISIZE: return "%td"
        case .TY_U8: case .TY_U16: case .TY_U32: case .TY_UINT: return "%u"
        case .TY_LONG: return "%ld"
        case .TY_ULONG: return "%lu"
        case .TY_PTR: return "%p"
        default: return "%d"
    }
}

void nc_em_interp_arg(Emitter *e, StrBuf *args, const AstExpr *se) {
    const AstType *st = se->ty
    nc_sb_append(args, ", ")
    if (st != nil && st->kind == .TY_STR) {
        if (se->kind == .EX_IDENT) {
            nc_sb_printf(args, "(int)%s.len, (const char *)%s.ptr",
                         se->text, se->text)
        } else if (e->usage->rt_str_own && nc_em_is_str_rvalue(se)) {
            StrBuf sbuf
            nc_sb_init(&sbuf)
            nc_em_str_temp(e, &sbuf, se)
            const char *t = nc_sb_cstr(&sbuf)
            nc_sb_printf(args, "(int)%s.len, (const char *)%s.ptr", t, t)
            nc_sb_free(&sbuf)
        } else {
            const char *t = nc_em_tmp(e, "sp")
            StrBuf sbuf
            nc_sb_init(&sbuf)
            nc_em_expr(e, &sbuf, se, nil)
            nc_em_indent(e, &e->pre)
            nc_sb_printf(&e->pre, "nc_str %s = %s;\n", t, nc_sb_cstr(&sbuf))
            nc_sb_free(&sbuf)
            nc_sb_printf(args, "(int)%s.len, (const char *)%s.ptr", t, t)
        }
    } else if (st != nil && st->kind == .TY_WSTR) {
        const char *t = nc_em_tmp(e, "wp")
        StrBuf wbuf
        nc_sb_init(&wbuf)
        nc_em_expr(e, &wbuf, se, nil)
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "nc_wstr %s = %s;\n", t, nc_sb_cstr(&wbuf))
        nc_sb_free(&wbuf)
        nc_sb_printf(args, "(int)%s.len, %s.ptr", t, t)
    } else if (st != nil && st->kind == .TY_BOOL) {
        nc_sb_append(args, "(")
        nc_em_expr(e, args, se, nil)
        nc_sb_append(args, ") ? \"true\" : \"false\"")
    } else if (st != nil && st->kind == .TY_ERROR) {
        nc_sb_append(args, "(")
        nc_em_expr(e, args, se, nil)
        nc_sb_append(args, ")->name")
    } else if (st != nil && (st->kind == .TY_I64 || st->kind == .TY_LLONG)) {
        nc_sb_append(args, "(long long)(")
        nc_em_expr(e, args, se, nil)
        nc_sb_append_c(args, ')')
    } else if (st != nil && (st->kind == .TY_U64 || st->kind == .TY_ULLONG)) {
        nc_sb_append(args, "(unsigned long long)(")
        nc_em_expr(e, args, se, nil)
        nc_sb_append_c(args, ')')
    } else {
        nc_em_expr(e, args, se, nil)
    }
}

void nc_em_interp_call(Emitter *e, StrBuf *sb, const AstExpr *call) {
    const char *hname = call->a->text
    bool is_fmt = (strcmp(hname, "fmt_buf") == 0)
    bool is_wfmt = (strcmp(hname, "wfmt_buf") == 0)
    bool is_w = (strcmp(hname, "wprintln") == 0 || is_wfmt)
    bool is_err = (strcmp(hname, "eprintln") == 0)
    usize fmt_idx = (is_fmt || is_wfmt) ? 1 : 0
    if (call->arg_count <= fmt_idx) {
        nc_sb_append(sb, is_w ? "wprintf(L\"\\n\")" : "printf(\"\\n\")")
        return
    }
    const AstExpr *farg = call->args[fmt_idx]
    StrBuf fmt
    StrBuf args
    nc_sb_init(&fmt)
    nc_sb_init(&args)
    if (farg->kind == .EX_INTERP) {
        for (usize i = 0; i < farg->part_count; ++i) {
            nc_sb_append_n(&fmt, farg->parts[i].text, farg->parts[i].text_len)
            const AstExpr *se = farg->parts[i].expr
            if (se == nil) continue
            nc_sb_append(&fmt, nc_em_interp_fmt_spec(se->ty, is_w))
            nc_em_interp_arg(e, &args, se)
        }
    } else if (farg->kind == .EX_STRING || farg->kind == .EX_RAW_STRING ||
               farg->kind == .EX_WSTRING) {
        nc_sb_append_n(&fmt, farg->text, farg->text_len)
    }
    if (is_fmt || is_wfmt) {
        const char *t_buf = nc_em_tmp(e, "fb")
        const char *t_n = nc_em_tmp(e, "fn")
        AstType elem
        memset(&elem, 0, sizeof(AstType))
        elem.kind = is_wfmt ? .TY_WCHAR : .TY_U8
        StrBuf bbuf
        nc_sb_init(&bbuf)
        nc_em_slice_or_arr(e, &bbuf, call->args[0], &elem)
        nc_em_indent(e, &e->pre)
        const char *sl_t = is_wfmt ? "nc_slice_wchar" : "nc_slice_u8"
        nc_sb_printf(&e->pre, "%s %s = %s;\n", sl_t, t_buf, nc_sb_cstr(&bbuf))
        nc_sb_free(&bbuf)
        nc_em_indent(e, &e->pre)
        if (is_wfmt) {
            nc_sb_printf(&e->pre, "int %s = swprintf(%s.ptr, %s.len, L\"",
                         t_n, t_buf, t_buf)
        } else {
            nc_sb_printf(&e->pre,
                         "int %s = snprintf((char *)%s.ptr, %s.len, \"",
                         t_n, t_buf, t_buf)
        }
        nc_sb_append_n(&e->pre, nc_sb_cstr(&fmt), fmt.len)
        nc_sb_append(&e->pre, "\"")
        nc_sb_append_n(&e->pre, nc_sb_cstr(&args), args.len)
        nc_sb_append(&e->pre, ");\n")
        nc_em_indent(e, &e->pre)
        nc_sb_printf(&e->pre, "size_t %s_len = (%s < 0) ? 0 : ", t_n, t_n)
        nc_sb_printf(&e->pre, "((size_t)%s >= %s.len ? ", t_n, t_buf)
        nc_sb_printf(&e->pre, "(%s.len ? %s.len - 1 : 0) : (size_t)%s);\n",
                     t_buf, t_buf, t_n)
        if (is_wfmt) {
            nc_sb_printf(sb, "(nc_wstr){ %s.ptr, %s_len }", t_buf, t_n)
        } else {
            nc_sb_printf(sb, "(nc_str){ %s.ptr, %s_len, 0 }", t_buf, t_n)
        }
    } else if (is_w) {
        nc_sb_append(sb, "wprintf(L\"")
        nc_sb_append_n(sb, nc_sb_cstr(&fmt), fmt.len)
        nc_sb_append(sb, "\\n\"")
        nc_sb_append_n(sb, nc_sb_cstr(&args), args.len)
        nc_sb_append_c(sb, ')')
    } else if (is_err) {
        nc_sb_append(sb, "fprintf(stderr, \"")
        nc_sb_append_n(sb, nc_sb_cstr(&fmt), fmt.len)
        nc_sb_append(sb, "\\n\"")
        nc_sb_append_n(sb, nc_sb_cstr(&args), args.len)
        nc_sb_append_c(sb, ')')
    } else {
        nc_sb_append(sb, "printf(\"")
        nc_sb_append_n(sb, nc_sb_cstr(&fmt), fmt.len)
        nc_sb_append(sb, "\\n\"")
        nc_sb_append_n(sb, nc_sb_cstr(&args), args.len)
        nc_sb_append_c(sb, ')')
    }
    nc_sb_free(&fmt)
    nc_sb_free(&args)
}

void nc_em_embed_data(Emitter *e, StrBuf *sb, const AstExpr *ex) {
    StrBuf full
    nc_sb_init(&full)
    const char *cp = (e->cur_file_path != nil) ? e->cur_file_path : ""
    const char *slash = strrchr(cp, '/')
    if (slash != nil && ex->text[0] != '/') {
        nc_sb_append_n(&full, e->cur_file_path,
                       (usize)(slash - e->cur_file_path))
        nc_sb_printf(&full, "/%s", ex->text)
    } else {
        nc_sb_append(&full, ex->text)
    }
    usize flen = 0
    char *data = nc_plat_read_file(nc_sb_cstr(&full), &flen)
    if (data == nil) data = nc_plat_read_file(ex->text, &flen)
    nc_sb_free(&full)
    if (data == nil) {
        nc_diag_errorf(e->diag, ex->loc, "cannot embed file '%s'", ex->text)
        nc_sb_append(sb, "(nc_slice_c_u8){ NULL, 0 }")
        return
    }
    const char *arr_t = nc_em_tmp(e, "emb")
    nc_em_indent(e, &e->pre)
    nc_sb_printf(&e->pre, "static const uint8_t %s[%zu] = {",
                 arr_t, flen ? flen : 1)
    for (usize i = 0; i < flen; ++i) {
        if (i % 16 == 0) nc_sb_append(&e->pre, "\n")
        nc_sb_printf(&e->pre, "0x%02X,", (u8)data[i])
    }
    if (flen == 0) nc_sb_append(&e->pre, "0")
    nc_sb_append(&e->pre, "};\n")
    free(data)
    nc_sb_printf(sb, "(nc_slice_c_u8){ %s, %zu }", arr_t, flen)
}
