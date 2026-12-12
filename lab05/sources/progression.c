#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>

void progression(int first, int last, int step)
{
    unsigned long index = 0;
    for (long long value = first;
         step > 0 ? value <= last : value >= last;
         value += step) {
        printf("%s%lld", index ? " " : "", value);
        ++index;
    }
    if (index)
        putchar('\n');
}

int main(int argc, char **argv)
{
    if (argc == 1) {
        puts("Usage: progression [LAST | FIRST LAST [STEP]]");
        return 0;
    }
    if (argc > 4) {
        fputs("Too many arguments\n", stderr);
        return 2;
    }

    int args[] = {0, 0, 1};
    for (int i = 1; i < argc; ++i) {
        char *end;
        errno = 0;
        long value = strtol(argv[i], &end, 10);
        if (errno || end == argv[i] || *end ||
            value < INT_MIN || value > INT_MAX) {
            fprintf(stderr, "Invalid integer: %s\n", argv[i]);
            return 2;
        }
        args[argc == 2 ? 1 : i - 1] = (int)value;
    }
    if (argc < 4 && args[0] > args[1])
        args[2] = -1;
    if (args[2] == 0) {
        fputs("Step must be nonzero\n", stderr);
        return 2;
    }

    progression(args[0], args[1], args[2]);
    return 0;
}
