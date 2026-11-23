/* Pure-NeoC file I/O & filesystem utilities (include <neo::fs>) */

#ifdef _WIN32
#include <direct.h>
#include <windows.h>
#else
#include <sys/stat.h>
#endif

enum FsError : Error {
    NotFound,
    OpenFailed,
    ReadFailed,
    WriteFailed,
    Failed,
}

enum FileMode : u8 {
    read,
    write,
    append,
}

struct File {
    FILE *fp
}

/// Opens `path` in binary mode (`read`, `write`, or `append`); call `close()`.
/// Fails with `FsError.OpenFailed` if path conversion or `fopen` fails.
File! file_open(const str path, FileMode mode) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path) catch fail FsError.OpenFailed
    const char *mstr = switch (mode) {
        .read => "rb",
        .write => "wb",
        .append => "ab",
    }
    FILE *fp = fopen(cp, mstr)
    if (fp == nil) fail FsError.OpenFailed
    return File{ .fp = fp }
}

/// Writes all bytes of `data` to the file; fails with `FsError.WriteFailed`.
void! File.write_all(const str data) {
    guard (self.fp != nil) else { fail FsError.WriteFailed }
    if (data.len == 0) return
    const usize n = fwrite(data.ptr, 1, data.len, self.fp)
    if (n != data.len) fail FsError.WriteFailed
}

/// Reads remaining bytes until EOF; fails with `FsError.ReadFailed`.
str! File.read_all() {
    guard (self.fp != nil) else { fail FsError.ReadFailed }
    str out = ""
    u8[4096] chunk
    for (;;) {
        const usize n = fread(chunk, 1, 4096, self.fp)
        if (n > 0) {
            for (usize i = 0; i < n; ++i) out.push_char(chunk[i])
        }
        if (n < 4096) break
    }
    if (ferror(self.fp) != 0) fail FsError.ReadFailed
    return out
}

/// Reads one line (stripping `\r\n`); fails with `FsError.ReadFailed` at EOF.
str! File.read_line() {
    guard (self.fp != nil) else { fail FsError.ReadFailed }
    str out = ""
    bool got = false
    for (;;) {
        const i32 ch = fgetc(self.fp)
        if (ch < 0) break
        got = true
        if (ch == '\n') break
        out.push_char((u8)ch)
    }
    if (!got) fail FsError.ReadFailed
    if (out.len > 0 && out[out.len - 1] == '\r') {
        out.len -= 1
    }
    return out
}

/// Flushes buffered writes to the underlying OS stream.
void File.flush() {
    if (self.fp != nil) fflush(self.fp)
}

/// Closes the file handle and sets `fp` to `nil` (idempotent).
void File.close() {
    if (self.fp != nil) {
        fclose(self.fp)
        self.fp = nil
    }
}

/// Returns true if `path` exists on disk.
bool fs_exists(const str path) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path) catch return false
#ifdef _WIN32
    return GetFileAttributesA(cp) != INVALID_FILE_ATTRIBUTES
#else
    struct stat st
    return stat(cp, &st) == 0
#endif
}

/// Returns true if `path` exists and is a directory.
bool fs_is_dir(const str path) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path) catch return false
#ifdef _WIN32
    DWORD attrs = GetFileAttributesA(cp)
    if (attrs == INVALID_FILE_ATTRIBUTES) return false
    return (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0
#else
    struct stat st
    if (stat(cp, &st) != 0) return false
    return S_ISDIR(st.st_mode)
#endif
}

/// Returns the size of `path` in bytes; fails with `NotFound` or `Failed`.
usize! fs_file_size(const str path) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path) catch fail FsError.Failed
#ifdef _WIN32
    FILE *fp = fopen(cp, "rb")
    if (fp == nil) fail FsError.NotFound
    if (fseek(fp, 0, SEEK_END) != 0) { fclose(fp); fail FsError.Failed }
    long sz = ftell(fp)
    fclose(fp)
    if (sz < 0) fail FsError.Failed
    return (usize)sz
#else
    struct stat st
    if (stat(cp, &st) != 0) fail FsError.NotFound
    return (usize)st.st_size
#endif
}

/// Opens `path`, reads all bytes into a `str`, and closes the file.
str! fs_read_file(const str path) {
    File f = file_open(path, .read)?
    defer f.close()
    return f.read_all()?
}

/// Truncates or creates `path`, writes `data`, flushes, and closes.
void! fs_write_file(const str path, const str data) {
    File f = file_open(path, .write)?
    defer f.close()
    f.write_all(data)?
    f.flush()
}

/// Opens or creates `path` for append, writes `data`, flushes, and closes.
void! fs_append_file(const str path, const str data) {
    File f = file_open(path, .append)?
    defer f.close()
    f.write_all(data)?
    f.flush()
}

/// Deletes the file or empty directory at `path`; fails with `FsError.Failed`.
void! fs_remove(const str path) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path) catch fail FsError.Failed
    if (remove(cp) != 0) fail FsError.Failed
}

/// Renames or moves `old_p` to `new_p`; fails with `FsError.Failed`.
void! fs_rename(const str old_p, const str new_p) {
    u8[512] obuf
    u8[512] nbuf
    const char *co = to_cstr(obuf, old_p) catch fail FsError.Failed
    const char *cn = to_cstr(nbuf, new_p) catch fail FsError.Failed
    if (rename(co, cn) != 0) fail FsError.Failed
}

/// Creates directory `path` (succeeds if it already exists as a directory).
void! fs_mkdir(const str path) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path) catch fail FsError.Failed
#ifdef _WIN32
    if (_mkdir(cp) != 0 && !fs_is_dir(path)) fail FsError.Failed
#else
    if (mkdir(cp, 0755) != 0 && !fs_is_dir(path)) fail FsError.Failed
#endif
}

test "file write and reopen" {
    const str p1 = "/tmp/neoc_fs_test.tmp"
    const str p2 = "/tmp/neoc_fs_test2.tmp"
    defer {
        remove("/tmp/neoc_fs_test.tmp")
        remove("/tmp/neoc_fs_test2.tmp")
    }
    fs_write_file(p1, "hello\n") catch { assert(false); return }
    fs_append_file(p1, "world\r\n") catch { assert(false); return }
    assert(fs_exists(p1))
    assert(!fs_is_dir(p1))
    const usize sz = fs_file_size(p1) catch 0
    assert(sz == 13)

    str full = fs_read_file(p1) catch ""
    assert(full == "hello\nworld\r\n")

    File rf = file_open(p1, .read) catch { assert(false); return }
    str l1 = rf.read_line() catch ""
    str l2 = rf.read_line() catch ""
    rf.close()
    assert(l1 == "hello" && l2 == "world")

    fs_rename(p1, p2) catch { assert(false); return }
    assert(!fs_exists(p1) && fs_exists(p2))
    fs_remove(p2) catch { assert(false); return }
    assert(!fs_exists(p2))
}
