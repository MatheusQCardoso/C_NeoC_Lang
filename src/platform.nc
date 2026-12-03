/* NeoC self-hosted platform abstraction */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#ifdef _WIN32
#include <process.h>
#include <windows.h>
#else
#include <dirent.h>
#include <errno.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif
#endif

include "str"

struct PlatFileList {
    char **items
    usize count
    usize cap
}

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
    if (out_len != nil) {
        *out_len = buf.len
    }
    return nc_sb_detach(&buf)
}

bool nc_plat_write_file(const char *path, const char *data, usize len) {
    FILE *fp = fopen(path, "wb")
    if (fp == nil) return false
    bool ok = (len == 0) || (fwrite(data, 1, len, fp) == len)
    if (fclose(fp) != 0) ok = false
    return ok
}

bool nc_plat_file_exists(const char *path) {
    struct stat st
    return stat(path, &st) == 0
}

bool nc_plat_is_dir(const char *path) {
    struct stat st
    if (stat(path, &st) != 0) return false
#ifdef _WIN32
    return (st.st_mode & _S_IFDIR) != 0
#else
    return S_ISDIR(st.st_mode)
#endif
}

f64 nc_plat_now_sec() {
#ifdef _WIN32
    static LARGE_INTEGER freq
    LARGE_INTEGER now
    if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq)
    QueryPerformanceCounter(&now)
    return (f64)now.QuadPart / (f64)freq.QuadPart
#else
    struct timespec ts
    clock_gettime(CLOCK_MONOTONIC, &ts)
    return (f64)ts.tv_sec + (f64)ts.tv_nsec * 1e-9
#endif
}

i32 nc_plat_run_cmd(const char *const *argv) {
#ifdef _WIN32
    return (i32)_spawnvp(_P_WAIT, argv[0], argv)
#else
    pid_t pid = fork()
    if (pid < 0) return -1
    if (pid == 0) {
        execvp(argv[0], (char *const *)argv)
        _exit(127)
    }
    i32 status = 0
    while (waitpid(pid, &status, 0) < 0) {
        if (errno == EINTR) continue
        return -1
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status)
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status)
    return -1
#endif
}

static bool nc_plat_has_suffix(const char *s, const char *suf) {
    usize sl = strlen(s)
    usize tl = strlen(suf)
    return sl >= tl && strcmp(s + (sl - tl), suf) == 0
}

static bool nc_plat_looks_like_test(const char *path) {
    if (nc_plat_has_suffix(path, "_test.nc")) return true
    usize len = 0
    char *data = nc_plat_read_file(path, &len)
    if (data == nil) return false
    bool found = (strstr(data, "test \"") != nil)
    free(data)
    return found
}

static void nc_plat_push_file(PlatFileList *list, const char *path) {
    if (list->count == list->cap) {
        usize nc = list->cap ? list->cap * 2 : 8
        char **ni = (char **)realloc(list->items, nc * sizeof(char *))
        if (ni == nil) return
        list->items = ni
        list->cap = nc
    }
    usize n = strlen(path)
    char *copy = (char *)malloc(n + 1)
    if (copy == nil) return
    memcpy(copy, path, n + 1)
    list->items[list->count] = copy
    list->count += 1
}

static i32 nc_plat_cmp_str(const void *a, const void *b) {
    const char *sa = *(const char *const *)a
    const char *sb = *(const char *const *)b
    return strcmp(sa, sb)
}

static bool nc_plat_find_rec(const char *dir, PlatFileList *out,
                             bool tests_only) {
#ifdef _WIN32
    StrBuf pat
    nc_sb_init(&pat)
    nc_sb_printf(&pat, "%s\\*", dir)
    WIN32_FIND_DATAA fd
    HANDLE h = FindFirstFileA(nc_sb_cstr(&pat), &fd)
    nc_sb_free(&pat)
    if (h == INVALID_HANDLE_VALUE) return false
    do {
        const char *name = fd.cFileName
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue
        StrBuf full
        nc_sb_init(&full)
        nc_sb_printf(&full, "%s/%s", dir, name)
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            nc_plat_find_rec(nc_sb_cstr(&full), out, tests_only)
        } else if (nc_plat_has_suffix(name, ".nc") &&
                   (!tests_only ||
                    nc_plat_looks_like_test(nc_sb_cstr(&full)))) {
            nc_plat_push_file(out, nc_sb_cstr(&full))
        }
        nc_sb_free(&full)
    } while (FindNextFileA(h, &fd))
    FindClose(h)
    return true
#else
    DIR *d = opendir(dir)
    if (d == nil) return false
    struct dirent *ent
    while ((ent = readdir(d)) != nil) {
        const char *name = ent->d_name
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue
        StrBuf full
        nc_sb_init(&full)
        usize dlen = strlen(dir)
        if (dlen > 0 && dir[dlen - 1] == '/') {
            nc_sb_printf(&full, "%s%s", dir, name)
        } else {
            nc_sb_printf(&full, "%s/%s", dir, name)
        }
        if (nc_plat_is_dir(nc_sb_cstr(&full))) {
            nc_plat_find_rec(nc_sb_cstr(&full), out, tests_only)
        } else if (nc_plat_has_suffix(name, ".nc") &&
                   (!tests_only ||
                    nc_plat_looks_like_test(nc_sb_cstr(&full)))) {
            nc_plat_push_file(out, nc_sb_cstr(&full))
        }
        nc_sb_free(&full)
    }
    closedir(d)
    return true
#endif
}

bool nc_plat_find_nc_tests(const char *dir, PlatFileList *out) {
    memset(out, 0, sizeof(PlatFileList))
    if (!nc_plat_find_rec(dir, out, true)) return false
    if (out->count > 1) {
        qsort(out->items, out->count, sizeof(char *), nc_plat_cmp_str)
    }
    return true
}

bool nc_plat_find_nc_files(const char *dir, PlatFileList *out) {
    memset(out, 0, sizeof(PlatFileList))
    if (!nc_plat_find_rec(dir, out, false)) return false
    if (out->count > 1) {
        qsort(out->items, out->count, sizeof(char *), nc_plat_cmp_str)
    }
    return true
}

void nc_plat_file_list_free(PlatFileList *list) {
    for (usize i = 0; i < list->count; ++i) free(list->items[i])
    free(list->items)
    memset(list, 0, sizeof(PlatFileList))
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

bool nc_plat_exe_dir(StrBuf *out) {
    nc_sb_clear(out)
    char buf[4096]
    buf[0] = '\0'
#ifdef _WIN32
    u32 n = GetModuleFileNameA(nil, buf, 4095)
    if (n == 0 || n >= 4095) return false
    buf[n] = '\0'
#elif defined(__APPLE__)
    u32 sz = 4095
    if (_NSGetExecutablePath(buf, &sz) != 0) return false
#else
    isize n = readlink("/proc/self/exe", buf, 4095)
    if (n <= 0) return false
    buf[n] = '\0'
#endif
    const char *s1 = strrchr(buf, '/')
    const char *s2 = strrchr(buf, '\\')
    const char *sep = s1
    if (s2 != nil && (s1 == nil || s2 > s1)) sep = s2
    if (sep == nil) return false
    if (sep == buf) nc_sb_append_c(out, '/')
    else nc_sb_append_n(out, buf, (usize)(sep - buf))
    return out->len > 0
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
    assert(nc_plat_is_dir("src"))
    const f64 t0 = nc_plat_now_sec()
    const f64 t1 = nc_plat_now_sec()
    assert(t0 > 0.0 && t1 >= t0)
    StrBuf ed
    nc_sb_init(&ed)
    assert(nc_plat_exe_dir(&ed) && ed.len > 0)
    nc_sb_free(&ed)
    PlatFileList fl
    assert(nc_plat_find_nc_tests("src", &fl))
    assert(fl.count >= 4)
    nc_plat_file_list_free(&fl)
}
