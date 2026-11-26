# `neo::io`

```nc
include <neo::io>
```

Stream read/write utilities and a heap-buffered `BufWriter` over standard C `FILE *` streams (distinct from `neo::fs` path/file helpers).

## Types & Errors

```nc
enum IoError : Error {
    Eof,
    WriteFailed,
    InvalidStream,
}

struct BufWriter { FILE *fp; u8 *buf; usize len; usize cap }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `usize io_write_stdout(const str s)` | Writes raw bytes of `s` to `stdout`; returns bytes written. |
| `usize io_write_stderr(const str s)` | Writes raw bytes of `s` to `stderr`; returns bytes written. |
| `void io_flush_stdout()` | Flushes `stdout`. |
| `void io_flush_stderr()` | Flushes `stderr`. |
| `str! io_read_line(FILE *fp)` | Reads one line (strips `\r\n`). Fails with `InvalidStream` or `Eof`. |
| `str! io_read_all(FILE *fp)` | Reads all remaining bytes until EOF. Fails with `InvalidStream`. |
| `BufWriter! buf_writer_new(FILE *fp, usize cap = 4096)` | Allocates a buffered writer over `fp` (`cap` defaults to `4096`). Call `free()`. |
| `void! BufWriter.flush()` | Writes buffered bytes to `fp` and resets buffer length. |
| `void! BufWriter.write(const str s)` | Buffers `s`, or flushes and writes directly when `s.len >= cap`. |
| `void! BufWriter.write_byte(u8 b)` | Appends byte `b`, flushing first when full. |
| `void BufWriter.free()` | Frees the internal buffer (does not close `fp`). |

## Example

```nc
include <neo::io>

i32 main(void) {
    BufWriter bw = buf_writer_new(stdout, 1024) catch return 1
    defer bw.free()
    bw.write("buffered line\n") catch return 1
    bw.flush() catch return 1
    return 0
}
```
