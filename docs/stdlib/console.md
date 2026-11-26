# `neo::console`

```nc
include <neo::console>
```

Cross-platform TTY detection, ANSI escape color/style helpers, terminal clearing, and line prompting.

## Constants

| Constant | Value |
| --- | --- |
| `ANSI_RESET` | `"\x1b[0m"` |
| `ANSI_BOLD` | `"\x1b[1m"` |
| `ANSI_DIM` | `"\x1b[2m"` |
| `ANSI_RED` | `"\x1b[31m"` |
| `ANSI_GREEN` | `"\x1b[32m"` |
| `ANSI_YELLOW` | `"\x1b[33m"` |
| `ANSI_BLUE` | `"\x1b[34m"` |
| `ANSI_MAGENTA` | `"\x1b[35m"` |
| `ANSI_CYAN` | `"\x1b[36m"` |

## Functions

| Signature | Description |
| --- | --- |
| `bool console_is_tty(FILE *fp)` | Returns `true` if `fp` refers to an interactive terminal (`isatty` / `_isatty`). |
| `str console_style(const str text, const str code)` | Wraps `text` with ANSI prefix `code` and trailing `ANSI_RESET`. |
| `str console_red(const str text)` | Formats `text` in ANSI red. |
| `str console_green(const str text)` | Formats `text` in ANSI green. |
| `str console_yellow(const str text)` | Formats `text` in ANSI yellow. |
| `str console_blue(const str text)` | Formats `text` in ANSI blue. |
| `str console_cyan(const str text)` | Formats `text` in ANSI cyan. |
| `str console_bold(const str text)` | Formats `text` in ANSI bold. |
| `void console_clear()` | Clears the terminal screen and moves the cursor to home (`\x1b[2J\x1b[H`). |
| `str! console_prompt(const str msg, FILE *in_fp = stdin)` | Writes `msg` to `stdout`, flushes, and reads one line from `in_fp` (strips `\r\n`). Fails with `EmptyError` if `in_fp` is `nil` or hits EOF immediately. |

## Example

```nc
include <neo::console>

i32 main(void) {
    if (console_is_tty(stdout)) println("${console_green("ready")}")
    str name = console_prompt("Name: ") catch "world"
    println("Hello, ${name}")
    return 0
}
```
