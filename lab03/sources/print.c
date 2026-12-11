#include <stdio.h>
#include "project.h"

void print_argument(const char *argument)
{
    printf("%u: %s\n", ++counter, argument);
}

void print_help(void)
{
    fprintf(stderr, "shepkin %s\nUsage: shepkin ARG [ARG ...]\n",
            PROJECT_VERSION);
}
