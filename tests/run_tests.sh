#!/bin/sh
set -eu

CC="${CC:-cc}"
NEOC="${NEOC:-./build/neoc}"
CFLAGS="-std=c11 -Wall -Wextra -Werror -O2 -Isrc_c"
mkdir -p build tests/tmp

if [ "${SKIP_C_UNIT:-0}" != "1" ]; then

# Compile and run foundation unit tests
$CC $CFLAGS \
    tests/unit/test_foundation.c \
    src_c/arena.c \
    src_c/str.c \
    src_c/platform.c \
    src_c/diag.c \
    src_c/cli.c \
    -o build/test_foundation

./build/test_foundation

# Compile and run lexer unit tests
$CC $CFLAGS \
    tests/unit/test_lexer.c \
    src_c/arena.c \
    src_c/str.c \
    src_c/diag.c \
    src_c/lexer/lex_core.c \
    src_c/lexer/lex_lit.c \
    -o build/test_lexer

./build/test_lexer

# Compile and run parser unit tests
$CC $CFLAGS \
    tests/unit/test_parser.c \
    src_c/arena.c \
    src_c/str.c \
    src_c/diag.c \
    src_c/lexer/lex_core.c \
    src_c/lexer/lex_lit.c \
    src_c/parser/parse_common.c \
    src_c/parser/parse_type.c \
    src_c/parser/parse_expr.c \
    src_c/parser/parse_expr_ext.c \
    src_c/parser/parse_stmt.c \
    src_c/parser/parse_decl.c \
    -o build/test_parser

./build/test_parser

# Compile and run sema/loader/std_map unit tests
$CC $CFLAGS \
    tests/unit/test_sema.c \
    src_c/arena.c \
    src_c/str.c \
    src_c/platform.c \
    src_c/diag.c \
    src_c/lexer/lex_core.c \
    src_c/lexer/lex_lit.c \
    src_c/parser/parse_common.c \
    src_c/parser/parse_type.c \
    src_c/parser/parse_expr.c \
    src_c/parser/parse_expr_ext.c \
    src_c/parser/parse_stmt.c \
    src_c/parser/parse_decl.c \
    src_c/std_map/std_map.c \
    src_c/loader/loader.c \
    src_c/loader/c_ingest.c \
    src_c/sema/sema.c \
    src_c/sema/sema_stmt.c \
    src_c/sema/sema_expr.c \
    src_c/sema/sema_call.c \
    src_c/sema/sema_gen.c \
    src_c/sema/sema_clone.c \
    src_c/sema/sema_prim.c \
    src_c/sema/sema_member.c \
    -o build/test_sema

./build/test_sema
    if [ "${ONLY_C_UNIT:-0}" = "1" ]; then exit 0; fi
fi

# CLI smoke tests
"$NEOC" help | grep -q "NeoC compiler (neoc)"
"$NEOC" --version | grep -q "^neoc 1\.4\.3$"
if "$NEOC" tests/tmp/does_not_exist.nc 2>/dev/null; then
    echo "FAIL: expected non-zero exit for missing file" >&2
    exit 1
fi

# Milestone 1 end-to-end tests: gen + header audit + run + build
"$NEOC" gen tests/m1/hello_interp.nc -o tests/tmp/hello_interp.c
grep -q "#include <stdio.h>" tests/tmp/hello_interp.c
if grep -qE "#include <(math|wchar|stdlib)\.h>" tests/tmp/hello_interp.c; then
    echo "FAIL: hello_interp.c included unused STD header" >&2
    exit 1
fi
"$NEOC" tests/m1/hello_interp.nc foo bar | grep -q "^answer=42, argc=3$"

"$NEOC" build tests/m1/core_features.nc -o tests/tmp/core_features
./tests/tmp/core_features | grep -q "^core_features: OK$"

# Phase 1.6: neoc test runner, filters, directory discovery, zero test code in gen
"$NEOC" test tests/m1/suite_test.nc > tests/tmp/suite.out
grep -q "\[PASS\].*embed loads png magic bytes" tests/tmp/suite.out
grep -q "Summary: 4 passed, 0 failed, 4 total" tests/tmp/suite.out

"$NEOC" test tests/m1/suite_test.nc -f "embed" > tests/tmp/filt.out
grep -q "Summary: 1 passed, 0 failed, 1 total" tests/tmp/filt.out

"$NEOC" test tests/m1/suite_test.nc -f "embed" --exact > tests/tmp/exact.out
grep -q "Summary: 0 passed, 0 failed, 0 total" tests/tmp/exact.out

"$NEOC" test tests/m1/ > tests/tmp/dir.out
grep -q "Summary: 4 passed, 0 failed, 4 total" tests/tmp/dir.out

"$NEOC" gen tests/m1/suite_test.nc -o tests/tmp/no_tests.c
if grep -q "__nc_test_" tests/tmp/no_tests.c; then
    echo "FAIL: neoc gen emitted test code" >&2
    exit 1
fi

# Failing test isolation: first fails, second still runs and passes
cat > tests/tmp/fail_test.nc <<'EOF'
test "failing case" {
    assert(0)
}
test "passing case" {
    assert(1)
}
EOF
if "$NEOC" test tests/tmp/fail_test.nc > tests/tmp/fail.out 2>&1; then
    echo "FAIL: expected non-zero exit for failing test suite" >&2
    exit 1
fi
grep -q "\[FAIL\].*failing case" tests/tmp/fail.out
grep -q "\[PASS\].*passing case" tests/tmp/fail.out
grep -q "Summary: 1 passed, 1 failed, 2 total" tests/tmp/fail.out

# Negative runtime trap: todo()
cat > tests/tmp/trap_todo.nc <<'EOF'
i32 main(void) {
    todo()
    return 0
}
EOF
if "$NEOC" tests/tmp/trap_todo.nc 2> tests/tmp/todo.err; then
    echo "FAIL: expected non-zero exit for todo()" >&2
    exit 1
fi
grep -q "trap_todo.nc:2: fatal: not yet implemented" tests/tmp/todo.err

# Negative runtime trap: unhandled ReturnType!
cat > tests/tmp/trap_err.nc <<'EOF'
enum DemoErr : Error { Boom }
i32! explode() {
    fail DemoErr.Boom
}
i32 main(void) {
    const i32 v = explode()
    return v
}
EOF
if "$NEOC" tests/tmp/trap_err.nc 2> tests/tmp/err.err; then
    echo "FAIL: expected non-zero exit for unhandled error" >&2
    exit 1
fi
grep -q "trap_err.nc:6: fatal: unhandled error DemoErr.Boom" tests/tmp/err.err

# Negative runtime trap: unmatched expression switch
cat > tests/tmp/trap_sw.nc <<'EOF'
i32 main(void) {
    const i32 x = 99
    const i32 y = switch (x) {
        1 => 10,
        2 => 20,
    }
    return y
}
EOF
if "$NEOC" tests/tmp/trap_sw.nc 2> tests/tmp/sw.err; then
    echo "FAIL: expected non-zero exit for unmatched switch" >&2
    exit 1
fi
grep -q "trap_sw.nc:3: fatal: unmatched switch expression" tests/tmp/sw.err

# Negative compile-time diagnostic via neoc build
cat > tests/tmp/bad_diag.nc <<'EOF'
i32 main(void) {
    const i32 x = 1
    const wstr s = L"hi ${x}"
    return 0
}
EOF
if "$NEOC" build tests/tmp/bad_diag.nc -o tests/tmp/bad_diag 2> tests/tmp/diag.err; then
    echo "FAIL: expected compile error for standalone wide interpolation" >&2
    exit 1
fi
grep -q "error:" tests/tmp/diag.err
grep -q "hint:" tests/tmp/diag.err

# Phase 2.1: lazy generics, comptime switch, typeof, nameof, typeinfo
"$NEOC" tests/m2/generics_comptime.nc | grep -q "^generics_comptime: OK$"
"$NEOC" gen tests/m2/generics_comptime.nc -o tests/tmp/gc.c
if grep -q "unused_generic" tests/tmp/gc.c; then
    echo "FAIL: unused generic recipe was emitted" >&2
    exit 1
fi

# Phase 2.2: tagged union, defaults/named args, variadics, map<K, V>
"$NEOC" tests/m2/m2_features.nc | grep -q "^m2_features: OK$"

# Negative test: strict map key type error at compile time
cat > tests/tmp/bad_map_key.nc <<'EOF'
i32 main(void) {
    map<str, i32> m = { "a": 1 }
    const i32 v = m[123]
    return v
}
EOF
if "$NEOC" build tests/tmp/bad_map_key.nc -o tests/tmp/bad_map_key 2> tests/tmp/mk.err; then
    echo "FAIL: expected compile error for wrong map key type" >&2
    exit 1
fi
grep -q "map key type mismatch" tests/tmp/mk.err

# Negative test: missing map key traps at runtime
cat > tests/tmp/miss_map_key.nc <<'EOF'
i32 main(void) {
    map<str, i32> m = { "a": 1 }
    const i32 v = m["missing"]
    return v
}
EOF
if "$NEOC" tests/tmp/miss_map_key.nc 2> tests/tmp/mm.err; then
    echo "FAIL: expected runtime trap for missing map key" >&2
    exit 1
fi
grep -q "miss_map_key.nc:3: fatal: map key not found" tests/tmp/mm.err

# Phase 2.3: external C header ingestion, lang completeness, neoc gen --each
"$NEOC" build tests/m2/ext_c_user.nc -o tests/tmp/ext_c_user tests/m2/ext_c_lib.c
./tests/tmp/ext_c_user | grep -q "^ext_c_user: OK$"

"$NEOC" tests/m2/lang_complete.nc | grep -q "^lang_complete: OK$"

"$NEOC" gen --each tests/m1/core_features.nc -o tests/tmp/each_out
test -f tests/tmp/each_out/neoc_shared.h
test -f tests/tmp/each_out/core_features.c
test -f tests/tmp/each_out/math_helper.c
$CC -std=c11 -fwrapv tests/tmp/each_out/*.c -o tests/tmp/each_bin
./tests/tmp/each_bin | grep -q "^core_features: OK$"

# Phase 3.1: pure-NeoC stdlib/neo and verbatim neoc_ideation.nc
"$NEOC" test stdlib/neo/ > tests/tmp/neo_std.out 2>&1
if grep -q "warning:" tests/tmp/neo_std.out; then
    echo "FAIL: stdlib/neo produced compiler warnings:" >&2
    cat tests/tmp/neo_std.out >&2
    exit 1
fi
grep -q "Summary: 30 passed, 0 failed, 30 total" tests/tmp/neo_std.out

# Phase 3.3: slice coercion, generic fn inference, and ternary str return
cat > tests/tmp/p050_check.nc << 'EOF'
struct Box { str s }
str Box.label(bool on) => on ? self.s : ""
U fold_arr<T, U>(const T[] xs, U init, fn<U, T>U f) {
    U acc = init
    for (T x in xs) acc = f(acc, x)
    return acc
}
i64 add_i64(i64 a, i32 b) => a + (i64)b
i32 main() {
    const i32[3] arr = { 10, 20, 30 }
    i32[2] mut_arr = { 5, 7 }
    i32[] mut_sl = mut_arr[0..<2]
    assert(fold_arr(arr, (i64)0, add_i64) == 60)
    assert(fold_arr(mut_sl, (i64)0, add_i64) == 12)
    Box b = Box{ .s = "" }
    b.s.push_str("ok")
    defer b.s.free()
    assert(b.label(true) == "ok")
    assert(b.label(false) == "")
    assert(b.s == "ok")
    println("p050: OK")
    return 0
}
EOF
"$NEOC" tests/tmp/p050_check.nc | grep -q "^p050: OK$"

# Phase 1.4.2: .Variant inference in generic calls (concrete, explicit, sibling)
cat > tests/tmp/p142_gen_enum.nc << 'EOF'
enum Operation {
    ADD, SUB, MLT, DIV
}

T operate<T>(T a, T b, Operation op) => switch (op) {
    .ADD => a + b
    .SUB => a - b
    .MLT => a * b
    .DIV => a / b
}

T id_op<T>(T v) => v
bool pair_eq<T>(T a, T b) => a == b

i32 main(void) {
    assert(operate(3, 5, .ADD) == 8)
    assert(operate(9, 4, .SUB) == 5)
    assert(operate(2.5, 4.0, .MLT) == 10.0)
    assert(operate(10, 2, .DIV) == 5)
    assert(id_op<Operation>(.SUB) == Operation.SUB)
    assert(pair_eq(Operation.ADD, .ADD))
    println("p142_gen_enum: ${operate(3, 5, .ADD)}")
    return 0
}
EOF
"$NEOC" tests/tmp/p142_gen_enum.nc | grep -q "^p142_gen_enum: 8$"

cat > tests/tmp/p142_bad_enum.nc << 'EOF'
enum Operation { ADD, SUB }
T id_op<T>(T v) => v
i32 main(void) {
    const Operation op = id_op(.ADD)
    return (i32)op
}
EOF
if "$NEOC" build tests/tmp/p142_bad_enum.nc -o tests/tmp/p142_bad 2> tests/tmp/p142_bad.err; then
    echo "FAIL: expected compile error for uninferred id_op(.ADD)" >&2
    exit 1
fi
grep -q "cannot infer type argument for 'id_op'" tests/tmp/p142_bad.err

"$NEOC" neoc_ideation.nc | grep -q "^NeoC result (64-bit): 1327$"

"$NEOC" test neoc_ideation.nc > tests/tmp/ideation_test.out
grep -q "\[PASS\] neoc_ideation.nc :: divmod basic" tests/tmp/ideation_test.out
grep -q "\[PASS\] neoc_ideation.nc :: parse_i64 valid and error" tests/tmp/ideation_test.out

# Phase 3.2: self-hosted NeoC compiler modules
"$NEOC" test src/ > tests/tmp/src_nc_test.out
grep -q "Summary: 13 passed, 0 failed, 13 total" tests/tmp/src_nc_test.out

# Phase 4.1: neoc doc generator (single file @tags + directory index)
"$NEOC" doc stdlib/neo/ -o tests/tmp/doc_out
test -f tests/tmp/doc_out/README.md
test -f tests/tmp/doc_out/json.md
test -f tests/tmp/doc_out/iter.md
grep -q "# \`json\`" tests/tmp/doc_out/json.md
grep -q "iter_map" tests/tmp/doc_out/iter.md

# Phase 4.2: neoc fmt (--check, in-place, .ncfmt, compile formatted output)
cat > tests/tmp/messy_fmt.nc << 'EOF'
i32 main(void){
i32 x=1+2;
println("fmt=${x}");
return 0;
}
EOF
if "$NEOC" fmt tests/tmp/messy_fmt.nc --check > /dev/null; then
    echo "FAIL: neoc fmt --check should fail on unformatted file" >&2
    exit 1
fi
"$NEOC" fmt tests/tmp/messy_fmt.nc
"$NEOC" fmt tests/tmp/messy_fmt.nc --check
"$NEOC" tests/tmp/messy_fmt.nc | grep -q "^fmt=3$"

# Phase 4.3: neoc lsp Tier 1 stdio E2E
lsp_send() {
    _len=$(printf '%s' "$1" | wc -c | tr -d ' ')
    printf 'Content-Length: %s\r\n\r\n%s' "$_len" "$1"
}
{
    lsp_send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
    lsp_send '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc","text":"struct Box {\n    i32 v\n}\n/// Doubles x.\n/// @param x input\ni32 dbl(i32 x){ return x+x }\ni32 main(void) { return dbl(3) }\n"}}}'
    lsp_send '{"jsonrpc":"2.0","id":2,"method":"textDocument/documentSymbol","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"}}}'
    lsp_send '{"jsonrpc":"2.0","id":3,"method":"textDocument/hover","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"position":{"line":6,"character":24}}}'
    lsp_send '{"jsonrpc":"2.0","id":4,"method":"textDocument/definition","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"position":{"line":6,"character":24}}}'
    lsp_send '{"jsonrpc":"2.0","id":5,"method":"textDocument/formatting","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"}}}'
    lsp_send '{"jsonrpc":"2.0","id":7,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"position":{"line":6,"character":25}}}'
    lsp_send '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"contentChanges":[{"text":"struct Box {\n    i32 v\n}\ni32 main(void) {\n    Box b = Box{ .v = 1 }\n    b.\n    return 0\n}\n"}]}}'
    lsp_send '{"jsonrpc":"2.0","id":8,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"position":{"line":5,"character":6}}}'
    lsp_send '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"contentChanges":[{"text":"include <neo::\n"}]}}'
    lsp_send '{"jsonrpc":"2.0","id":9,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"position":{"line":0,"character":14}}}'
    lsp_send '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"contentChanges":[{"text":"enum Operation {\n    ADD, SUB, MLT, DIV\n}\nT operate<T>(T a, T b, Operation op) => a\ni32 main(void) {\n    println(\"${operate(3, 5, .)}\")\n    return 0\n}\n"}]}}'
    lsp_send '{"jsonrpc":"2.0","id":10,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"position":{"line":5,"character":30}}}'
    lsp_send '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///tmp/e2e_lsp.nc"},"contentChanges":[{"text":"i32 main(void) { fail EmptyError }\n"}]}}'
    lsp_send '{"jsonrpc":"2.0","id":6,"method":"shutdown"}'
    lsp_send '{"jsonrpc":"2.0","method":"exit"}'
} | "$NEOC" lsp > tests/tmp/lsp_e2e.out
grep -q '"hoverProvider":true' tests/tmp/lsp_e2e.out
grep -q '"completionProvider":' tests/tmp/lsp_e2e.out
grep -q 'dbl(\${1:i32 x})\$0' tests/tmp/lsp_e2e.out
grep -q '"insertTextFormat":2' tests/tmp/lsp_e2e.out
grep -q '"label":"v"' tests/tmp/lsp_e2e.out
grep -q '"textEdit":{"range":{"start":{"line":0,"character":9},"end":{"line":0,"character":14}},"newText":"neo::list"}' tests/tmp/lsp_e2e.out
grep -q '"label":"ADD"' tests/tmp/lsp_e2e.out
grep -q '"label":"MLT"' tests/tmp/lsp_e2e.out
grep -q '"name":"Box"' tests/tmp/lsp_e2e.out
grep -q 'Doubles x.' tests/tmp/lsp_e2e.out
grep -q 'file:///tmp/e2e_lsp.nc' tests/tmp/lsp_e2e.out
grep -q '"line":5' tests/tmp/lsp_e2e.out
grep -q '"newText":' tests/tmp/lsp_e2e.out
grep -q 'publishDiagnostics' tests/tmp/lsp_e2e.out
grep -q 'only valid inside a T! function' tests/tmp/lsp_e2e.out

# Phase 3.2 extensive spec compliance, edge cases, CLI, and negative tests
"$NEOC" tests/m3/extensive_suite.nc | grep -q "^extensive_suite: OK$"
"$NEOC" test tests/m3/extensive_suite.nc > tests/tmp/ext_test.out
grep -q "Summary: 10 passed, 0 failed, 10 total" tests/tmp/ext_test.out
"$NEOC" gen tests/m3/extensive_suite.nc -o tests/tmp/ext.c
if grep -q "dead_generic" tests/tmp/ext.c; then
    echo "FAIL: unused generic recipe dead_generic was emitted" >&2
    exit 1
fi
"$NEOC" gen --each tests/m3/extensive_suite.nc -o tests/tmp/ext_each
$CC -std=c11 -fwrapv tests/tmp/ext_each/*.c -o tests/tmp/ext_each_bin
./tests/tmp/ext_each_bin | grep -q "^extensive_suite: OK$"

# CRLF + shebang script execution + minimal header audit for main(str[] args)
printf '#!/usr/bin/env neoc\r\ni32 main(const str[] args) {\r\n    println("crlf=${args.len}")\r\n    return 0\r\n}\r\n' > tests/tmp/shebang_crlf.nc
"$NEOC" tests/tmp/shebang_crlf.nc a b | grep -q "^crlf=3$"
"$NEOC" gen tests/tmp/shebang_crlf.nc -o tests/tmp/shebang_crlf.c
if grep -qE "#include <(stdbool|string)\.h>|nc_str_eq" tests/tmp/shebang_crlf.c; then
    echo "FAIL: main(str[] args) emitted unused stdbool/string/nc_str_eq" >&2
    exit 1
fi

# All 4 main signatures
cat > tests/tmp/m_void.nc <<'EOF'
i32 main(void) { return 0 }
EOF
"$NEOC" tests/tmp/m_void.nc
cat > tests/tmp/m_empty.nc <<'EOF'
i32 main() { return 0 }
EOF
"$NEOC" tests/tmp/m_empty.nc
cat > tests/tmp/m_cargs.nc <<'EOF'
i32 main(i32 argc, char **_) { return argc == 2 ? 0 : 1 }
EOF
"$NEOC" tests/tmp/m_cargs.nc one

# Strict on-demand STD header audit: zero headers for minimal C main, -lm auto
cat > tests/tmp/m_bare.nc <<'EOF'
int main(void) { return 0 }
EOF
"$NEOC" gen tests/tmp/m_bare.nc -o tests/tmp/m_bare.c
if grep -q "^#include <" tests/tmp/m_bare.c; then
    echo "FAIL: minimal program included unused STD headers" >&2
    exit 1
fi
cat > tests/tmp/m_math.nc <<'EOF'
i32 main(void) {
    const f64 v = sin(0.0)
    return v == 0.0 ? 0 : 1
}
EOF
"$NEOC" gen tests/tmp/m_math.nc -o tests/tmp/m_math.c
grep -q "^#include <math.h>" tests/tmp/m_math.c
"$NEOC" tests/tmp/m_math.nc

# Negative compile-time diagnostics: guard, .Variant, . vs ->, fail outside T!
cat > tests/tmp/bad_guard.nc <<'EOF'
i32 main(void) {
    i32 x = 0
    guard (x > 0) else { x = 1 }
    return x
}
EOF
if "$NEOC" build tests/tmp/bad_guard.nc -o tests/tmp/bg 2> tests/tmp/bg.err; then
    echo "FAIL: expected compile error for non-exiting guard" >&2
    exit 1
fi
grep -q "'guard' else block must exit enclosing scope" tests/tmp/bg.err

cat > tests/tmp/bad_enum.nc <<'EOF'
enum E : u8 { A, B }
i32 main(void) {
    const i32 x = .A
    return x
}
EOF
if "$NEOC" build tests/tmp/bad_enum.nc -o tests/tmp/be 2> tests/tmp/be.err; then
    echo "FAIL: expected compile error for uninferred .A" >&2
    exit 1
fi
grep -q "cannot infer enum type" tests/tmp/be.err

cat > tests/tmp/bad_dot.nc <<'EOF'
struct S { i32 x }
i32 main(void) {
    S s = S{ .x = 1 }
    S *p = &s
    return p.x
}
EOF
if "$NEOC" build tests/tmp/bad_dot.nc -o tests/tmp/bd 2> tests/tmp/bd.err; then
    echo "FAIL: expected compile error for '.' on pointer" >&2
    exit 1
fi
grep -q "cannot use '.' on pointer expression" tests/tmp/bd.err

cat > tests/tmp/bad_arrow.nc <<'EOF'
struct S { i32 x }
i32 main(void) {
    S s = S{ .x = 1 }
    return s->x
}
EOF
if "$NEOC" build tests/tmp/bad_arrow.nc -o tests/tmp/ba 2> tests/tmp/ba.err; then
    echo "FAIL: expected compile error for '->' on value" >&2
    exit 1
fi
grep -q "cannot use '->' on non-pointer expression" tests/tmp/ba.err

cat > tests/tmp/bad_fail.nc <<'EOF'
i32 main(void) {
    fail EmptyError
}
EOF
if "$NEOC" build tests/tmp/bad_fail.nc -o tests/tmp/bf 2> tests/tmp/bf.err; then
    echo "FAIL: expected compile error for fail outside T!" >&2
    exit 1
fi
grep -q "'fail' is only valid inside a T! function" tests/tmp/bf.err

# Slice bounds-check runtime trap & -fno-bounds-check flag
cat > tests/tmp/oob.nc <<'EOF'
i32 main(void) {
    i32[3] a = { 1, 2, 3 }
    i32[] s = a[0..<3]
    return s[5]
}
EOF
if "$NEOC" tests/tmp/oob.nc 2> tests/tmp/oob.err; then
    echo "FAIL: expected runtime trap for out-of-bounds slice index" >&2
    exit 1
fi
grep -q "fatal: index out of bounds" tests/tmp/oob.err
"$NEOC" gen -fno-bounds-check tests/tmp/oob.nc -o tests/tmp/oob_nobc.c
grep -q "#define NEOC_NO_BOUNDS_CHECK" tests/tmp/oob_nobc.c

# Phase 3.2 (0.15.0): '_' discard placeholder & error-less catch { ... }
"$NEOC" build tests/m3/discard_catch.nc -o tests/tmp/discard_catch -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/discard_catch | grep -q "^discard_catch: OK$"

cat > tests/tmp/bad_discard_read.nc <<'EOF'
i32 main(void) {
    i32 _ = 1
    i32 x = _ + 1
    return x
}
EOF
if "$NEOC" build tests/tmp/bad_discard_read.nc -o tests/tmp/bdr 2> tests/tmp/bdr.err; then
    echo "FAIL: expected compile error when reading '_'" >&2
    exit 1
fi
grep -q "'_' is a discard placeholder and cannot be read" tests/tmp/bdr.err
grep -q "hint:" tests/tmp/bdr.err

cat > tests/tmp/trap_discard_err.nc <<'EOF'
enum DemoErr : Error { Boom }
i32! explode() {
    fail DemoErr.Boom
}
i32 main(void) {
    _ = explode()
    return 0
}
EOF
if "$NEOC" tests/tmp/trap_discard_err.nc 2> tests/tmp/tde.err; then
    echo "FAIL: expected runtime trap for unhandled '_ = explode()'" >&2
    exit 1
fi
grep -q "fatal: unhandled error DemoErr.Boom" tests/tmp/tde.err

# Phase 3.3 (0.17.0): duplicate switch pattern & default rejection
cat > tests/tmp/bad_sw_tu_dup.nc <<'EOF'
tagged union Event {
    Quit,
    Move(i32),
}
i32 main(void) {
    Event ev = Event.Move(10)
    const i32 code = switch (ev) {
        .Quit => -1,
        .Move(i32 dx) => dx,
        .Move(i32 _) => 0,
    }
    return code
}
EOF
if "$NEOC" build tests/tmp/bad_sw_tu_dup.nc -o tests/tmp/bstd 2> tests/tmp/bstd.err; then
    echo "FAIL: expected compile error for duplicate tagged union arm" >&2
    exit 1
fi
grep -q "duplicate pattern in switch" tests/tmp/bstd.err

cat > tests/tmp/bad_sw_lit_def.nc <<'EOF'
i32 main(void) {
    i32 x = 1
    switch (x) {
        1 | 2 => {}
        2 => {}
        default => {}
        default => {}
    }
    return 0
}
EOF
if "$NEOC" build tests/tmp/bad_sw_lit_def.nc -o tests/tmp/bsld 2> tests/tmp/bsld.err; then
    echo "FAIL: expected compile error for duplicate pattern/default" >&2
    exit 1
fi
grep -q "duplicate pattern in switch" tests/tmp/bsld.err
grep -q "duplicate 'default' arm in switch" tests/tmp/bsld.err

cat > tests/tmp/bad_sw_unguarded.nc <<'EOF'
tagged union Event {
    Quit,
    Move(i32),
}
i32 main(void) {
    Event ev = Event.Move(5)
    const i32 code = switch (ev) {
        .Quit => -1,
        .Move(i32 dx) => dx,
        .Move(i32 x) if x > 0 => x,
    }
    return code
}
EOF
if "$NEOC" build tests/tmp/bad_sw_unguarded.nc -o tests/tmp/bsug 2> tests/tmp/bsug.err; then
    echo "FAIL: expected compile error for arm after unguarded pattern" >&2
    exit 1
fi
grep -q "duplicate pattern in switch" tests/tmp/bsug.err

# Phase 3.4 (0.18.0): enum Name : Error replaces 'error' keyword
cat > tests/tmp/error_ident_ok.nc <<'EOF'
enum IoErr : Error { Closed }
i32! check_err(i32 error) {
    if (error == 1) goto error
    if (error == 2) fail IoErr.Closed
    return error
error:
    return -1
}
i32 main(void) {
    const i32 error = check_err(1) catch -9
    assert(error == -1)
    assert((check_err(2) catch -9) == -9)
    assert((check_err(7) catch -9) == 7)
    return 0
}
EOF
"$NEOC" tests/tmp/error_ident_ok.nc

cat > tests/tmp/bad_err_val.nc <<'EOF'
enum BadErr : Error { A = 1 }
i32 main(void) { return 0 }
EOF
if "$NEOC" build tests/tmp/bad_err_val.nc -o tests/tmp/bev 2> tests/tmp/bev.err; then
    echo "FAIL: expected compile error for explicit value on error enum" >&2
    exit 1
fi
grep -q "cannot have an explicit value" tests/tmp/bev.err

cat > tests/tmp/bad_old_err_kw.nc <<'EOF'
error OldErr { A }
i32 main(void) { return 0 }
EOF
if "$NEOC" build tests/tmp/bad_old_err_kw.nc -o tests/tmp/boec 2> tests/tmp/boec.err; then
    echo "FAIL: expected compile error for removed 'error' keyword" >&2
    exit 1
fi

# Phase 3.5 (0.19.0): read-only user-defined methods on NeoC primitives
"$NEOC" build tests/m3/prim_methods.nc -o tests/tmp/prim_methods -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/prim_methods | grep -q "^prim_methods: OK$"

cat > tests/tmp/bad_pm_mut.nc <<'EOF'
void i32.inc() {
    self += 1
}
i32 main(void) { return 0 }
EOF
if "$NEOC" build tests/tmp/bad_pm_mut.nc -o tests/tmp/bpm 2> tests/tmp/bpm.err; then
    echo "FAIL: expected compile error for mutating primitive self" >&2
    exit 1
fi
grep -q "cannot mutate 'self'" tests/tmp/bpm.err

cat > tests/tmp/bad_pm_override.nc <<'EOF'
usize str.len() => 0
i32 main(void) { return 0 }
EOF
if "$NEOC" build tests/tmp/bad_pm_override.nc -o tests/tmp/bpo 2> tests/tmp/bpo.err; then
    echo "FAIL: expected compile error for overriding built-in str.len" >&2
    exit 1
fi
grep -q "cannot override built-in" tests/tmp/bpo.err

cat > tests/tmp/bad_pm_static.nc <<'EOF'
bool i32.is_even() => self % 2 == 0
i32 main(void) {
    return i32.is_even(4) ? 0 : 1
}
EOF
if "$NEOC" build tests/tmp/bad_pm_static.nc -o tests/tmp/bps 2> tests/tmp/bps.err; then
    echo "FAIL: expected compile error for static primitive method call" >&2
    exit 1
fi
grep -q "static Type.method() is disallowed" tests/tmp/bps.err

cat > tests/tmp/bad_pm_c_decl.nc <<'EOF'
bool int.foo() => true
i32 main(void) { return 0 }
EOF
if "$NEOC" build tests/tmp/bad_pm_c_decl.nc -o tests/tmp/bpc 2> tests/tmp/bpc.err; then
    echo "FAIL: expected compile error for method on classic C type int" >&2
    exit 1
fi

cat > tests/tmp/bad_pm_c_call.nc <<'EOF'
bool i32.is_even() => self % 2 == 0
i32 main(void) {
    int x = 4
    return x.is_even() ? 0 : 1
}
EOF
if "$NEOC" build tests/tmp/bad_pm_c_call.nc -o tests/tmp/bpcc 2> tests/tmp/bpcc.err; then
    echo "FAIL: expected compile error calling i32 method on C int" >&2
    exit 1
fi
grep -q "only supported on NeoC primitive types" tests/tmp/bpcc.err

# Phase 3.6 (0.21.0): unified owned/borrowed str & standalone interpolation
"$NEOC" build tests/m3/owned_string.nc -o tests/tmp/owned_string -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/owned_string | grep -q "^owned_string: OK$"

cat > tests/tmp/bad_const_str_mut.nc <<'EOF'
i32 main(void) {
    const str s = "hello"
    s.push_str("!")
    return 0
}
EOF
if "$NEOC" build tests/tmp/bad_const_str_mut.nc -o tests/tmp/bcsm 2> tests/tmp/bcsm.err; then
    echo "FAIL: expected compile error mutating const str" >&2
    exit 1
fi
grep -q "cannot call mutating method 'push_str' on 'const str'" tests/tmp/bcsm.err
grep -q "hint:" tests/tmp/bcsm.err

cat > tests/tmp/bad_interp_wide.nc <<'EOF'
i32 main(void) {
    i32 x = 1
    const wstr w = L"x=${x}"
    return (i32)w.len
}
EOF
if "$NEOC" build tests/tmp/bad_interp_wide.nc -o tests/tmp/biw 2> tests/tmp/biw.err; then
    echo "FAIL: expected compile error for standalone wide interp" >&2
    exit 1
fi
grep -q "standalone wide interpolated strings are disallowed" tests/tmp/biw.err

if grep -q "nc_str_free\|nc_str_fmt\|<stdarg.h>" tests/tmp/m_bare.c; then
    echo "FAIL: minimal program emitted unused owned-str runtime" >&2
    exit 1
fi

# Phase 3.7 (0.22.0): str switch, str/wstr slicing, bounds, +=, loop temps
cat > tests/tmp/p37_str_ops.nc <<'EOF'
struct Pair { str a; str b }
const str Pair.join() => "${self.a}-${self.b}"

static i32 classify(const str cmd) => switch (cmd) {
    "build" => 1,
    "run" | "test" => 2,
    default => 0,
}

i32 main(void) {
    assert(classify("build") == 1)
    assert(classify("run") == 2)
    assert(classify("test") == 2)
    assert(classify("other") == 0)

    i32 hit = 0
    Pair p = { "hi", "there" }
    switch (p.join()) {
        "nope" => { hit = -1 }
        "hi-there" => { hit = 42 }
        default => { hit = -2 }
    }
    assert(hit == 42)

    const wstr ws = L"abcdef"
    assert(ws[1..<4] == L"bcd")
    assert(ws[0...2] == L"abc")

    const str s = "hello world"
    assert(s[0..<5] == "hello")
    assert(s[6...10] == "world")
    assert(p.join()[0..<2] == "hi")

    str buf = "a"
    buf += "b"
    buf += p.join()
    assert(buf == "abhi-there")

    i32 loops = 0
    while (p.join() == "hi-there" && loops < 3) {
        p.a = "x"
        loops += 1
    }
    assert(loops == 1)

    p.a = "hi"
    usize bsum = 0
    for (u8 ch in p.join()) {
        bsum += ch as usize
    }
    assert(bsum > 0)

    i32[4] arr = { 10, 20, 30, 40 }
    const i32[] sub = arr[1..<3]
    assert(sub.len == 2 && sub[0] == 20 && sub[1] == 30)

    println("p37_str_ops: OK")
    return 0
}
EOF
"$NEOC" build tests/tmp/p37_str_ops.nc -o tests/tmp/p37_str_ops -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p37_str_ops | grep -q "^p37_str_ops: OK$"

cat > tests/tmp/trap_slice_oob.nc <<'EOF'
i32 main(void) {
    const str s = "abc"
    const str bad = s[0..<5]
    return (i32)bad.len
}
EOF
if "$NEOC" tests/tmp/trap_slice_oob.nc 2> tests/tmp/tso.err; then
    echo "FAIL: expected runtime trap for slice out of bounds" >&2
    exit 1
fi
grep -q "slice bounds out of range" tests/tmp/tso.err

cat > tests/tmp/trap_slice_rev.nc <<'EOF'
i32 main(void) {
    const str s = "abcd"
    const str bad = s[3..<1]
    return (i32)bad.len
}
EOF
if "$NEOC" tests/tmp/trap_slice_rev.nc 2> tests/tmp/tsr.err; then
    echo "FAIL: expected runtime trap for reversed slice bounds" >&2
    exit 1
fi
grep -q "slice bounds out of range" tests/tmp/tsr.err

cat > tests/tmp/bad_const_pluseq.nc <<'EOF'
i32 main(void) {
    const str s = "abc"
    s += "def"
    return 0
}
EOF
if "$NEOC" build tests/tmp/bad_const_pluseq.nc -o tests/tmp/bcpe 2> tests/tmp/bcpe.err; then
    echo "FAIL: expected compile error for const str +=" >&2
    exit 1
fi
grep -q "cannot append with '+=' to 'const str'" tests/tmp/bcpe.err

# Phase 3.8 (0.23.0): full-width wrap/sat ops, const diag, multi-field unions
cat > tests/tmp/p38_features.nc <<'EOF'
tagged union Event {
    Quit,
    Move(i32 x, i32 y),
    Rgb(u8, u8, u8),
}

i32 main(void) {
    /* Wrapping & saturating across widths */
    const u8 wu = 250u8 +% 10u8
    assert(wu == 4u8)
    const u8 su = 250u8 +| 10u8
    assert(su == 255u8)
    const u8 sub_u = 3u8 -| 10u8
    assert(sub_u == 0u8)
    const i8 si = 120i8 +| 20i8
    assert(si == 127i8)
    const i8 si_lo = (-120i8) -| 20i8
    assert(si_lo == (-127i8) - 1i8)
    const u64 sat64 = 18000000000000000000u64 +| 18000000000000000000u64
    assert(sat64 == 18446744073709551615u64)

    /* Multi-field tagged unions */
    Event ev = Event.Move(10, 25)
    const i32 msum = switch (ev) {
        .Quit => -1,
        .Move(i32 dx, i32 dy) if dx > 5 => dx + dy,
        .Move(i32 _, i32 _) => 0,
        .Rgb(u8 _, u8 _, u8 _) => 1,
    }
    assert(msum == 35)

    Event col = Event.Rgb(1, 2, 3)
    const i32 csum = switch (col) {
        .Quit => 0,
        .Move(i32 _, i32 _) => 0,
        .Rgb(u8 r, u8 g, u8 b) => (r + g + b) as i32,
    }
    assert(csum == 6)

    println("p38_features: OK")
    return 0
}
EOF
"$NEOC" build tests/tmp/p38_features.nc -o tests/tmp/p38_features -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p38_features | grep -q "^p38_features: OK$"

cat > tests/tmp/bad_const_mut.nc <<'EOF'
i32 main(void) {
    const i32 x = 5
    x = 6
    return x
}
EOF
if "$NEOC" build tests/tmp/bad_const_mut.nc -o tests/tmp/bcm 2> tests/tmp/bcm.err; then
    echo "FAIL: expected compile error mutating const var" >&2
    exit 1
fi
grep -q "cannot mutate 'const' value 'x'" tests/tmp/bcm.err
grep -q "hint:" tests/tmp/bcm.err

cat > tests/tmp/bad_const_ptr.nc <<'EOF'
struct P { i32 x }
void f(const P *p) {
    p->x = 1
}
i32 main(void) { return 0 }
EOF
if "$NEOC" build tests/tmp/bad_const_ptr.nc -o tests/tmp/bcp 2> tests/tmp/bcp.err; then
    echo "FAIL: expected compile error mutating through const ptr" >&2
    exit 1
fi
grep -q "cannot mutate field through pointer to 'const'" tests/tmp/bcp.err

# Phase 3.9 (0.24.0): owned-str maps, tombstone rehash, O(N log N) sort_by
cat > tests/tmp/p39_features.nc <<'EOF'
bool desc_i32(i32 a, i32 b) => a > b
bool asc_i32(i32 a, i32 b) => a < b

i32 main(void) {
    /* Owned-str keys and values in map<str, str> */
    map<str, str> sm = { "${1}": "val_${1}" }
    for (i32 i = 2; i <= 24; ++i) {
        sm["${i}"] = "val_${i}"
    }
    sm["${1}"] = "updated_${1}"
    assert(sm.has("1"))
    assert(sm["1"] == "updated_1")
    assert(sm["${24}"] == "val_24")
    const str *gp = sm.get("${10}")
    assert(gp != nil && *gp == "val_10")

    map<str, str> sm_copy = sm
    assert(sm.remove("${1}"))
    assert(!sm.has("1"))
    assert(sm_copy["1"] == "updated_1")
    str pulled = sm["24"]
    assert(sm.remove("24"))
    assert(pulled == "val_24")

    /* Tombstone churn on map<i32, i32> */
    map<i32, i32> churn = {}
    for (i32 i = 0; i < 500; ++i) {
        churn[i] = i * 3
        if (i > 0) churn.remove(i - 1)
    }
    assert(churn.len == 1)
    assert(churn[499] == 1497)

    /* O(N log N) sort_by on 1024-element array */
    i32[1024] arr = {}
    for (i32 i = 0; i < 1024; ++i) {
        arr[i] = i
    }
    arr.sort_by(desc_i32)
    assert(arr[0] == 1023)
    assert(arr[1023] == 0)
    for (i32 i = 1; i < 1024; ++i) {
        assert(arr[i - 1] > arr[i])
    }
    arr.sort_by(asc_i32)
    assert(arr[0] == 0)
    assert(arr[1023] == 1023)

    println("p39_features: OK")
    return 0
}
EOF
"$NEOC" build tests/tmp/p39_features.nc -o tests/tmp/p39_features -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p39_features > tests/tmp/p39.out
grep -q "^p39_features: OK$" tests/tmp/p39.out

# Phase 3.10 (0.25.0): native C switch, nc_str_fmt fast path, NC_UNLIKELY
cat > tests/tmp/p310_codegen.nc <<'EOF'
tagged union Cmd {
    Stop,
    Add(i32 v),
}

i32 run_cmd(Cmd c) {
    return switch (c) {
        .Stop => 0,
        .Add(i32 v) => v + 1,
    }
}

i32 main(void) {
    i32[4] a = { 10, 20, 30, 40 }
    i32[] sl = a[0..<4]
    i32 x = 2
    const i32 r = switch (x) {
        1 => 10,
        2 | 3 => sl[2],
        default => 0,
    }
    str label = "val=${r}"
    assert(r == 30)
    assert(run_cmd(Cmd.Add(41)) == 42)
    assert(label == "val=30")
    println("${label}")
    return 0
}
EOF
"$NEOC" gen tests/tmp/p310_codegen.nc -o tests/tmp/p310_codegen.c
grep -q "switch (" tests/tmp/p310_codegen.c
grep -q "NC_UNLIKELY" tests/tmp/p310_codegen.c
grep -q "char tmp\[256\]" tests/tmp/p310_codegen.c
"$NEOC" build tests/tmp/p310_codegen.nc -o tests/tmp/p310_codegen -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p310_codegen > tests/tmp/p310.out
grep -q "^val=30$" tests/tmp/p310.out

# Verify break inside switch arm inside loop breaks the loop (not the switch)
cat > tests/tmp/p310_break.nc <<'EOF'
i32 main(void) {
    i32 count = 0
    for (i32 i = 0; i < 10; ++i) {
        switch (i) {
            3 => break
            default => count += 1
        }
    }
    assert(count == 3)
    println("p310_break: OK")
    return 0
}
EOF
"$NEOC" build tests/tmp/p310_break.nc -o tests/tmp/p310_break -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p310_break > tests/tmp/p310b.out
grep -q "^p310_break: OK$" tests/tmp/p310b.out

# Phase 3.11 (0.31.0): NC_COLD_NORETURN, SplitMix64, put_mv, nc_str_concat
cat > tests/tmp/p311_cat.nc <<'EOF'
str mk_a() => "foo_${""}"
str mk_b() => "bar"
i32 main(void) {
    str a = "hello"
    str b = "world"
    str c = "${a} ${b}"
    str d = "${mk_a()}-${mk_b()}"
    assert(c == "hello world")
    assert(d == "foo_-bar")
    println("${c} ${d}")
    return 0
}
EOF
"$NEOC" gen tests/tmp/p311_cat.nc -o tests/tmp/p311_cat.c
grep -q "nc_str_concat" tests/tmp/p311_cat.c
grep -q "NC_COLD_NORETURN" tests/tmp/p311_cat.c
if grep -q "#include <stdarg.h>" tests/tmp/p311_cat.c; then
    echo "FAIL: pure-str interp should not include <stdarg.h>" >&2
    exit 1
fi
"$NEOC" build tests/tmp/p311_cat.nc -o tests/tmp/p311_cat -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p311_cat > tests/tmp/p311c.out
grep -q "^hello world foo_-bar$" tests/tmp/p311c.out

cat > tests/tmp/p311_map.nc <<'EOF'
i32 main(void) {
    map<i32, i32> mi = {}
    for (i32 i = 0; i < 64; ++i) mi[i] = i * 2
    assert(mi[33] == 66)
    map<str, str> sm = { "${1}": "v1_${1}" }
    sm["${1}"] = "v2_${1}"
    sm["${2}"] = "v1_${2}"
    assert(sm["1"] == "v2_1")
    assert(sm["2"] == "v1_2")
    println("p311_map: OK")
    return 0
}
EOF
"$NEOC" gen tests/tmp/p311_map.nc -o tests/tmp/p311_map.c
grep -q "11400714819323198485ULL" tests/tmp/p311_map.c
grep -q "put_mv" tests/tmp/p311_map.c
"$NEOC" build tests/tmp/p311_map.nc -o tests/tmp/p311_map -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p311_map > tests/tmp/p311m.out
grep -q "^p311_map: OK$" tests/tmp/p311m.out

# Phase 3.12 (0.32.0): fat SBO, empty fast exits, single-alloc grow
cat > tests/tmp/p312_map.nc <<'EOF'
i32 main(void) {
    map<str, str> sm = {}
    assert(!sm.has("missing"))
    assert(sm.get("missing") == nil)
    assert(!sm.remove("missing"))
    assert(sizeof(map<str, str>) < 300)
    for (i32 i = 0; i < 120; ++i) {
        sm["${i}"] = "v_${i}"
    }
    for (i32 i = 0; i < 80; ++i) {
        assert(sm.remove("${i}"))
    }
    assert(sm.len == 40)
    assert(sm["119"] == "v_119")
    sm.free()
    sm.free()
    assert(sm.len == 0)
    println("p312_map: OK")
    return 0
}
EOF
"$NEOC" build tests/tmp/p312_map.nc -o tests/tmp/p312_map -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p312_map > tests/tmp/p312.out
grep -q "^p312_map: OK$" tests/tmp/p312.out

# Phase 3.13 (0.33.0): direct returns, single-copy str lits, short #line
cat > tests/tmp/p313_lean.nc <<'EOF'
i32 simple_add(i32 a, i32 b) => a + b
i32 g_flag = 0
i32 deferred_ret(i32 x) {
    defer g_flag = 99
    return x + 1
}
i32 main(void) {
    const str h = "hello"
    const str e = "a\nb"
    assert(h.len == 5)
    assert(e.len == 3)
    assert(simple_add(2, 3) == 5)
    assert(deferred_ret(41) == 42)
    assert(g_flag == 99)
    println("p313_lean: OK")
    return 0
}
EOF
"$NEOC" gen tests/tmp/p313_lean.nc -o tests/tmp/p313_lean.c
grep -q "return (a + b);" tests/tmp/p313_lean.c
grep -q "__nc_ret_" tests/tmp/p313_lean.c
grep -q '"hello", 5, 0' tests/tmp/p313_lean.c
if grep -q 'sizeof("hello")' tests/tmp/p313_lean.c; then
    echo "FAIL: plain string literal duplicated inside sizeof()" >&2
    exit 1
fi
grep -qE '^#line [0-9]+$' tests/tmp/p313_lean.c
"$NEOC" build tests/tmp/p313_lean.nc -o tests/tmp/p313_lean -Wall -Wextra -Wno-unused-function -Werror
./tests/tmp/p313_lean > tests/tmp/p313.out
grep -q "^p313_lean: OK$" tests/tmp/p313.out

# Phase 0.42.0: C11 string concat, char[] init, C varargs safety
cat > tests/tmp/p042_interop.nc <<'EOF'
#include <stdarg.h>

static void fmt_va(char *dst, usize cap, const char *fmt, ...) {
    va_list ap
    va_start(ap, fmt)
    vsnprintf(dst, cap, fmt, ap)
    va_end(ap)
}

i32 main(void) {
    const str a = "hello " "world"
    const str b = (
        "multi-"
        "line"
    )
    const str r = r"a\n" r"b"
    const wstr w = L"ab" L"cd"
    assert(a == "hello world")
    assert(b == "multi-line")
    assert(r.len == 4)
    assert(w.len == 4)

    static const char sb[6] = "hello"
    const char ab[] = "hi"
    wchar_t wb[3] = L"ok"
    assert(strcmp(sb, "hello") == 0)
    assert(strcmp(ab, "hi") == 0)
    assert(wcscmp(wb, L"ok") == 0)

    char out[32]
    fmt_va(out, sizeof(out), "%s", (1 == 1) ? "yes" : "no")
    assert(strcmp(out, "yes") == 0)
    println("p042_interop: OK")
    return 0
}
EOF
"$NEOC" tests/tmp/p042_interop.nc | grep -q "^p042_interop: OK$"

cat > tests/tmp/p042_bad_va.nc <<'EOF'
i32 main(void) {
    str s = "oops"
    printf("%s\n", s)
    return 0
}
EOF
if "$NEOC" gen tests/tmp/p042_bad_va.nc -o tests/tmp/p042_bad_va.c 2>tests/tmp/p042_bad_va.err; then
    echo "FAIL: expected error passing str to printf" >&2
    exit 1
fi
grep -q "cannot pass 'str' directly to C variadic function" tests/tmp/p042_bad_va.err

# Phase 0.43.0: native va_arg, global neo:: resolution from /tmp, bounded recovery
cat > tests/tmp/p043_va.nc <<'EOF'
#include <stdarg.h>

static const char *pick_va(i32 tag, ...) {
    va_list ap
    va_start(ap, tag)
    const char *s = va_arg(ap, const char *)
    va_end(ap)
    return s
}

i32 main(void) {
    assert(strcmp(pick_va(1, "va_ok"), "va_ok") == 0)
    println("p043_va: OK")
    return 0
}
EOF
"$NEOC" tests/tmp/p043_va.nc | grep -q "^p043_va: OK$"

REPO_DIR="$(pwd)"
NEOC_ABS="$NEOC"
case "$NEOC_ABS" in
    /*) ;;
    *) NEOC_ABS="$REPO_DIR/$NEOC_ABS" ;;
esac
cat > /tmp/nc_global_neo_test.nc <<'EOF'
include <neo::time>
i32 main(void) {
    const i64 t = time_now_unix()
    assert(t > 0)
    println("global_neo: OK")
    return 0
}
EOF
(cd /tmp && "$NEOC_ABS" /tmp/nc_global_neo_test.nc) | grep -q "^global_neo: OK$"
rm -f /tmp/nc_global_neo_test.nc

cat > tests/tmp/p043_bad_call.nc <<'EOF'
i32 main(void) {
    foo(const int x)
    return 0
}
EOF
if "$NEOC" gen tests/tmp/p043_bad_call.nc -o tests/tmp/p043_bad.c 2>tests/tmp/p043_bad.err; then
    echo "FAIL: expected parse error on malformed call" >&2
    exit 1
fi
test -s tests/tmp/p043_bad.err

# Phase 0.46.0: neoc obj (.nc -> internal C11 -> cc -c -> .o)
cat > tests/tmp/p046_lib.nc <<'EOF'
i32 add_mul(i32 a, i32 b) {
    return (a + b) * 3 + 3
}
EOF
cat > tests/tmp/p046_main.c <<'EOF'
#include <stdint.h>
#include <stdio.h>
extern int32_t add_mul(int32_t a, int32_t b);
int main(void) {
    printf("p046_obj: %d\n", add_mul(6, 7));
    return 0;
}
EOF
"$NEOC" obj tests/tmp/p046_lib.nc -o tests/tmp/p046_explicit.o -O2 -Wall -Wextra -Werror
test -f tests/tmp/p046_explicit.o
(cd tests/tmp && "$NEOC_ABS" obj p046_lib.nc)
test -f tests/tmp/p046_lib.o
$CC tests/tmp/p046_main.c tests/tmp/p046_explicit.o -o tests/tmp/p046_bin
./tests/tmp/p046_bin | grep -q "^p046_obj: 42$"

rm -rf tests/tmp
echo "tests: ALL PASSED"
