/* Pure-NeoC stream & buffered I/O utilities (include <neo::io>) */

enum IoError : Error {
    Eof,
    WriteFailed,
    InvalidStream,
}

/// Writes raw bytes of `s` to `stdout`; returns number of bytes written.
usize io_write_stdout(const str s) {
    if (s.len == 0) return 0
    return fwrite(s.ptr, 1, s.len, stdout)
}

/// Writes raw bytes of `s` to `stderr`; returns number of bytes written.
usize io_write_stderr(const str s) {
    if (s.len == 0) return 0
    return fwrite(s.ptr, 1, s.len, stderr)
}

/// Flushes buffered output on `stdout`.
void io_flush_stdout() {
    fflush(stdout)
}

/// Flushes buffered output on `stderr`.
void io_flush_stderr() {
    fflush(stderr)
}

/// Reads one line from `fp` (strips `\r\n`); fails with `InvalidStream`/`Eof`.
str! io_read_line(FILE *fp) {
    guard (fp != nil) else { fail IoError.InvalidStream }
    str out = ""
    bool got = false
    for (;;) {
        const i32 ch = fgetc(fp)
        if (ch < 0) break
        got = true
        if (ch == '\n') break
        out.push_char((u8)ch)
    }
    if (!got) fail IoError.Eof
    if (out.len > 0 && out[out.len - 1] == '\r') {
        out.len -= 1
    }
    return out
}

/// Reads all bytes from `fp` until EOF; fails with `InvalidStream`.
str! io_read_all(FILE *fp) {
    guard (fp != nil) else { fail IoError.InvalidStream }
    str out = ""
    u8[4096] chunk
    for (;;) {
        const usize n = fread(chunk, 1, 4096, fp)
        if (n > 0) {
            for (usize i = 0; i < n; ++i) out.push_char(chunk[i])
        }
        if (n < 4096) break
    }
    return out
}

struct BufWriter {
    FILE *fp
    u8 *buf
    usize len
    usize cap
}

/// Allocates a buffered writer over `fp` (`cap` default 4096); call `free()`.
BufWriter! buf_writer_new(FILE *fp, usize cap = 4096) {
    guard (fp != nil) else { fail IoError.InvalidStream }
    const usize real_cap = (cap > 0) ? cap : 4096
    u8 *mem = malloc<u8>(real_cap)?
    return BufWriter{ .fp = fp, .buf = mem, .len = 0, .cap = real_cap }
}

/// Writes any buffered bytes out to `fp` and resets the buffer length.
void! BufWriter.flush() {
    guard (self.fp != nil) else { fail IoError.InvalidStream }
    if (self.len == 0) return
    const usize n = fwrite(self.buf, 1, self.len, self.fp)
    if (n != self.len) fail IoError.WriteFailed
    self.len = 0
}

/// Buffers `s` (or writes directly when `s.len >= cap`).
void! BufWriter.write(const str s) {
    guard (self.fp != nil) else { fail IoError.InvalidStream }
    if (s.len == 0) return
    if (s.len >= self.cap) {
        self->flush()?
        const usize n = fwrite(s.ptr, 1, s.len, self.fp)
        if (n != s.len) fail IoError.WriteFailed
        return
    }
    if (self.len + s.len > self.cap) {
        self->flush()?
    }
    memcpy(self.buf + self.len, s.ptr, s.len)
    self.len += s.len
}

/// Appends a single byte `b` to the buffer, flushing first when full.
void! BufWriter.write_byte(u8 b) {
    guard (self.fp != nil) else { fail IoError.InvalidStream }
    if (self.len == self.cap) {
        self->flush()?
    }
    self.buf[self.len] = b
    self.len += 1
}

/// Frees the internal buffer (does not close `fp`).
void BufWriter.free() {
    if (self.buf != nil) {
        free(self.buf)
        self.buf = nil
    }
    self.len = 0
    self.cap = 0
}

test "io read line and buf writer" {
    const char *p = "/tmp/neoc_io_test.tmp"
    defer remove(p)

    FILE *wf = fopen(p, "wb")
    assert(wf != nil)
    BufWriter bw = buf_writer_new(wf, 16) catch {
        fclose(wf)
        assert(false)
        return
    }
    bw.write("alpha\n") catch { assert(false); return }
    bw.write("beta_long_line_payload\r\n") catch { assert(false); return }
    bw.write_byte('z') catch { assert(false); return }
    bw.flush() catch { assert(false); return }
    bw.free()
    fclose(wf)

    FILE *rf = fopen(p, "rb")
    assert(rf != nil)
    str l1 = io_read_line(rf) catch ""
    str l2 = io_read_line(rf) catch ""
    str l3 = io_read_line(rf) catch ""
    assert(l1 == "alpha")
    assert(l2 == "beta_long_line_payload")
    assert(l3 == "z")
    fclose(rf)

    FILE *rf2 = fopen(p, "rb")
    assert(rf2 != nil)
    str all = io_read_all(rf2) catch ""
    fclose(rf2)
    assert(all.len == 31)
}
