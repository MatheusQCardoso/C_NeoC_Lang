# `neo::process`

```nc
include <neo::process>
```

Shell-free child process spawning, waiting, termination, and stdout capture via POSIX `fork`/`execvp`/`pipe`/`waitpid`. (On Win32, `proc_spawn`/`proc_run`/`proc_capture`/`wait`/`kill` fail with `ProcError`.)

## Types & Errors

```nc
enum ProcError : Error {
    EmptyArgs,
    SpawnFailed,
    PipeFailed,
    WaitFailed,
    KillFailed,
}

struct ProcOutput { i32 exit_code; str stdout }
struct Child      { i32 pid }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `void ProcOutput.free()` | Frees the captured `stdout` buffer and resets `exit_code` to `0`. |
| `i32! Child.wait()` | Blocks until child exits; returns exit code (or `128 + sig` if signaled). |
| `void! Child.kill()` | Sends `SIGTERM` to the child process. |
| `Child! proc_spawn(const str[] argv)` | Spawns `argv[0]` directly with `argv` (no shell). Call `wait()` to reap. |
| `i32! proc_run(const str[] argv)` | Spawns `argv`, waits for exit, and returns its exit code. |
| `ProcOutput! proc_capture(const str[] argv)` | Spawns `argv`, captures all stdout, and waits for exit. Call `free()`. |

## Example

```nc
include <neo::process>

i32 main(void) {
    const str[2] cmd = { "echo", "hello NeoC" }
    ProcOutput out = proc_capture(cmd) catch return 1
    defer out.free()
    println("exit=${out.exit_code} out=${out.stdout}")
    return 0
}
```
