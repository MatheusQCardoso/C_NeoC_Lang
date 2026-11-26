# `neo::regex`

```nc
include <neo::regex>
```

Linear-time Thompson NFA regular expression engine (no catastrophic backtracking). Supports literals, `.` (non-newline), `^`, `$`, `*`, `+`, `?`, character classes (`[abc]`, `[a-z]`, `[^...]`), shorthand classes (`\d`, `\w`, `\s`, `\D`, `\W`, `\S`), escapes (`\.`, `\\`, `\n`, `\r`, `\t`, etc.), alternation (`|`), and grouping (`(...)`).

## Types & Errors

```nc
enum RegexError : Error {
    InvalidPattern,
    UnmatchedParen,
    UnmatchedBracket,
    InvalidEscape,
    InvalidQuantifier,
    OutOfMemory,
}

struct RegexMatch { bool matched; usize start; usize end }
struct Regex      { /* compiled NFA states and classes */ }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `Regex! regex_compile(const str pattern)` | Compiles `pattern` into a Thompson NFA. Call `free()`. |
| `void Regex.free()` | Releases compiled state and character-class buffers. |
| `bool Regex.is_match(const str text)` | Returns `true` if the pattern matches anywhere in `text` (`O(n * m)`). |
| `RegexMatch Regex.find(const str text, usize start = 0)` | Finds the earliest leftmost-longest match starting at or after byte `start`. |
| `str Regex.replace_all(const str text, const str repl)` | Returns a new string with every non-overlapping match replaced by `repl`. |
| `bool! regex_match(const str pattern, const str text)` | Compiles, tests `is_match`, and frees the NFA. |
| `RegexMatch! regex_find(const str pattern, const str text)` | Compiles, runs `find(text, 0)`, and frees the NFA. |

## Example

```nc
include <neo::regex>

i32 main(void) {
    Regex digits = regex_compile("\\d+") catch return 1
    defer digits.free()
    str masked = digits.replace_all("a1 b22 c333", "#")
    assert(masked == "a# b# c#")
    return 0
}
```
