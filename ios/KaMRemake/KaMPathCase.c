// Case-insensitive file names for the engine on iOS.
//
// KaM Remake comes from Windows: the engine and the game data disagree on the case of some names (the engine
// opens "data/Sprites/GUI.rxx", the game folder has "data/sprites/GUI.rxx", "data/gfx/MAP.BBM" vs "map.bbm"...).
// macOS and Windows file systems ignore case, iOS does not. Instead of patching every path in the engine, the
// host app defines the libc file functions the engine and the audio libraries call (FPC RTL, libbass, libvorbisfile
// are linked statically into the app, so their calls bind to the definitions here, all other code in the process
// keeps using libSystem directly). Each wrapper calls the real function first; only when it fails with ENOENT
// for a path inside the game folder, the path is resolved component by component ignoring case and retried.
#include "KaMPathCase.h"
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <unistd.h>
#include <utime.h>

static char gRoot[PATH_MAX];
static size_t gRootLen;

static struct {
    int (*stat)(const char *, struct stat *);
    int (*lstat)(const char *, struct stat *);
    int (*access)(const char *, int);
    int (*open)(const char *, int, ...);
    DIR *(*opendir)(const char *);
    FILE *(*fopen)(const char *, const char *);
    int (*chdir)(const char *);
    int (*chmod)(const char *, mode_t);
    int (*mkdir)(const char *, mode_t);
    int (*rmdir)(const char *);
    int (*unlink)(const char *);
    int (*rename)(const char *, const char *);
    ssize_t (*readlink)(const char *, char *, size_t);
    int (*statfs)(const char *, struct statfs *);
    int (*utime)(const char *, const struct utimbuf *);
} real;

static pthread_once_t gOnce = PTHREAD_ONCE_INIT;

static void LoadReal(void) {
#define R(name) real.name = dlsym(RTLD_NEXT, #name)
    R(stat); R(lstat); R(access); R(open); R(opendir); R(fopen); R(chdir); R(chmod); R(mkdir); R(rmdir);
    R(unlink); R(rename); R(readlink); R(statfs); R(utime);
#undef R
}

#define REAL(name) (pthread_once(&gOnce, LoadReal), real.name)

void KaMPathCaseSetRoot(const char *root) {
    pthread_once(&gOnce, LoadReal);
    strlcpy(gRoot, root ? root : "", sizeof gRoot);
    gRootLen = strlen(gRoot);
    while (gRootLen > 1 && gRoot[gRootLen - 1] == '/') gRoot[--gRootLen] = 0;
}

// Resolves aPath (absolute, below the root, or relative to the current folder when that is the root) ignoring
// case. Components that don't exist in any case are kept as given (new files). Returns 1 if the result differs.
static int Resolve(const char *aPath, char *aOut, size_t aOutSize) {
    if (gRootLen == 0 || !aPath || !*aPath) return 0;
    char full[PATH_MAX];
    if (aPath[0] == '/') {
        if (strncmp(aPath, gRoot, gRootLen) != 0 || (aPath[gRootLen] != '/' && aPath[gRootLen] != 0)) return 0;
        strlcpy(full, aPath, sizeof full);
    } else {
        char cwd[PATH_MAX];
        if (!getcwd(cwd, sizeof cwd) || strncmp(cwd, gRoot, gRootLen) != 0) return 0;
        snprintf(full, sizeof full, "%s/%s", cwd, aPath);
    }
    // Start below the root, which exists as given
    char res[PATH_MAX];
    strlcpy(res, gRoot, sizeof res);
    const char *p = full + gRootLen;
    int changed = 0, missing = 0;
    while (*p) {
        while (*p == '/') p++;
        if (!*p) break;
        const char *e = strchr(p, '/');
        size_t n = e ? (size_t)(e - p) : strlen(p);
        char comp[NAME_MAX + 1];
        if (n > NAME_MAX) return 0;
        memcpy(comp, p, n);
        comp[n] = 0;
        p += n;
        size_t rl = strlen(res);
        if (rl + 1 + n >= sizeof res) return 0;
        if (!missing && strcmp(comp, ".") != 0 && strcmp(comp, "..") != 0) {
            char probe[PATH_MAX];
            snprintf(probe, sizeof probe, "%s/%s", res, comp);
            struct stat st;
            if (REAL(lstat)(probe, &st) != 0) {
                DIR *d = REAL(opendir)(res);
                int found = 0;
                if (d) {
                    struct dirent *de;
                    while ((de = readdir(d))) {
                        if (strcasecmp(de->d_name, comp) == 0) {
                            strlcpy(comp, de->d_name, sizeof comp);
                            found = 1;
                            changed = 1;
                            break;
                        }
                    }
                    closedir(d);
                }
                if (!found) missing = 1;
            }
        }
        res[rl] = '/';
        strlcpy(res + rl + 1, comp, sizeof res - rl - 1);
    }
    if (!changed) return 0;
    strlcpy(aOut, res, aOutSize);
    return 1;
}

int stat(const char *path, struct stat *buf) {
    int r = REAL(stat)(path, buf);
    if (r != 0 && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(stat)(f, buf); if (r != 0) errno = e; }
    }
    return r;
}

int lstat(const char *path, struct stat *buf) {
    int r = REAL(lstat)(path, buf);
    if (r != 0 && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(lstat)(f, buf); if (r != 0) errno = e; }
    }
    return r;
}

int access(const char *path, int mode) {
    int r = REAL(access)(path, mode);
    if (r != 0 && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(access)(f, mode); if (r != 0) errno = e; }
    }
    return r;
}

int open(const char *path, int flags, ...) {
    mode_t mode = 0;
    if (flags & O_CREAT) {
        va_list ap;
        va_start(ap, flags);
        mode = (mode_t)va_arg(ap, int);
        va_end(ap);
    }
    int r = REAL(open)(path, flags, mode);
    if (r < 0 && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(open)(f, flags, mode); if (r < 0) errno = e; }
    }
    return r;
}

DIR *opendir(const char *path) {
    DIR *r = REAL(opendir)(path);
    if (!r && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(opendir)(f); if (!r) errno = e; }
    }
    return r;
}

FILE *fopen(const char *path, const char *mode) {
    FILE *r = REAL(fopen)(path, mode);
    if (!r && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(fopen)(f, mode); if (!r) errno = e; }
    }
    return r;
}

#define WRAP_INT1(name, decl, args, argsFixed)                                                 \
    int name decl {                                                                            \
        int r = REAL(name) args;                                                               \
        if (r != 0 && errno == ENOENT) {                                                       \
            char f[PATH_MAX];                                                                  \
            if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(name) argsFixed; if (r != 0) errno = e; } \
        }                                                                                      \
        return r;                                                                              \
    }

WRAP_INT1(chdir, (const char *path), (path), (f))
WRAP_INT1(chmod, (const char *path, mode_t m), (path, m), (f, m))
WRAP_INT1(mkdir, (const char *path, mode_t m), (path, m), (f, m))
WRAP_INT1(rmdir, (const char *path), (path), (f))
WRAP_INT1(unlink, (const char *path), (path), (f))
WRAP_INT1(statfs, (const char *path, struct statfs *b), (path, b), (f, b))
WRAP_INT1(utime, (const char *path, const struct utimbuf *t), (path, t), (f, t))

ssize_t readlink(const char *path, char *buf, size_t size) {
    ssize_t r = REAL(readlink)(path, buf, size);
    if (r < 0 && errno == ENOENT) {
        char f[PATH_MAX];
        if (Resolve(path, f, sizeof f)) { int e = errno; r = REAL(readlink)(f, buf, size); if (r < 0) errno = e; }
    }
    return r;
}

int rename(const char *from, const char *to) {
    int r = REAL(rename)(from, to);
    if (r != 0 && errno == ENOENT) {
        char f1[PATH_MAX], f2[PATH_MAX];
        int c1 = Resolve(from, f1, sizeof f1), c2 = Resolve(to, f2, sizeof f2);
        if (c1 || c2) {
            int e = errno;
            r = REAL(rename)(c1 ? f1 : from, c2 ? f2 : to);
            if (r != 0) errno = e;
        }
    }
    return r;
}
