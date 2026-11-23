/* Pure-NeoC process spawn, run, and capture (include <neo::process>) */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#ifdef _WIN32
#include <process.h>
#include <windows.h>
#else
#include <signal.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

enum ProcError : Error {
    EmptyArgs,
    SpawnFailed,
    PipeFailed,
    WaitFailed,
    KillFailed,
}

struct ProcOutput {
    i32 exit_code
    str stdout
}

/// Frees the captured `stdout` buffer and resets `exit_code` to 0.
void ProcOutput.free() {
    self.stdout.free()
    self.exit_code = 0
}

struct Child {
    i32 pid
}

/// Waits for the child process to exit and returns its exit code (POSIX).
/// Returns `128 + sig` if terminated by signal; fails on Win32 or error.
i32! Child.wait() {
    guard (self.pid > 0) else { fail ProcError.WaitFailed }
#ifdef _WIN32
    fail ProcError.WaitFailed
#else
    i32 st = 0
    if (waitpid((pid_t)self.pid, &st, 0) < 0) fail ProcError.WaitFailed
    self.pid = -1
    if (WIFEXITED(st)) return (i32)WEXITSTATUS(st)
    if (WIFSIGNALED(st)) return 128 + (i32)WTERMSIG(st)
    return st
#endif
}

/// Sends `SIGTERM` to the running child process (POSIX only).
void! Child.kill() {
    guard (self.pid > 0) else { fail ProcError.KillFailed }
#ifdef _WIN32
    fail ProcError.KillFailed
#else
    if (kill((pid_t)self.pid, SIGTERM) != 0) fail ProcError.KillFailed
#endif
}

static char**! proc_make_c_argv(const str[] argv) {
    char **cargv = malloc<char*>(argv.len + 1)?
    for (usize i = 0; i < argv.len; ++i) {
        u8 *buf = malloc<u8>(argv[i].len + 1) catch {
            for (usize k = 0; k < i; ++k) free(cargv[k])
            free(cargv)
            fail ProcError.SpawnFailed
        }
        if (argv[i].len > 0) memcpy(buf, argv[i].ptr, argv[i].len)
        buf[argv[i].len] = '\0'
        cargv[i] = (char *)buf
    }
    cargv[argv.len] = nil
    return cargv
}

static void proc_free_c_argv(char **cargv, usize n) {
    for (usize i = 0; i < n; ++i) free(cargv[i])
    free(cargv)
}

/// Spawns `argv[0]` directly with `argv` without a shell (POSIX only).
/// Fails with `EmptyArgs` or `SpawnFailed`; call `wait()` to reap.
Child! proc_spawn(const str[] argv) {
    if (argv.len == 0) fail ProcError.EmptyArgs
#ifdef _WIN32
    fail ProcError.SpawnFailed
#else
    char **cargv = proc_make_c_argv(argv)?
    const pid_t pid = fork()
    if (pid < 0) {
        proc_free_c_argv(cargv, argv.len)
        fail ProcError.SpawnFailed
    }
    if (pid == 0) {
        execvp(cargv[0], cargv)
        _exit(127)
    }
    proc_free_c_argv(cargv, argv.len)
    return Child{ .pid = (i32)pid }
#endif
}

/// Spawns `argv` without a shell, waits for exit, and returns exit code.
i32! proc_run(const str[] argv) {
    Child ch = proc_spawn(argv)?
    return ch.wait()?
}

/// Spawns `argv`, captures all stdout, waits for exit; call `free()`.
ProcOutput! proc_capture(const str[] argv) {
    if (argv.len == 0) fail ProcError.EmptyArgs
#ifdef _WIN32
    fail ProcError.SpawnFailed
#else
    i32 pfd[2]
    if (pipe(pfd) != 0) fail ProcError.PipeFailed
    char **cargv = proc_make_c_argv(argv) catch {
        close(pfd[0])
        close(pfd[1])
        fail ProcError.SpawnFailed
    }
    const pid_t pid = fork()
    if (pid < 0) {
        proc_free_c_argv(cargv, argv.len)
        close(pfd[0])
        close(pfd[1])
        fail ProcError.SpawnFailed
    }
    if (pid == 0) {
        close(pfd[0])
        dup2(pfd[1], STDOUT_FILENO)
        close(pfd[1])
        execvp(cargv[0], cargv)
        _exit(127)
    }
    close(pfd[1])
    proc_free_c_argv(cargv, argv.len)
    ProcOutput out = ProcOutput{ .exit_code = -1 }
    u8[4096] chunk
    for (;;) {
        const isize n = (isize)read(pfd[0], chunk, 4096)
        if (n <= 0) break
        for (isize i = 0; i < n; ++i) out.stdout.push_char(chunk[i])
    }
    close(pfd[0])
    Child ch = Child{ .pid = (i32)pid }
    out.exit_code = ch.wait()?
    return out
#endif
}

test "process run capture and spawn" {
    str[2] echo_a = { "echo", "hello_proc" }
    ProcOutput res = proc_capture(echo_a) catch { assert(false); return }
    defer res.free()
    assert(res.exit_code == 0)
    assert(res.stdout == "hello_proc\n")

    str[1] ok_a = { "true" }
    const i32 rc0 = proc_run(ok_a) catch -1
    assert(rc0 == 0)

    str[1] bad_a = { "false" }
    const i32 rc1 = proc_run(bad_a) catch -1
    assert(rc1 != 0)
}
