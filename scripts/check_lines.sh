#!/bin/sh
set -eu

MAX_LINES="${MAX_LINES:-600}"
MAX_COLS="${MAX_COLS:-80}"
SRC_DIR="${SRC_DIR:-src}"

if [ ! -d "$SRC_DIR" ]; then
    echo "check_lines: no '$SRC_DIR/' directory yet (OK, <= ${MAX_LINES} lines, <= ${MAX_COLS} chars/line)"
    exit 0
fi

FILES=$(find "$SRC_DIR" -type f -name '*.nc' | sort)
if [ -d "src_c" ]; then
    C_FILES=$(find "src_c" -type f \( -name '*.c' -o -name '*.h' \) | sort)
    if [ -n "$C_FILES" ]; then
        FILES="$FILES
$C_FILES"
    fi
fi

if [ -z "$FILES" ]; then
    echo "check_lines: no source files found (OK, <= ${MAX_LINES} lines, <= ${MAX_COLS} chars/line)"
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
    if ! awk -v max="$MAX_COLS" -v file="$f" '
        {
            sub(/\r$/, "")
            if (length($0) > max) {
                printf "FAIL: %s:%d: %d chars (max %d)\n", file, NR, length($0), max > "/dev/stderr"
                bad = 1
            }
        }
        END { exit bad ? 1 : 0 }
    ' "$f"; then
        FAIL=1
    fi
done

if [ "$FAIL" -ne 0 ]; then
    echo "check_lines: split oversized files into src/<module>/ and wrap lines to <= $MAX_COLS chars" >&2
    exit 1
fi

echo "check_lines: OK ($COUNT file(s) checked, all <= $MAX_LINES lines and <= $MAX_COLS chars/line)"
