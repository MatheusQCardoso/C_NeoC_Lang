# `neo::cli`

```nc
include <neo::cli>
```

Declarative command-line parser supporting `--flag`, `--key=val`, `--key val`, `-k val`, `--` end-of-options, and positional arguments.

## Types & Errors

```nc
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
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `CliArgs! cli_parse(const str[] args, const str[] value_opts)` | Parses `args` treating option names in `value_opts` as requiring a value. Fails with `CliError.MissingValue` or `OutOfMemory`. Call `free()` when done. |
| `bool CliArgs.has_flag(const str name)` | Returns `true` if boolean flag `name` was supplied. |
| `bool CliArgs.has_opt(const str name)` | Returns `true` if value option `name` was supplied. |
| `str CliArgs.get_opt(const str name, const str fallback = "")` | Returns the value of option `name`, or `fallback` if absent. |
| `usize CliArgs.pos_count()` | Returns the number of collected positional arguments. |
| `str CliArgs.pos_at(usize idx)` | Returns positional argument at `idx` (unchecked). |
| `void CliArgs.free()` | Releases internal option/flag maps and the positional buffer. |

## Example

```nc
include <neo::cli>

i32 main(const str[] args) {
    const str[2] vopts = { "o", "mode" }
    CliArgs ca = cli_parse(args, vopts) catch return 1
    defer ca.free()
    if (ca.has_flag("verbose")) println("mode=${ca.get_opt("mode", "fast")}")
    return 0
}
```
