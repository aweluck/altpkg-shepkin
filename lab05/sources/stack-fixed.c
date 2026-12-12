#include <stdio.h>

static void remember(int *target, int *scratch)
{
    int *previous = scratch;
    *target = 10;
    *previous = 20;
}

static void update(int *target)
{
    int *pointer = target;
    *pointer = *target + 5;
}

static int calculate(void)
{
    int total = 0;
    int scratch = 0;
    remember(&total, &scratch);
    update(&total);
    return total;
}

int main(void)
{
    printf("total=%d\n", calculate());
    return 0;
}
