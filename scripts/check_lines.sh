#!/bin/sh
set -eu

MAX_LINES="${MAX_LINES:-300}"
SRC_DIR="${SRC_DIR:-src}"

if [ ! -d "$SRC_DIR" ]; then
    echo "check_lines: no '$SRC_DIR/' directory yet (OK, max ${MAX_LINES} lines)"
    exit 0
fi

FILES=$(find "$SRC_DIR" -type f \( -name '*.c' -o -name '*.h' \) | sort)

if [ -z "$FILES" ]; then
    echo "check_lines: no .c/.h files under '$SRC_DIR/' yet (OK, max ${MAX_LINES} lines)"
    exit 0
fi

FAIL=0
COUNT=0
for f in $FILES; do
    COUNT=$((COUNT + 1))
    LINES=$(wc -l < "$f" | tr -d ' ')
    if [ "$LINES" -gt "$MAX_LINES" ]; then
        echo "FAIL: $f has $LINES lines (max $MAX_LINES)" >&2
        FAIL=1
    fi
done

if [ "$FAIL" -ne 0 ]; then
    echo "check_lines: split oversized files into smaller modules under src/<module>/" >&2
    exit 1
fi

echo "check_lines: OK ($COUNT file(s) checked, all <= $MAX_LINES lines)"
