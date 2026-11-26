# `neo::path`

```nc
include <neo::path>
```

POSIX and Windows path inspection, splitting, joining, and normalization helpers. Split functions return zero-copy borrowed slices.

## Functions

| Signature | Description |
| --- | --- |
| `bool path_is_abs(const str p)` | Returns `true` if `p` is an absolute POSIX or Windows drive path. |
| `str path_basename(const str p)` | Returns the final path component (borrowed slice; skips trailing slashes). |
| `str path_dirname(const str p)` | Returns the parent directory component (borrowed slice, or `"."`/`"/"`). |
| `str path_ext(const str p)` | Returns the extension including `.`, or `""` for dotfiles or no extension. |
| `str path_stem(const str p)` | Returns the basename without its final extension (borrowed slice). |
| `str path_join(const str a, const str b)` | Joins `a` and `b` with `/` (returns a copy of `b` if `b` is absolute). |
| `str path_normalize(const str p)` | Collapses duplicate separators, `.`, and `..` segments. |

## Example

```nc
include <neo::path>

i32 main(void) {
    str norm = path_normalize("/a//b/./c/../d.nc")
    println("${path_dirname(norm)} | ${path_stem(norm)} | ${path_ext(norm)}")
    return 0
}
```
