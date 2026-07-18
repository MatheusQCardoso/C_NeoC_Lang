#include "emit/emit.h"

#include <string.h>

void em_emit_test_runner(Emitter *e)
{
    StrBuf *o = &e->out;
    size_t tcount = 0u;

    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        e->cur_file_path = af->path;
        e->sema->cur_file_id = af->file_id;
        for (size_t di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di];
            if (d->kind != DK_TEST || !d->body) continue;
            em_line(e, d->loc);
            sb_printf(o, "static void __nc_test_%zu(void)\n", tcount);
            e->cur_fn = d;
            e->defer_top = NULL;
            em_stmt(e, d->body);
            sb_append_c(o, '\n');
            e->cur_fn = NULL;
            tcount++;
        }
    }

    sb_append(o,
        "typedef struct { const char *file; const char *name; "
        "void (*fn)(void); } __nc_test_entry;\n"
        "static const __nc_test_entry __nc_tests[] = {\n");
    size_t idx = 0u;
    for (size_t fi = 0; fi < e->unit->file_count; ++fi) {
        const AstFile *af = &e->unit->files[fi];
        for (size_t di = 0; di < af->decl_count; ++di) {
            AstDecl *d = af->decls[di];
            if (d->kind != DK_TEST || !d->body) continue;
            sb_printf(o, "    { \"%s\", \"%s\", __nc_test_%zu },\n",
                      af->path, d->text ? d->text : "unnamed", idx++);
        }
    }
    if (tcount == 0u) {
        sb_append(o, "    { NULL, NULL, NULL }\n");
    }
    sb_append(o, "};\n\n");

    sb_append(o,
        "static double __nc_now_sec(void) {\n"
        "#ifdef _WIN32\n"
        "    static LARGE_INTEGER fq; LARGE_INTEGER n;\n"
        "    if (fq.QuadPart == 0) QueryPerformanceFrequency(&fq);\n"
        "    QueryPerformanceCounter(&n);\n"
        "    return (double)n.QuadPart / (double)fq.QuadPart;\n"
        "#else\n"
        "    struct timespec ts;\n"
        "    clock_gettime(CLOCK_MONOTONIC, &ts);\n"
        "    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;\n"
        "#endif\n"
        "}\n\n");

    sb_append(o,
        "int main(int argc, char **argv) {\n"
        "    const char *filter = NULL;\n"
        "    int exact = 0;\n"
        "    for (int i = 1; i < argc; ++i) {\n"
        "        if (strcmp(argv[i], \"-f\") == 0 && i + 1 < argc)\n"
        "            filter = argv[++i];\n"
        "        else if (strcmp(argv[i], \"--exact\") == 0) exact = 1;\n"
        "    }\n");
    sb_printf(o,
        "    size_t total = %zu;\n", tcount);
    sb_append(o,
        "    size_t ran = 0, passed = 0, failed = 0;\n"
        "    double t_all0 = __nc_now_sec();\n"
        "    for (size_t i = 0; i < total; ++i) {\n"
        "        if (filter) {\n"
        "            int ok = exact ? "
        "(strcmp(__nc_tests[i].name, filter) == 0)\n"
        "                           : "
        "(strstr(__nc_tests[i].name, filter) != 0);\n"
        "            if (!ok) continue;\n"
        "        }\n"
        "        ran++;\n"
        "        double t0 = __nc_now_sec();\n"
        "#ifdef _WIN32\n"
        "        __nc_tests[i].fn();\n"
        "        double dt = __nc_now_sec() - t0;\n"
        "        passed++;\n"
        "        printf(\"[PASS] %s :: %s (%.6fs)\\n\",\n"
        "               __nc_tests[i].file, __nc_tests[i].name, dt);\n"
        "#else\n"
        "        fflush(stdout); fflush(stderr);\n"
        "        pid_t pid = fork();\n"
        "        int ok = 0;\n"
        "        if (pid == 0) { __nc_tests[i].fn(); _exit(0); }\n"
        "        int st = 0;\n"
        "        if (pid > 0 && waitpid(pid, &st, 0) > 0 &&\n"
        "            WIFEXITED(st) && WEXITSTATUS(st) == 0) ok = 1;\n"
        "        double dt = __nc_now_sec() - t0;\n"
        "        if (ok) {\n"
        "            passed++;\n"
        "            printf(\"[PASS] %s :: %s (%.6fs)\\n\",\n"
        "                   __nc_tests[i].file, __nc_tests[i].name, dt);\n"
        "        } else {\n"
        "            failed++;\n"
        "            printf(\"[FAIL] %s :: %s (%.6fs)\\n\",\n"
        "                   __nc_tests[i].file, __nc_tests[i].name, dt);\n"
        "        }\n"
        "#endif\n"
        "        fflush(stdout);\n"
        "    }\n"
        "    double total_dt = __nc_now_sec() - t_all0;\n"
        "    printf(\"Summary: %zu passed, %zu failed, %zu total "
        "(%.6fs)\\n\",\n"
        "           passed, failed, ran, total_dt);\n"
        "    return failed == 0 ? 0 : 1;\n"
        "}\n");
}
