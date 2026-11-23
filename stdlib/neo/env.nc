/* Pure-NeoC environment variable utilities (include <neo::env>) */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

enum EnvError : Error {
    NotFound,
    InvalidArg,
    Failed,
}

static void env_push_cstr(str *out, const char *s) {
    for (usize i = 0; s[i] != '\0'; ++i) {
        out->push_char((u8)s[i])
    }
}

/// Reads environment variable `key`.
/// Fails with `EnvError.InvalidArg` or `EnvError.NotFound`.
str! env_get(const str key) {
    if (key.len == 0) fail EnvError.InvalidArg
    u8[512] kbuf
    const char *ck = to_cstr(kbuf, key) catch fail EnvError.InvalidArg
    const char *v = getenv(ck)
    if (v == nil) fail EnvError.NotFound
    str out = ""
    env_push_cstr(&out, v)
    return out
}

/// Returns environment variable `key`, or a copy of `fallback` if unset.
str env_get_or(const str key, const str fallback) {
    str val = env_get(key) catch {
        str copy = ""
        copy.push_str(fallback)
        return copy
    }
    return val
}

/// Returns true if environment variable `key` is currently set.
bool env_has(const str key) {
    if (key.len == 0) return false
    u8[512] kbuf
    const char *ck = to_cstr(kbuf, key) catch return false
    return getenv(ck) != nil
}

/// Sets environment variable `key` to `val` (overwriting if present).
/// Fails with `EnvError.InvalidArg` or `EnvError.Failed`.
void! env_set(const str key, const str val) {
    if (key.len == 0) fail EnvError.InvalidArg
    u8[512] kbuf
    u8[4096] vbuf
    const char *ck = to_cstr(kbuf, key) catch fail EnvError.InvalidArg
    const char *cv = to_cstr(vbuf, val) catch fail EnvError.InvalidArg
#ifdef _WIN32
    if (_putenv_s(ck, cv) != 0) fail EnvError.Failed
#else
    if (setenv(ck, cv, 1) != 0) fail EnvError.Failed
#endif
}

/// Removes environment variable `key` from the current process.
/// Fails with `EnvError.InvalidArg` or `EnvError.Failed`.
void! env_unset(const str key) {
    if (key.len == 0) fail EnvError.InvalidArg
    u8[512] kbuf
    const char *ck = to_cstr(kbuf, key) catch fail EnvError.InvalidArg
#ifdef _WIN32
    if (_putenv_s(ck, "") != 0) fail EnvError.Failed
#else
    if (unsetenv(ck) != 0) fail EnvError.Failed
#endif
}

test "env get set unset" {
    const str k = "NEOC_STDLIB_ENV_TEST_KEY"
    env_set(k, "hello_neoc") catch {
        assert(false)
        return
    }
    assert(env_has(k))
    str v = env_get(k) catch ""
    assert(v == "hello_neoc")
    env_unset(k) catch {
        assert(false)
        return
    }
    assert(!env_has(k))
    str fb = env_get_or(k, "fallback")
    assert(fb == "fallback")
}
