#ifndef PROJECT_H
#define PROJECT_H

#define PROJECT_VERSION "1.0"

extern unsigned int counter;

void print_argument(const char *argument);
void print_help(void);

#include <stdio.h>

void print_help(void)
{
    fprintf(stderr, "shepkin %s\nUsage: shepkin ARG [ARG ...]\n",
            PROJECT_VERSION);
}

#endif

