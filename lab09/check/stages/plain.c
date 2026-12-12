#include <stdio.h>

int main(void)
{
    const int counts[] = {1, 2, 4, 5, 11, 12, 14, 21, 22, 25};

    puts("Welcome to the file counter.");
    puts("Counting files.");
    puts("Ready.");
    for (unsigned int i = 0; i < sizeof(counts) / sizeof(counts[0]); ++i)
        printf("Count: %d file(s)\n", counts[i]);
    return 0;
}
