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
