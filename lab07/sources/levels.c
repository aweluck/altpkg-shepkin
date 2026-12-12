#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>

static void work(void)
{
    char buffer[32];
    const char *text = "12345";
    int n = atoi(text);
    size_t length = strlen(text);
    int fd = open("/dev/null", O_WRONLY);
    if (fd < 0) { perror("open"); exit(1); }
    if (write(fd, text, length) != (ssize_t)length) { perror("write"); exit(1); }
    if (close(fd) < 0) { perror("close"); exit(1); }
    snprintf(buffer, sizeof buffer, "%d", n);
    puts(buffer);
}

int main(void)
{
    work();
    return 0;
}
