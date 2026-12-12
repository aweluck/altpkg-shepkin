#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    char buffer[4096];
    struct stat source_stat, target_stat;
    int source, target, result = 0;
    ssize_t count;

    if (argc != 3) {
        fprintf(stderr, "Usage: move SOURCE TARGET\n");
        return 2;
    }
    source = open(argv[1], O_RDONLY);
    if (source < 0) { perror("open source"); return 3; }
    if (fstat(source, &source_stat) < 0) {
        perror("stat source"); result = 4; goto close_source;
    }
    target = open(argv[2], O_WRONLY | O_CREAT, 0666);
    if (target < 0) {
        perror("open target"); result = 4; goto close_source;
    }
    if (fstat(target, &target_stat) < 0) {
        perror("stat target"); result = 4; goto cleanup;
    }
    if (source_stat.st_dev == target_stat.st_dev &&
        source_stat.st_ino == target_stat.st_ino) {
        errno = EINVAL;
        perror("same file");
        result = 4;
        if (close(target) < 0) perror("close target");
        goto close_source;
    }
    if (ftruncate(target, 0) < 0) {
        perror("truncate target"); result = 4; goto cleanup;
    }
    for (;;) {
        count = read(source, buffer, sizeof buffer);
        if (count < 0) {
            if (errno == EINTR) continue;
            perror("read"); result = 5; break;
        }
        if (count == 0) break;
        ssize_t offset = 0;
        while (offset < count) {
            ssize_t written = write(target, buffer + offset, count - offset);
            if (written < 0 && errno == EINTR) continue;
            if (written <= 0) {
                if (written == 0) errno = EIO;
                perror("write"); result = 6; break;
            }
            offset += written;
        }
        if (result != 0) break;
    }
cleanup:
    if (close(target) < 0) {
        perror("close target");
        if (result == 0) result = 7;
    }
    if (close(source) < 0) {
        perror("close source");
        if (result == 0) result = 8;
    }
    if (result != 0) {
        if (unlink(argv[2]) < 0) perror("cleanup target");
        return result;
    }
    if (unlink(argv[1]) < 0) { perror("unlink source"); return 9; }
    return 0;

close_source:
    if (close(source) < 0) perror("close source");
    return result;
}
