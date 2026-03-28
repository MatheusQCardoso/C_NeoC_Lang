#!/bin/sh
set -eu

CC="${CC:-cc}"
CFLAGS="-std=c11 -Wall -Wextra -Werror -O2 -Isrc"
mkdir -p build tests/tmp

# Build compiler binary if missing
make --no-print-directory

# Compile and run foundation unit tests
$CC $CFLAGS \
    tests/unit/test_foundation.c \
    src/arena.c \
    src/str.c \
    src/platform.c \
    src/diag.c \
    src/cli.c \
    -o build/test_foundation

./build/test_foundation

# Compile and run lexer unit tests
$CC $CFLAGS \
    tests/unit/test_lexer.c \
    src/arena.c \
    src/str.c \
    src/diag.c \
    src/lexer/lex_core.c \
    src/lexer/lex_lit.c \
    -o build/test_lexer

./build/test_lexer

# Compile and run parser unit tests
$CC $CFLAGS \
    tests/unit/test_parser.c \
    src/arena.c \
    src/str.c \
    src/diag.c \
    src/lexer/lex_core.c \
    src/lexer/lex_lit.c \
    src/parser/parse_common.c \
    src/parser/parse_type.c \
    src/parser/parse_expr.c \
    src/parser/parse_expr_ext.c \
    src/parser/parse_stmt.c \
    src/parser/parse_decl.c \
    -o build/test_parser

./build/test_parser

# Compile and run sema/loader/std_map unit tests
$CC $CFLAGS \
    tests/unit/test_sema.c \
    src/arena.c \
    src/str.c \
    src/platform.c \
    src/diag.c \
    src/lexer/lex_core.c \
    src/lexer/lex_lit.c \
    src/parser/parse_common.c \
    src/parser/parse_type.c \
    src/parser/parse_expr.c \
    src/parser/parse_expr_ext.c \
    src/parser/parse_stmt.c \
    src/parser/parse_decl.c \
    src/std_map/std_map.c \
    src/loader/loader.c \
    src/loader/c_ingest.c \
    src/sema/sema.c \
    src/sema/sema_stmt.c \
    src/sema/sema_expr.c \
    src/sema/sema_call.c \
    src/sema/sema_gen.c \
    src/sema/sema_member.c \
    -o build/test_sema

./build/test_sema

# CLI smoke tests
./build/neoc help | grep -q "NeoC compiler (neoc)"
./build/neoc --version | grep -q "^neoc 0\.11\.0$"
if ./build/neoc tests/tmp/does_not_exist.nc 2>/dev/null; then
    echo "FAIL: expected non-zero exit for missing file" >&2
    exit 1
fi

# Milestone 1 end-to-end tests: gen + header audit + run + build
./build/neoc gen tests/m1/hello_interp.nc -o tests/tmp/hello_interp.c
grep -q "#include <stdio.h>" tests/tmp/hello_interp.c
if grep -qE "#include <(math|wchar|stdlib)\.h>" tests/tmp/hello_interp.c; then
    echo "FAIL: hello_interp.c included unused STD header" >&2
    exit 1
fi
./build/neoc tests/m1/hello_interp.nc foo bar | grep -q "^answer=42, argc=3$"

./build/neoc build tests/m1/core_features.nc -o tests/tmp/core_features
./tests/tmp/core_features | grep -q "^core_features: OK$"

# Phase 1.6: neoc test runner, filters, directory discovery, zero test code in gen
./build/neoc test tests/m1/suite_test.nc > tests/tmp/suite.out
grep -q "\[PASS\].*embed loads png magic bytes" tests/tmp/suite.out
grep -q "Summary: 4 passed, 0 failed, 4 total" tests/tmp/suite.out

./build/neoc test tests/m1/suite_test.nc -f "embed" > tests/tmp/filt.out
grep -q "Summary: 1 passed, 0 failed, 1 total" tests/tmp/filt.out

./build/neoc test tests/m1/suite_test.nc -f "embed" --exact > tests/tmp/exact.out
grep -q "Summary: 0 passed, 0 failed, 0 total" tests/tmp/exact.out

./build/neoc test tests/m1/ > tests/tmp/dir.out
grep -q "Summary: 4 passed, 0 failed, 4 total" tests/tmp/dir.out

./build/neoc gen tests/m1/suite_test.nc -o tests/tmp/no_tests.c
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
if ./build/neoc test tests/tmp/fail_test.nc > tests/tmp/fail.out 2>&1; then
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
if ./build/neoc tests/tmp/trap_todo.nc 2> tests/tmp/todo.err; then
    echo "FAIL: expected non-zero exit for todo()" >&2
    exit 1
fi
grep -q "trap_todo.nc:2: fatal: not yet implemented" tests/tmp/todo.err

# Negative runtime trap: unhandled ReturnType!
cat > tests/tmp/trap_err.nc <<'EOF'
error DemoErr { Boom }
i32! explode() {
    fail DemoErr.Boom
}
i32 main(void) {
    const i32 v = explode()
    return v
}
EOF
if ./build/neoc tests/tmp/trap_err.nc 2> tests/tmp/err.err; then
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
if ./build/neoc tests/tmp/trap_sw.nc 2> tests/tmp/sw.err; then
    echo "FAIL: expected non-zero exit for unmatched switch" >&2
    exit 1
fi
grep -q "trap_sw.nc:3: fatal: unmatched switch expression" tests/tmp/sw.err

# Negative compile-time diagnostic via neoc build
cat > tests/tmp/bad_diag.nc <<'EOF'
i32 main(void) {
    const i32 x = 1
    const str s = "hi ${x}"
    return 0
}
EOF
if ./build/neoc build tests/tmp/bad_diag.nc -o tests/tmp/bad_diag 2> tests/tmp/diag.err; then
    echo "FAIL: expected compile error for standalone interpolation" >&2
    exit 1
fi
grep -q "error:" tests/tmp/diag.err
grep -q "hint:" tests/tmp/diag.err

# Phase 2.1: lazy generics, comptime switch, typeof, nameof, typeinfo
./build/neoc tests/m2/generics_comptime.nc | grep -q "^generics_comptime: OK$"
./build/neoc gen tests/m2/generics_comptime.nc -o tests/tmp/gc.c
if grep -q "unused_generic" tests/tmp/gc.c; then
    echo "FAIL: unused generic recipe was emitted" >&2
    exit 1
fi

# Phase 2.2: tagged union, defaults/named args, variadics, map<K, V>
./build/neoc tests/m2/m2_features.nc | grep -q "^m2_features: OK$"

# Negative test: strict map key type error at compile time
cat > tests/tmp/bad_map_key.nc <<'EOF'
i32 main(void) {
    map<str, i32> m = { "a": 1 }
    const i32 v = m[123]
    return v
}
EOF
if ./build/neoc build tests/tmp/bad_map_key.nc -o tests/tmp/bad_map_key 2> tests/tmp/mk.err; then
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
if ./build/neoc tests/tmp/miss_map_key.nc 2> tests/tmp/mm.err; then
    echo "FAIL: expected runtime trap for missing map key" >&2
    exit 1
fi
grep -q "miss_map_key.nc:3: fatal: map key not found" tests/tmp/mm.err

# Phase 2.3: external C header ingestion, lang completeness, neoc gen --each
./build/neoc build tests/m2/ext_c_user.nc -o tests/tmp/ext_c_user tests/m2/ext_c_lib.c
./tests/tmp/ext_c_user | grep -q "^ext_c_user: OK$"

./build/neoc tests/m2/lang_complete.nc | grep -q "^lang_complete: OK$"

./build/neoc gen --each tests/m1/core_features.nc -o tests/tmp/each_out
test -f tests/tmp/each_out/neoc_shared.h
test -f tests/tmp/each_out/core_features.c
test -f tests/tmp/each_out/math_helper.c
$CC -std=c11 -fwrapv tests/tmp/each_out/*.c -o tests/tmp/each_bin
./tests/tmp/each_bin | grep -q "^core_features: OK$"

# Phase 3.1: pure-NeoC stdlib/neo and verbatim neoc_ideation.nc
./build/neoc test stdlib/neo/ > tests/tmp/neo_std.out
grep -q "Summary: 7 passed, 0 failed, 7 total" tests/tmp/neo_std.out

./build/neoc neoc_ideation.nc | grep -q "^NeoC result (64-bit): 1327$"

./build/neoc test neoc_ideation.nc > tests/tmp/ideation_test.out
grep -q "\[PASS\] neoc_ideation.nc :: divmod basic" tests/tmp/ideation_test.out
grep -q "\[PASS\] neoc_ideation.nc :: parse_i64 valid and error" tests/tmp/ideation_test.out

# Phase 3.2: self-hosted NeoC compiler modules
./build/neoc test src_nc/ > tests/tmp/src_nc_test.out
grep -q "Summary: 6 passed, 0 failed, 6 total" tests/tmp/src_nc_test.out

rm -rf tests/tmp
echo "tests: ALL PASSED"
