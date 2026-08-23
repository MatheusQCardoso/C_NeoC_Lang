/* NeoC self-hosted test runner emitter */

include "emit_types"

void nc_em_emit_test_runner(Emitter *e) {
    StrBuf *o = &e->out
    usize tcount = 0

    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        e->cur_file_path = af->path
        e->sema->cur_file_id = af->file_id
        for (usize di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di]
            if (d->kind != .DK_TEST || d->body == nil) continue
            nc_em_line(e, d->loc)
            nc_sb_printf(o, "static void __nc_test_%zu(void)\n", tcount)
            e->cur_fn = d
            e->defer_top = nil
            nc_em_stmt(e, d->body)
            nc_sb_append_c(o, '\n')
            e->cur_fn = nil
            tcount++
        }
    }

    static const char *const HDR[3] = {
        "typedef struct { const char *file; const char *name;",
        "    void (*fn)(void); } __nc_test_entry;",
        "static const __nc_test_entry __nc_tests[] = {"
    }
    nc_em_lines(o, HDR, 3)
    usize idx = 0
    for (usize fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi]
        for (usize di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di]
            if (d->kind != .DK_TEST || d->body == nil) continue
            const char *dn = (d->text != nil) ? d->text : "unnamed"
            nc_sb_printf(o, "    { \"%s\", \"%s\", __nc_test_%zu },\n",
                         af->path, dn, idx++)
        }
    }
    if (tcount == 0) {
        nc_sb_append(o, "    { NULL, NULL, NULL }\n")
    }
    nc_sb_append(o, "};\n\n")

    static const char *const CLOCK_FN[13] = {
        "static double __nc_now_sec(void) {",
        "#ifdef _WIN32",
        "    static LARGE_INTEGER fq; LARGE_INTEGER n;",
        "    if (fq.QuadPart == 0) QueryPerformanceFrequency(&fq);",
        "    QueryPerformanceCounter(&n);",
        "    return (double)n.QuadPart / (double)fq.QuadPart;",
        "#else",
        "    struct timespec ts;",
        "    clock_gettime(CLOCK_MONOTONIC, &ts);",
        "    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;",
        "#endif",
        "}",
        ""
    }
    nc_em_lines(o, CLOCK_FN, 13)

    static const char *const MAIN_HEAD[8] = {
        "int main(int argc, char **argv) {",
        "    const char *filter = NULL;",
        "    int exact = 0;",
        "    for (int i = 1; i < argc; ++i) {",
        "        if (strcmp(argv[i], \"-f\") == 0 && i + 1 < argc)",
        "            filter = argv[++i];",
        "        else if (strcmp(argv[i], \"--exact\") == 0) exact = 1;",
        "    }"
    }
    nc_em_lines(o, MAIN_HEAD, 8)
    nc_sb_printf(o, "    size_t total = %zu;\n", tcount)
    static const char *const MAIN_BODY[46] = {
        "    size_t ran = 0, passed = 0, failed = 0;",
        "    double t_all0 = __nc_now_sec();",
        "    for (size_t i = 0; i < total; ++i) {",
        "        if (filter) {",
        "            int ok = exact ?",
        "                (strcmp(__nc_tests[i].name, filter) == 0) :",
        "                (strstr(__nc_tests[i].name, filter) != 0);",
        "            if (!ok) continue;",
        "        }",
        "        ran++;",
        "        double t0 = __nc_now_sec();",
        "#ifdef _WIN32",
        "        __nc_tests[i].fn();",
        "        double dt = __nc_now_sec() - t0;",
        "        passed++;",
        "        printf(\"[PASS] %s :: %s (%.6fs)\\n\",",
        "               __nc_tests[i].file, __nc_tests[i].name, dt);",
        "#else",
        "        fflush(stdout); fflush(stderr);",
        "        pid_t pid = fork();",
        "        int ok = 0;",
        "        if (pid == 0) { __nc_tests[i].fn(); _exit(0); }",
        "        int st = 0;",
        "        if (pid > 0 && waitpid(pid, &st, 0) > 0 &&",
        "            WIFEXITED(st) && WEXITSTATUS(st) == 0) ok = 1;",
        "        double dt = __nc_now_sec() - t0;",
        "        if (ok) {",
        "            passed++;",
        "            printf(\"[PASS] %s :: %s (%.6fs)\\n\",",
        "                   __nc_tests[i].file, __nc_tests[i].name, dt);",
        "        } else {",
        "            failed++;",
        "            printf(\"[FAIL] %s :: %s (%.6fs)\\n\",",
        "                   __nc_tests[i].file, __nc_tests[i].name, dt);",
        "        }",
        "#endif",
        "        fflush(stdout);",
        "    }",
        "    double total_dt = __nc_now_sec() - t_all0;",
        "    printf(\"Summary: %zu passed, %zu failed, %zu total (%.6fs)\\n\",",
        "           passed, failed, ran, total_dt);",
        "    return failed == 0 ? 0 : 1;",
        "}"
    }
    nc_em_lines(o, MAIN_BODY, 43)
}
