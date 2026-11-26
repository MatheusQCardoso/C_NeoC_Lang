# `neo::os`

```nc
include <neo::os>
```

Cross-platform working directory, temporary directory, process ID, millisecond sleep, shell command execution, and platform identification helpers.

## Errors

```nc
enum OsError : Error {
    Failed,
    BufferTooSmall,
}
```

## Functions

| Signature | Description |
| --- | --- |
| `str! os_cwd()` | Returns the current working directory; fails with `OsError.Failed`. |
| `void! os_chdir(const str dir)` | Changes the process working directory to `dir`. |
| `str os_temp_dir()` | Returns the OS temp directory (`TMPDIR`, `TEMP`, `TMP`, or fallback). |
| `i32 os_pid()` | Returns the current process ID. |
| `void os_sleep_ms(u64 ms)` | Sleeps for approximately `ms` milliseconds. |
| `i32! os_exec(const str cmd)` | Runs shell command `cmd` via `system()` and returns its exit code. |
| `const str os_platform()` | Returns `"windows"`, `"macos"`, `"linux"`, or `"unix"`. |

## Example

```nc
include <neo::os>

i32 main(void) {
    str cwd = os_cwd() catch return 1
    println("${os_platform()} pid=${os_pid()} cwd=${cwd}")
    return 0
}
```
