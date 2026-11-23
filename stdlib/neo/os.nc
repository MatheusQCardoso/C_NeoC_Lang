/* Pure-NeoC OS process, cwd, sleep, and platform utilities (neo::os) */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#ifdef _WIN32
#include <direct.h>
#include <process.h>
#include <windows.h>
#else
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#endif

enum OsError : Error {
    Failed,
    BufferTooSmall,
}

static void os_push_cstr(str *out, const char *s) {
    for (usize i = 0; s[i] != '\0'; ++i) {
        out->push_char((u8)s[i])
    }
}

/// Returns the current working directory; fails with `OsError.Failed`.
str! os_cwd() {
    char buf[4096]
#ifdef _WIN32
    if (_getcwd(buf, 4096) == nil) fail OsError.Failed
#else
    if (getcwd(buf, 4096) == nil) fail OsError.Failed
#endif
    str out = ""
    os_push_cstr(&out, buf)
    return out
}

/// Changes the process working directory to `dir`.
void! os_chdir(const str dir) {
    u8[1024] dbuf
    const char *cd = to_cstr(dbuf, dir) catch fail OsError.BufferTooSmall
#ifdef _WIN32
    if (_chdir(cd) != 0) fail OsError.Failed
#else
    if (chdir(cd) != 0) fail OsError.Failed
#endif
}

/// Returns the OS temporary directory path (`TMPDIR`/`TEMP`/`TMP`).
str os_temp_dir() {
    str out = ""
#ifdef _WIN32
    const char *t = getenv("TEMP")
    if (t == nil || t[0] == '\0') t = getenv("TMP")
    if (t != nil && t[0] != '\0') os_push_cstr(&out, t)
    else out.push_str(".")
#else
    const char *t = getenv("TMPDIR")
    if (t != nil && t[0] != '\0') {
        os_push_cstr(&out, t)
        if (out.len > 1 && out[out.len - 1] == '/') {
            out.len -= 1
        }
    } else {
        out.push_str("/tmp")
    }
#endif
    return out
}

/// Returns the current process ID.
i32 os_pid() {
#ifdef _WIN32
    return (i32)_getpid()
#else
    return (i32)getpid()
#endif
}

/// Suspends the current thread for approximately `ms` milliseconds.
void os_sleep_ms(u64 ms) {
#ifdef _WIN32
    Sleep((DWORD)ms)
#else
    struct timespec ts
    ts.tv_sec = (time_t)(ms / 1000)
    ts.tv_nsec = (long)((ms % 1000) * 1000000)
    nanosleep(&ts, nil)
#endif
}

/// Executes shell command `cmd` via `system()` and returns its exit code.
i32! os_exec(const str cmd) {
    u8[2048] cbuf
    const char *cc = to_cstr(cbuf, cmd) catch fail OsError.BufferTooSmall
    i32 st = system(cc)
    if (st < 0) fail OsError.Failed
#ifdef _WIN32
    return st
#else
    if (WIFEXITED(st)) return (i32)WEXITSTATUS(st)
    return st
#endif
}

/// Returns `"windows"`, `"macos"`, `"linux"`, or `"unix"`.
const str os_platform() {
#if defined(_WIN32)
    return "windows"
#elif defined(__APPLE__)
    return "macos"
#elif defined(__linux__)
    return "linux"
#else
    return "unix"
#endif
}

test "os cwd pid temp platform" {
    str cwd = os_cwd() catch {
        assert(false)
        return
    }
    assert(cwd.len > 0)
    str td = os_temp_dir()
    assert(td.len > 0)
    assert(os_pid() > 0)
    os_sleep_ms(1)
    const str plat = os_platform()
    assert(plat.len > 0)
}
