# `neo::fs`

```nc
include <neo::fs>
```

Portable binary file handles and common filesystem operations (POSIX and Win32).

## Types & Errors

```nc
enum FsError : Error {
    NotFound,
    OpenFailed,
    ReadFailed,
    WriteFailed,
    Failed,
}

enum FileMode : u8 { read, write, append }

struct File { FILE *fp }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `File! file_open(const str path, FileMode mode)` | Opens `path` in binary mode (`read`/`write`/`append`). Fails with `OpenFailed`. Call `close()`. |
| `void! File.write_all(const str data)` | Writes all bytes of `data`; fails with `WriteFailed`. |
| `str! File.read_all()` | Reads remaining bytes until EOF; fails with `ReadFailed`. |
| `str! File.read_line()` | Reads one line (strips `\r\n`); fails with `ReadFailed` at EOF. |
| `void File.flush()` | Flushes buffered writes to disk. |
| `void File.close()` | Closes the handle and sets `fp = nil` (idempotent). |
| `bool fs_exists(const str path)` | Returns `true` if `path` exists. |
| `bool fs_is_dir(const str path)` | Returns `true` if `path` exists and is a directory. |
| `usize! fs_file_size(const str path)` | Returns file size in bytes; fails with `NotFound` or `Failed`. |
| `str! fs_read_file(const str path)` | Reads an entire file into a `str` and closes it. |
| `void! fs_write_file(const str path, const str data)` | Creates/truncates `path`, writes `data`, flushes, and closes. |
| `void! fs_append_file(const str path, const str data)` | Appends `data` to `path`, flushes, and closes. |
| `void! fs_remove(const str path)` | Removes a file or empty directory; fails with `Failed`. |
| `void! fs_rename(const str old_p, const str new_p)` | Renames or moves `old_p` to `new_p`; fails with `Failed`. |
| `void! fs_mkdir(const str path)` | Creates directory `path` (no error if it already exists as a directory). |

## Example

```nc
include <neo::fs>

i32 main(void) {
    fs_write_file("hello.txt", "hello NeoC\n") catch return 1
    str text = fs_read_file("hello.txt") catch return 1
    println("${text}")
    fs_remove("hello.txt") catch {}
    return 0
}
```
