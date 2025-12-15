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

# CLI smoke tests
./build/neoc help | grep -q "NeoC compiler (neoc)"
./build/neoc --version | grep -q "^neoc 0\.1\.0$"
if ./build/neoc tests/tmp/does_not_exist.nc 2>/dev/null; then
    echo "FAIL: expected non-zero exit for missing file" >&2
    exit 1
fi

rm -rf tests/tmp
echo "tests: ALL PASSED"
