#include <stdio.h>
#include "project.h"

int main(int argc, char *argv[])
{
    if (argc == 1) {
        print_help();
        return 0;
    }

    counter = 0;
    puts("BEGIN (changed)");
    for (int i = 1; i < argc; ++i)
        print_argument(argv[i]);
    puts("END");
    return 0;
}

