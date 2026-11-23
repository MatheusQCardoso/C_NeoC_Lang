/* Pure-NeoC console TTY, ANSI styling, and prompt (include <neo::console>) */

#ifdef _WIN32
#include <io.h>
#else
#include <unistd.h>
#endif

const str ANSI_RESET = "\x1b[0m"
const str ANSI_BOLD = "\x1b[1m"
const str ANSI_DIM = "\x1b[2m"
const str ANSI_RED = "\x1b[31m"
const str ANSI_GREEN = "\x1b[32m"
const str ANSI_YELLOW = "\x1b[33m"
const str ANSI_BLUE = "\x1b[34m"
const str ANSI_MAGENTA = "\x1b[35m"
const str ANSI_CYAN = "\x1b[36m"

/// Returns true if stream `fp` refers to an interactive terminal (TTY).
bool console_is_tty(FILE *fp) {
    if (fp == nil) return false
#ifdef _WIN32
    return _isatty(_fileno(fp)) != 0
#else
    return isatty(fileno(fp)) != 0
#endif
}

/// Wraps `text` with ANSI escape prefix `code` and trailing `ANSI_RESET`.
str console_style(const str text, const str code) {
    str out = ""
    out.push_str(code)
    out.push_str(text)
    out.push_str(ANSI_RESET)
    return out
}

/// Formats `text` in ANSI red.
str console_red(const str text) => console_style(text, ANSI_RED)
/// Formats `text` in ANSI green.
str console_green(const str text) => console_style(text, ANSI_GREEN)
/// Formats `text` in ANSI yellow.
str console_yellow(const str text) => console_style(text, ANSI_YELLOW)
/// Formats `text` in ANSI blue.
str console_blue(const str text) => console_style(text, ANSI_BLUE)
/// Formats `text` in ANSI cyan.
str console_cyan(const str text) => console_style(text, ANSI_CYAN)
/// Formats `text` in ANSI bold.
str console_bold(const str text) => console_style(text, ANSI_BOLD)

/// Clears the terminal screen and moves the cursor to the home position.
void console_clear() {
    fputs("\x1b[2J\x1b[H", stdout)
    fflush(stdout)
}

/// Prints `msg` to stdout and reads one line from `in_fp` (strips `\r\n`).
/// Fails with `EmptyError` if `in_fp` is nil or reaches EOF before any byte.
str! console_prompt(const str msg, FILE *in_fp = stdin) {
    if (msg.len > 0) fwrite(msg.ptr, 1, msg.len, stdout)
    fflush(stdout)
    guard (in_fp != nil) else { fail EmptyError }
    str out = ""
    bool got = false
    for (;;) {
        const i32 ch = fgetc(in_fp)
        if (ch < 0) break
        got = true
        if (ch == '\n') break
        out.push_char((u8)ch)
    }
    if (!got) fail EmptyError
    if (out.len > 0 && out[out.len - 1] == '\r') out.len -= 1
    return out
}

test "console style and prompt" {
    str styled = console_green("ok")
    assert(styled == "\x1b[32mok\x1b[0m")
    str bolded = console_bold("hi")
    assert(bolded == "\x1b[1mhi\x1b[0m")
    _ = console_is_tty(stdout)

    const char *p = "/tmp/neoc_console_test.tmp"
    defer remove(p)
    FILE *wf = fopen(p, "wb")
    assert(wf != nil)
    fputs("alice\r\n", wf)
    fclose(wf)

    FILE *rf = fopen(p, "rb")
    assert(rf != nil)
    str ans = console_prompt("", rf) catch ""
    fclose(rf)
    assert(ans == "alice")
}
