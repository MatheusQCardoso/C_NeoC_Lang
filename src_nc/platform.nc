/* NeoC self-hosted platform abstraction */

#ifdef _WIN32
#include <windows.h>
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

include "str"

char *nc_plat_read_file(const char *path, usize *out_len) {
    FILE *fp = fopen(path, "rb")
    if (fp == nil) return nil
#ifndef _WIN32
    struct stat st
    if (stat(path, &st) == 0 && S_ISREG(st.st_mode) && st.st_size >= 0) {
        usize sz = (usize)st.st_size
        char *data = (char *)malloc(sz + 1)
        if (data == nil) {
            fclose(fp)
            return nil
        }
        usize off = 0
        while (off < sz) {
            usize n = fread(data + off, 1, sz - off, fp)
            if (n == 0) {
                if (ferror(fp)) {
                    fclose(fp)
                    free(data)
                    return nil
                }
                break
            }
            off += n
        }
        fclose(fp)
        data[off] = '\0'
        if (out_len != nil) *out_len = off
        return data
    }
#endif
    StrBuf buf
    nc_sb_init(&buf)
    char tmp[4096]
    for (;;) {
        usize n = fread(tmp, 1, 4096, fp)
        if (n > 0) {
            nc_sb_append_n(&buf, tmp, n)
        }
        if (n < 4096) {
            if (ferror(fp)) {
                fclose(fp)
                nc_sb_free(&buf)
                return nil
            }
            break
        }
    }
    fclose(fp)
    if (buf.data == nil) {
        nc_sb_reserve(&buf, 0)
        buf.data[0] = '\0'
    }
    if (out_len != nil) {
        *out_len = buf.len
    }
    return buf.data
}

bool nc_plat_write_file(const char *path, const char *data, usize len) {
    FILE *fp = fopen(path, "wb")
    if (fp == nil) return false
    bool ok = (len == 0) || (fwrite(data, 1, len, fp) == len)
    if (fclose(fp) != 0) ok = false
    return ok
}

bool nc_plat_file_exists(const char *path) {
    FILE *fp = fopen(path, "rb")
    if (fp == nil) return false
    fclose(fp)
    return true
}

void nc_plat_temp_dir(StrBuf *out) {
#ifdef _WIN32
    nc_sb_append(out, ".")
#else
    nc_sb_append(out, "/tmp")
#endif
}

const char *nc_plat_exe_ext() {
#ifdef _WIN32
    return ".exe"
#else
    return ""
#endif
}

u64 nc_plat_hash64(const void *data, usize len) {
    const u8 *p = (const u8 *)data
    u64 h = 14695981039346656037ULL
    for (usize i = 0; i < len; ++i) {
        h ^= p[i]
        h *= 1099511628211ULL
    }
    return h
}

bool nc_plat_mkdir(const char *path) {
#ifdef _WIN32
    return CreateDirectoryA(path, nil) != 0
#else
    return mkdir(path, 0755) == 0 || nc_plat_file_exists(path)
#endif
}

bool nc_plat_run_capture(const char *cmd, StrBuf *out) {
#ifdef _WIN32
    FILE *fp = _popen(cmd, "r")
#else
    FILE *fp = popen(cmd, "r")
#endif
    if (fp == nil) return false
    char tmp[1024]
    for (;;) {
        usize n = fread(tmp, 1, 1024, fp)
        if (n > 0) nc_sb_append_n(out, tmp, n)
        if (n < 1024) break
    }
#ifdef _WIN32
    const i32 rc = _pclose(fp)
#else
    const i32 rc = pclose(fp)
#endif
    return rc == 0
}

test "nc platform hash and io" {
    const u64 h1 = nc_plat_hash64("neoc", 4)
    const u64 h2 = nc_plat_hash64("neoc", 4)
    assert(h1 == h2 && h1 != 0)
    assert(nc_plat_write_file("/tmp/nc_plat_test.tmp", "ok", 2))
    usize len = 0
    char *s = nc_plat_read_file("/tmp/nc_plat_test.tmp", &len)
    assert(s != nil && len == 2 && strcmp(s, "ok") == 0)
    free(s)
    remove("/tmp/nc_plat_test.tmp")
}
