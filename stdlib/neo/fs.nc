/* Pure-NeoC file I/O wrapper (include <neo::fs>) */

enum FileMode : u8 {
    read,
    write,
    append,
}

struct File {
    FILE *fp
}

File! file_open(const str path, FileMode mode) {
    u8[512] pbuf
    const char *cp = to_cstr(pbuf, path)?
    const char *mstr = switch (mode) {
        .read => "rb",
        .write => "wb",
        .append => "ab",
    }
    FILE *fp = fopen(cp, mstr)
    if (fp == nil) {
        fail EmptyError
    }
    return File{ .fp = fp }
}

void! File.write_all(const str data) {
    guard (self.fp != nil) else {
        fail EmptyError
    }
    if (data.len == 0) return
    const usize n = fwrite(data.ptr, 1, data.len, self.fp)
    if (n != data.len) {
        fail EmptyError
    }
}

void File.flush() {
    if (self.fp != nil) {
        fflush(self.fp)
    }
}

void File.close() {
    if (self.fp != nil) {
        fclose(self.fp)
        self.fp = nil
    }
}

test "file write and reopen" {
    File f = file_open("/tmp/neoc_fs_test.tmp", .write) catch return
    f.write_all("hello") catch (Error e) {
        (void)e
        f.close()
        return
    }
    f.flush()
    f.close()
    File r = file_open("/tmp/neoc_fs_test.tmp", .read) catch return
    assert(r.fp != nil)
    r.close()
}
