#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <string.h>

int unlink(const char *path)
{
    if (strstr(path, "protected")) {
        errno = EPERM;
        return -1;
    }
    int (*real_unlink)(const char *) = dlsym(RTLD_NEXT, "unlink");
    if (!real_unlink) {
        errno = ENOSYS;
        return -1;
    }
    return real_unlink(path);
}
