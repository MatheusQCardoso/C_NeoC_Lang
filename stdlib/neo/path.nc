/* Pure-NeoC POSIX/Win32 path manipulation (include <neo::path>) */

static bool path_is_sep(u8 c) => c == '/' || c == '\\'

/// Returns true if `p` is an absolute POSIX or Windows drive path.
bool path_is_abs(const str p) {
    if (p.len == 0) return false
    if (path_is_sep(p[0])) return true
    if (p.len >= 3 && p[1] == ':' && path_is_sep(p[2])) return true
    return false
}

/// Returns the final path component (borrowed slice; skips trailing slashes).
str path_basename(const str p) {
    if (p.len == 0) return ""
    usize end = p.len
    while (end > 1 && path_is_sep(p[end - 1])) end -= 1
    if (end == 1 && path_is_sep(p[0])) return p[0..<1]
    usize start = end
    while (start > 0 && !path_is_sep(p[start - 1])) start -= 1
    return p[start..<end]
}

/// Returns the parent directory component (borrowed slice, or `"."`/`"/"`).
str path_dirname(const str p) {
    if (p.len == 0) return "."
    usize end = p.len
    while (end > 1 && path_is_sep(p[end - 1])) end -= 1
    if (end == 1 && path_is_sep(p[0])) return "/"
    usize cut = end
    while (cut > 0 && !path_is_sep(p[cut - 1])) cut -= 1
    if (cut == 0) return "."
    while (cut > 1 && path_is_sep(p[cut - 1])) cut -= 1
    return p[0..<cut]
}

/// Returns the file extension including `.`, or `""` for dotfiles/no ext.
str path_ext(const str p) {
    const str base = path_basename(p)
    if (base.len <= 1) return ""
    usize i = base.len
    while (i > 0) {
        i -= 1
        if (base[i] == '.') {
            if (i == 0) return ""
            return base[i..<base.len]
        }
    }
    return ""
}

/// Returns the basename without its final extension (borrowed slice).
str path_stem(const str p) {
    const str base = path_basename(p)
    const str ext = path_ext(base)
    if (ext.len == 0) return base
    return base[0..<(base.len - ext.len)]
}

/// Joins `a` and `b` with `/` (returns a copy of `b` if `b` is absolute).
str path_join(const str a, const str b) {
    if (b.len == 0) {
        str copy = ""
        copy.push_str(a)
        return copy
    }
    if (a.len == 0 || path_is_abs(b)) {
        str copy = ""
        copy.push_str(b)
        return copy
    }
    str out = ""
    out.push_str(a)
    if (!path_is_sep(a[a.len - 1])) out.push_char('/')
    out.push_str(b)
    return out
}

/// Normalizes redundant separators, `.`, and `..` segments in `p`.
str path_normalize(const str p) {
    if (p.len == 0) {
        str dot = ""
        dot.push_str(".")
        return dot
    }
    const bool is_abs = path_is_sep(p[0])
    usize[128] starts
    usize[128] lens
    usize seg_count = 0
    usize i = 0
    while (i < p.len) {
        while (i < p.len && path_is_sep(p[i])) i += 1
        if (i >= p.len) break
        usize s = i
        while (i < p.len && !path_is_sep(p[i])) i += 1
        usize slen = i - s
        if (slen == 1 && p[s] == '.') continue
        if (slen == 2 && p[s] == '.' && p[s + 1] == '.') {
            if (seg_count > 0) {
                usize ps = starts[seg_count - 1]
                usize pl = lens[seg_count - 1]
                if (!(pl == 2 && p[ps] == '.' && p[ps + 1] == '.')) {
                    seg_count -= 1
                    continue
                }
            }
            if (is_abs) continue
        }
        if (seg_count < 128) {
            starts[seg_count] = s
            lens[seg_count] = slen
            seg_count += 1
        }
    }
    str out = ""
    if (is_abs) out.push_char('/')
    for (usize k = 0; k < seg_count; ++k) {
        if (k > 0) out.push_char('/')
        out.push_str(p[starts[k]..<(starts[k] + lens[k])])
    }
    if (out.len == 0) {
        out.push_str(is_abs ? "/" : ".")
    }
    return out
}

test "path join split ext normalize" {
    assert(path_is_abs("/usr/local/bin"))
    assert(!path_is_abs("src/main.nc"))
    assert(path_basename("/a/b/file.nc") == "file.nc")
    assert(path_basename("/a/b/") == "b")
    assert(path_dirname("/a/b/file.nc") == "/a/b")
    assert(path_dirname("file.nc") == ".")
    assert(path_dirname("/file.nc") == "/")
    assert(path_ext("/a/b/file.nc") == ".nc")
    assert(path_ext(".gitignore") == "")
    assert(path_stem("/a/b/file.nc") == "file")
    assert(path_stem(".gitignore") == ".gitignore")

    str j1 = path_join("a/b", "c.nc")
    str j2 = path_join("a/b/", "c.nc")
    str j3 = path_join("a/b", "/abs.nc")
    assert(j1 == "a/b/c.nc")
    assert(j2 == "a/b/c.nc")
    assert(j3 == "/abs.nc")

    str n1 = path_normalize("/a//b/./c/../d")
    str n2 = path_normalize("a/b/../c/./")
    str n3 = path_normalize("../a/../b")
    assert(n1 == "/a/b/d")
    assert(n2 == "a/c")
    assert(n3 == "../b")
}
