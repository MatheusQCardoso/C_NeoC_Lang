#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#include "platform.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifdef _WIN32
#include <process.h>
#include <windows.h>
#else
#include <dirent.h>
#include <errno.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#endif

char *plat_read_file(const char *path, size_t *out_len)
{
    FILE *fp = fopen(path, "rb");
    if (!fp) {
        return NULL;
    }

#ifndef _WIN32
    struct stat st;
    if (fstat(fileno(fp), &st) == 0 && S_ISREG(st.st_mode) &&
        st.st_size >= 0) {
        size_t sz = (size_t)st.st_size;
        char *data = (char *)malloc(sz + 1u);
        if (!data) {
            fclose(fp);
            return NULL;
        }
        size_t off = 0u;
        while (off < sz) {
            size_t n = fread(data + off, 1u, sz - off, fp);
            if (n == 0u) {
                if (ferror(fp)) {
                    fclose(fp);
                    free(data);
                    return NULL;
                }
                break;
            }
            off += n;
        }
        fclose(fp);
        data[off] = '\0';
        if (out_len) {
            *out_len = off;
        }
        return data;
    }
#endif

    StrBuf buf;
    sb_init(&buf);
    char tmp[4096];
    for (;;) {
        size_t n = fread(tmp, 1u, sizeof(tmp), fp);
        if (n > 0u) {
            sb_append_n(&buf, tmp, n);
        }
        if (n < sizeof(tmp)) {
            if (ferror(fp)) {
                fclose(fp);
                sb_free(&buf);
                return NULL;
            }
            break;
        }
    }
    fclose(fp);

    if (!buf.data) {
        sb_reserve(&buf, 0u);
        buf.data[0] = '\0';
    }
    if (out_len) {
        *out_len = buf.len;
    }
    return buf.data;
}

bool plat_write_file(const char *path, const char *data, size_t len)
{
    FILE *fp = fopen(path, "wb");
    if (!fp) {
        return false;
    }
    bool ok = (len == 0u) || (fwrite(data, 1u, len, fp) == len);
    if (fclose(fp) != 0) {
        ok = false;
    }
    return ok;
}

bool plat_file_exists(const char *path)
{
    struct stat st;
    return stat(path, &st) == 0;
}

bool plat_is_dir(const char *path)
{
    struct stat st;
    if (stat(path, &st) != 0) {
        return false;
    }
#ifdef _WIN32
    return (st.st_mode & _S_IFDIR) != 0;
#else
    return S_ISDIR(st.st_mode);
#endif
}

void plat_temp_dir(StrBuf *out)
{
#ifdef _WIN32
    const char *env = getenv("TEMP");
    if (!env || !env[0]) {
        env = getenv("TMP");
    }
    sb_append(out, (env && env[0]) ? env : ".");
#else
    const char *env = getenv("TMPDIR");
    sb_append(out, (env && env[0]) ? env : "/tmp");
#endif
}

const char *plat_exe_ext(void)
{
#ifdef _WIN32
    return ".exe";
#else
    return "";
#endif
}

double plat_now_sec(void)
{
#ifdef _WIN32
    static LARGE_INTEGER freq;
    LARGE_INTEGER now;
    if (freq.QuadPart == 0) {
        QueryPerformanceFrequency(&freq);
    }
    QueryPerformanceCounter(&now);
    return (double)now.QuadPart / (double)freq.QuadPart;
#else
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
#endif
}

int plat_run_cmd(const char *const *argv)
{
#ifdef _WIN32
    return (int)_spawnvp(_P_WAIT, argv[0], argv);
#else
    pid_t pid = fork();
    if (pid < 0) {
        return -1;
    }
    if (pid == 0) {
        execvp(argv[0], (char *const *)argv);
        _exit(127);
    }
    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno == EINTR) {
            continue;
        }
        return -1;
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return -1;
#endif
}

bool plat_run_capture(const char *cmd, StrBuf *out)
{
#ifdef _WIN32
    FILE *fp = _popen(cmd, "r");
#else
    FILE *fp = popen(cmd, "r");
#endif
    if (!fp) {
        return false;
    }
    char buf[4096];
    for (;;) {
        size_t n = fread(buf, 1u, sizeof(buf), fp);
        if (n > 0u) {
            sb_append_n(out, buf, n);
        }
        if (n < sizeof(buf)) {
            break;
        }
    }
#ifdef _WIN32
    int rc = _pclose(fp);
#else
    int rc = pclose(fp);
#endif
    return rc == 0;
}

bool plat_mkdir(const char *path)
{
    if (plat_is_dir(path)) {
        return true;
    }
#ifdef _WIN32
    return CreateDirectoryA(path, NULL) != 0;
#else
    return mkdir(path, 0755) == 0;
#endif
}

uint64_t plat_hash64(const void *data, size_t len)
{
    const unsigned char *p = (const unsigned char *)data;
    uint64_t h = 14695981039346656037ull;
    for (size_t i = 0; i < len; ++i) {
        h ^= p[i];
        h *= 1099511628211ull;
    }
    return h;
}

static bool has_suffix(const char *s, const char *suf)
{
    size_t sl = strlen(s);
    size_t tl = strlen(suf);
    return sl >= tl && strcmp(s + (sl - tl), suf) == 0;
}

static bool file_looks_like_test(const char *path)
{
    if (has_suffix(path, "_test.nc")) {
        return true;
    }
    size_t len = 0u;
    char *data = plat_read_file(path, &len);
    if (!data) {
        return false;
    }
    bool found = (strstr(data, "test \"") != NULL);
    free(data);
    return found;
}

static void push_file(PlatFileList *list, const char *path)
{
    if (list->count == list->cap) {
        size_t nc = list->cap ? list->cap * 2u : 8u;
        char **ni = (char **)realloc(list->items, nc * sizeof(char *));
        if (!ni) {
            return;
        }
        list->items = ni;
        list->cap = nc;
    }
    size_t n = strlen(path);
    char *copy = (char *)malloc(n + 1u);
    if (!copy) {
        return;
    }
    memcpy(copy, path, n + 1u);
    list->items[list->count++] = copy;
}

static int cmp_str_ptr(const void *a, const void *b)
{
    const char *sa = *(const char *const *)a;
    const char *sb = *(const char *const *)b;
    return strcmp(sa, sb);
}

static bool find_nc_tests_rec(const char *dir, PlatFileList *out)
{
#ifdef _WIN32
    StrBuf pat;
    sb_init(&pat);
    sb_printf(&pat, "%s\\*", dir);
    WIN32_FIND_DATAA fd;
    HANDLE h = FindFirstFileA(sb_cstr(&pat), &fd);
    sb_free(&pat);
    if (h == INVALID_HANDLE_VALUE) {
        return false;
    }
    do {
        const char *name = fd.cFileName;
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) {
            continue;
        }
        StrBuf full;
        sb_init(&full);
        sb_printf(&full, "%s/%s", dir, name);
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            find_nc_tests_rec(sb_cstr(&full), out);
        } else if (has_suffix(name, ".nc") &&
                   file_looks_like_test(sb_cstr(&full))) {
            push_file(out, sb_cstr(&full));
        }
        sb_free(&full);
    } while (FindNextFileA(h, &fd));
    FindClose(h);
    return true;
#else
    DIR *d = opendir(dir);
    if (!d) {
        return false;
    }
    struct dirent *ent;
    while ((ent = readdir(d)) != NULL) {
        const char *name = ent->d_name;
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) {
            continue;
        }
        StrBuf full;
        sb_init(&full);
        size_t dlen = strlen(dir);
        if (dlen > 0u && dir[dlen - 1u] == '/') {
            sb_printf(&full, "%s%s", dir, name);
        } else {
            sb_printf(&full, "%s/%s", dir, name);
        }
        if (plat_is_dir(sb_cstr(&full))) {
            find_nc_tests_rec(sb_cstr(&full), out);
        } else if (has_suffix(name, ".nc") &&
                   file_looks_like_test(sb_cstr(&full))) {
            push_file(out, sb_cstr(&full));
        }
        sb_free(&full);
    }
    closedir(d);
    return true;
#endif
}

bool plat_find_nc_tests(const char *dir, PlatFileList *out)
{
    memset(out, 0, sizeof(*out));
    if (!find_nc_tests_rec(dir, out)) {
        return false;
    }
    if (out->count > 1u) {
        qsort(out->items, out->count, sizeof(char *), cmp_str_ptr);
    }
    return true;
}

void plat_file_list_free(PlatFileList *list)
{
    for (size_t i = 0; i < list->count; ++i) {
        free(list->items[i]);
    }
    free(list->items);
    memset(list, 0, sizeof(*list));
}
