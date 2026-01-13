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
    src/parser/parse_type.c \
    src/parser/parse_expr.c \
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
    src/parser/parse_type.c \
    src/parser/parse_expr.c \
    src/parser/parse_stmt.c \
    src/parser/parse_decl.c \
    src/std_map/std_map.c \
    src/loader/loader.c \
    src/sema/sema.c \
    src/sema/sema_stmt.c \
    src/sema/sema_expr.c \
    -o build/test_sema

./build/test_sema

# CLI smoke tests
./build/neoc help | grep -q "NeoC compiler (neoc)"
./build/neoc --version | grep -q "^neoc 0\.4\.0$"
if ./build/neoc tests/tmp/does_not_exist.nc 2>/dev/null; then
    echo "FAIL: expected non-zero exit for missing file" >&2
    exit 1
fi

rm -rf tests/tmp
echo "tests: ALL PASSED"
