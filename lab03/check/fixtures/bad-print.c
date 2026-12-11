#include <stdio.h>
#include "project.h"

void print_argument(const char *argument)
{
    printf("%u: %s\n", ++counter, argument);
}

