#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "arena.h"
#include "cli.h"
#include "diag.h"
#include "platform.h"
#include "str.h"

#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void test_arena(void)
{
    Arena a;
    arena_init(&a, 256u);

    void *p1 = arena_alloc(&a, 13u);
    void *p2 = arena_alloc(&a, 17u);
    assert(((uintptr_t)p1 % _Alignof(max_align_t)) == 0u);
    assert(((uintptr_t)p2 % _Alignof(max_align_t)) == 0u);

    unsigned char *z = (unsigned char *)arena_alloc_zero(&a, 1024u);
    for (size_t i = 0; i < 1024u; ++i) {
        assert(z[i] == 0u);
    }

    char *s = arena_strdup(&a, "neoc_test", 9u);
    assert(strcmp(s, "neoc_test") == 0);
    arena_free(&a);
}

static void test_str_and_intern(void)
{
    StrView v = sv_from_cstr("hello");
    assert(sv_eq_cstr(v, "hello"));
    assert(!sv_eq_cstr(v, "world"));
    assert(sv_hash64(v) == plat_hash64("hello", 5u));

    Arena a;
    arena_init(&a, 0u);
    InternTable t;
    intern_init(&t, &a);

    const char *first = intern_cstr(&t, "identifier_0");
    const char *ptrs[256];
    char buf[64];
    for (int i = 0; i < 256; ++i) {
        snprintf(buf, sizeof(buf), "identifier_%d", i);
        ptrs[i] = intern_cstr(&t, buf);
    }
    assert(first == ptrs[0]);
    for (int i = 0; i < 256; ++i) {
        snprintf(buf, sizeof(buf), "identifier_%d", i);
        assert(ptrs[i] == intern_cstr(&t, buf));
    }

    intern_free(&t);
    arena_free(&a);

    StrBuf sb;
    sb_init(&sb);
    sb_append(&sb, "Neo");
    sb_append_c(&sb, 'C');
    sb_printf(&sb, " %d", 11);
    assert(strcmp(sb_cstr(&sb), "NeoC 11") == 0);
    sb_clear(&sb);
    assert(strcmp(sb_cstr(&sb), "") == 0);
    /* Short (<64), medium (~200), and long (>512) sb_printf paths */
    sb_printf(&sb, "n=%d", 7);
    assert(sb.data == NULL);
    assert(strcmp(sb_cstr(&sb), "n=7") == 0);
    /* Shallow struct copy independence while inline */
    StrBuf saved = sb;
    sb_append(&sb, "_extra");
    assert(strcmp(sb_cstr(&saved), "n=7") == 0);
    assert(strcmp(sb_cstr(&sb), "n=7_extra") == 0);
    char *det_inline = sb_detach(&sb);
    assert(det_inline != NULL && strcmp(det_inline, "n=7_extra") == 0);
    free(det_inline);
    char med[210];
    memset(med, 'a', 200u);
    med[200] = '\0';
    sb_clear(&sb);
    sb_printf(&sb, "%s", med);
    assert(sb.data != NULL && sb.len == 200u);
    assert(strcmp(sb_cstr(&sb), med) == 0);
    char *det_heap = sb_detach(&sb);
    assert(det_heap != NULL && strlen(det_heap) == 200u);
    free(det_heap);
    char lng[610];
    memset(lng, 'b', 600u);
    lng[600] = '\0';
    sb_clear(&sb);
    sb_printf(&sb, "%s!", lng);
    assert(sb.len == 601u && sb.data[600] == '!');
    sb_free(&sb);
}

static void test_platform(void)
{
    StrBuf tmp;
    sb_init(&tmp);
    plat_temp_dir(&tmp);
    assert(tmp.len > 0u);
    sb_free(&tmp);

    const char *path = "tests/tmp/plat_roundtrip.txt";
    const char *payload = "line1\r\nline2\n";
    assert(plat_write_file(path, payload, strlen(payload)));
    assert(plat_file_exists(path));
    assert(!plat_is_dir(path));
    assert(plat_is_dir("tests/tmp"));

    size_t len = 0u;
    char *read = plat_read_file(path, &len);
    assert(read != NULL);
    assert(len == strlen(payload));
    assert(memcmp(read, payload, len) == 0);
    free(read);

    double t0 = plat_now_sec();
    double t1 = plat_now_sec();
    assert(t1 >= t0);

    const char *cmd_ok[] = { "true", NULL };
    const char *cmd_fail[] = { "false", NULL };
    assert(plat_run_cmd(cmd_ok) == 0);
    assert(plat_run_cmd(cmd_fail) != 0);
}

static void test_diag(void)
{
    FILE *fp = tmpfile();
    assert(fp != NULL);

    DiagEngine d;
    diag_init(&d, fp);
    d.use_color = false;

    const char *src = "i32 x = 1\r\nfoo .Red\r\n";
    uint32_t fid = diag_add_file(&d, "sample.nc", src, strlen(src));
    assert(d.files[fid].line_offsets == NULL);
    SourceLoc loc = { fid, 2u, 5u, 4u };
    diag_error_hint(&d, loc, "write Color.Red", "cannot infer type for .Red");
    assert(d.files[fid].line_offsets != NULL);

    assert(d.error_count == 1u);
    assert(d.warn_count == 0u);

    fflush(fp);
    fseek(fp, 0, SEEK_SET);
    char out[512];
    size_t n = fread(out, 1u, sizeof(out) - 1u, fp);
    out[n] = '\0';

    assert(strstr(out, "sample.nc:2:5: error: cannot infer type for .Red") != NULL);
    assert(strstr(out, "foo .Red") != NULL);
    assert(strstr(out, "    ^~~~") != NULL);
    assert(strstr(out, "hint: write Color.Red") != NULL);
    assert(strchr(out, '\r') == NULL);

    diag_free(&d);
    fclose(fp);
}

static void test_cli(void)
{
    CliOptions o;
    FILE *sink = tmpfile();
    assert(sink != NULL);

    char *a_run[] = { "neoc", "script.nc", "--flag", "42" };
    assert(cli_parse(4, a_run, &o, sink));
    assert(o.cmd == CLI_CMD_RUN);
    assert(strcmp(o.input_path, "script.nc") == 0);
    assert(o.extra_count == 2u);
    assert(strcmp(o.extra_args[0], "--flag") == 0);
    assert(strcmp(o.extra_args[1], "42") == 0);

    char *a_build[] = {
        "neoc", "build", "app.nc", "-o", "app",
        "-O2", "-DDEBUG=1", "-fno-bounds-check", "--cc", "clang"
    };
    assert(cli_parse(10, a_build, &o, sink));
    assert(o.cmd == CLI_CMD_BUILD);
    assert(strcmp(o.input_path, "app.nc") == 0);
    assert(strcmp(o.output_path, "app") == 0);
    assert(strcmp(o.cc_path, "clang") == 0);
    assert(o.no_bounds_check);
    assert(o.extra_count == 2u);

    char *a_gen[] = { "neoc", "gen", "main.nc", "--each", "-o", "out_dir" };
    assert(cli_parse(6, a_gen, &o, sink));
    assert(o.cmd == CLI_CMD_GEN);
    assert(o.gen_each);
    assert(strcmp(o.output_path, "out_dir") == 0);

    char *a_test[] = {
        "neoc", "test", "tests/", "-f", "parse", "--exact"
    };
    assert(cli_parse(6, a_test, &o, sink));
    assert(o.cmd == CLI_CMD_TEST);
    assert(strcmp(o.input_path, "tests/") == 0);
    assert(strcmp(o.test_filter, "parse") == 0);
    assert(o.test_exact);

    char *a_help[] = { "neoc", "help" };
    assert(cli_parse(2, a_help, &o, sink));
    assert(o.cmd == CLI_CMD_HELP);

    char *a_ver[] = { "neoc", "--version" };
    assert(cli_parse(2, a_ver, &o, sink));
    assert(o.cmd == CLI_CMD_VERSION);

    char *a_bad[] = { "neoc", "build" };
    assert(!cli_parse(2, a_bad, &o, sink));

    fclose(sink);
}

int main(void)
{
    test_arena();
    test_str_and_intern();
    test_platform();
    test_diag();
    test_cli();
    printf("test_foundation: all 5 suites passed\n");
    return 0;
}
