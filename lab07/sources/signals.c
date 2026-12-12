#define _POSIX_C_SOURCE 200809L
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static int logfd;
static volatile sig_atomic_t count;

static void handler(int signal_number)
{
    if (signal_number == SIGUSR1) {
        (void)write(logfd, "SIGUSR1\n", 8);
    } else {
        (void)write(logfd, "SIGUSR2\n", 8);
        if (++count == 2) {
            (void)write(logfd, "Stopped\n", 8);
            _exit(0);
        }
    }
}

int main(void)
{
    struct sigaction action = {0};
    char byte;
    logfd = open("output.log", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (logfd < 0) return 1;
    action.sa_handler = handler;
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGUSR1, &action, NULL) < 0)
        dprintf(logfd, "SIGUSR1 handler failed\n");
    if (sigaction(SIGUSR2, &action, NULL) < 0)
        dprintf(logfd, "SIGUSR2 handler failed\n");
    for (int i = 1; i <= 3; i++) {
        dprintf(logfd, "Iteration %d\n", i);
        int fd = open("data", O_RDWR | O_CREAT | O_TRUNC, 0600);
        if (fd < 0) return 2;
        if (write(fd, "A", 1) != 1) return 3;
        if (lseek(fd, 0, SEEK_SET) < 0) return 4;
        ssize_t n = read(fd, &byte, 1);
        dprintf(logfd, "read=%zd\n", n);
        if (close(fd) < 0) return 5;
        (void)getpid();
    }
    dprintf(logfd, "Completed\n");
    return close(logfd) == 0 ? 0 : 6;
}
