/* Pure-NeoC declarative CLI argument parser (include <neo::cli>) */

enum CliError : Error {
    MissingValue,
}

struct CliArgs {
    str program
    map<str, str> opts
    map<str, bool> flags
    str *pos
    usize pos_len
    usize pos_cap
}

static bool cli_is_value_opt(const str name, const str[] value_opts) {
    for (usize i = 0; i < value_opts.len; ++i) {
        if (value_opts[i] == name) return true
    }
    return false
}

static void! cli_push_pos(CliArgs *out, const str val) {
    if (out->pos_len == out->pos_cap) {
        const usize ncap = (out->pos_cap > 0) ? out->pos_cap * 2 : 8
        str *np = calloc<str>(ncap)?
        if (out->pos_len > 0 && out->pos != nil) {
            memcpy(np, out->pos, out->pos_len * sizeof(str))
        }
        if (out->pos != nil) free(out->pos)
        out->pos = np
        out->pos_cap = ncap
    }
    out->pos[out->pos_len] = val
    out->pos_len += 1
}

/// Parses `args` (`--flag`, `--k=v`, `--k v`, `-k v`, `--`, positionals).
/// Options listed in `value_opts` require a following value; call `free()`.
CliArgs! cli_parse(const str[] args, const str[] value_opts) {
    CliArgs out = {0}
    if (args.len > 0) out.program = args[0]
    bool only_pos = false
    for (usize i = 1; i < args.len; ++i) {
        const str a = args[i]
        if (!only_pos && a == "--") {
            only_pos = true
            continue
        }
        if (!only_pos && a.len >= 2 && a[0] == '-' && a[1] == '-') {
            const str body = a[2..<a.len]
            usize eq = body.len
            for (usize k = 0; k < body.len; ++k) {
                if (body[k] == '=') { eq = k; break }
            }
            if (eq < body.len) {
                out.opts[body[0..<eq]] = body[(eq + 1)..<body.len]
            } else if (cli_is_value_opt(body, value_opts)) {
                if (i + 1 >= args.len) {
                    out.opts.free()
                    out.flags.free()
                    if (out.pos != nil) free(out.pos)
                    fail CliError.MissingValue
                }
                i += 1
                out.opts[body] = args[i]
            } else {
                out.flags[body] = true
            }
            continue
        }
        if (!only_pos && a.len == 2 && a[0] == '-' && a[1] != '-') {
            const str short_k = a[1..<2]
            if (cli_is_value_opt(short_k, value_opts)) {
                if (i + 1 >= args.len) {
                    out.opts.free()
                    out.flags.free()
                    if (out.pos != nil) free(out.pos)
                    fail CliError.MissingValue
                }
                i += 1
                out.opts[short_k] = args[i]
            } else {
                out.flags[short_k] = true
            }
            continue
        }
        cli_push_pos(&out, a)?
    }
    return out
}

/// Returns true if boolean flag `name` was supplied.
bool CliArgs.has_flag(const str name) => self.flags.has(name)
/// Returns true if value option `name` was supplied.
bool CliArgs.has_opt(const str name) => self.opts.has(name)

/// Returns the value of option `name`, or `fallback` if absent.
str CliArgs.get_opt(const str name, const str fallback = "") {
    str *p = self.opts.get(name)
    if (p == nil) return fallback
    return *p
}

/// Returns the number of positional arguments collected.
usize CliArgs.pos_count() => self.pos_len
/// Returns the positional argument at index `idx` (unchecked).
str CliArgs.pos_at(usize idx) => self.pos[idx]

/// Releases internal option/flag maps and the positional argument buffer.
void CliArgs.free() {
    self.opts.free()
    self.flags.free()
    if (self.pos != nil) free(self.pos)
    self.pos = nil
    self.pos_len = 0
    self.pos_cap = 0
}

test "cli parse flags opts and positionals" {
    str[9] raw = {
        "tool", "--verbose", "-o", "out.bin", "--mode=fast",
        "--name", "neoc", "--", "--literal",
    }
    str[3] vopts = { "o", "name", "mode" }
    CliArgs ca = cli_parse(raw, vopts) catch { assert(false); return }
    defer ca.free()
    assert(ca.program == "tool")
    assert(ca.has_flag("verbose") && !ca.has_flag("quiet"))
    assert(ca.has_opt("o") && ca.get_opt("o") == "out.bin")
    assert(ca.get_opt("mode") == "fast")
    assert(ca.get_opt("name") == "neoc")
    assert(ca.get_opt("missing", "def") == "def")
    assert(ca.pos_count() == 1 && ca.pos_at(0) == "--literal")
}
