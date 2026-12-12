#define _POSIX_C_SOURCE 200809L
#include <locale.h>
#include <regex.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void regex_error(int error, const regex_t *regex)
{
    char message[256];
    regerror(error, regex, message, sizeof(message));
    fprintf(stderr, "%s\n", message);
}

int main(int argc, char **argv)
{
    setlocale(LC_ALL, "");
    int captures = argc == 3 && strcmp(argv[1], "--captures") == 0;
    if (argc != 2 && !captures) {
        fprintf(stderr, "Usage: %s [--captures] REGEX\n", argv[0]);
        return 2;
    }

    regex_t regex;
    int error = regcomp(&regex, argv[captures ? 2 : 1], REG_EXTENDED);
    if (error != 0) {
        regex_error(error, &regex);
        return 2;
    }

    size_t count = captures ? regex.re_nsub + 1 : 1;
    regmatch_t *matches = calloc(count, sizeof(*matches));
    if (matches == NULL) {
        perror("calloc");
        regfree(&regex);
        return 2;
    }

    char *line = NULL;
    size_t capacity = 0;
    ssize_t length;
    int result = 1;
    while ((length = getline(&line, &capacity, stdin)) != -1) {
        if (length > 0 && line[length - 1] == '\n')
            line[length - 1] = '\0';

        error = regexec(&regex, line, count, matches, 0);
        if (error == 0) {
            puts(line);
            result = 0;
            if (captures) {
                for (size_t i = 1; i < count; ++i) {
                    regoff_t start = matches[i].rm_so;
                    regoff_t end = matches[i].rm_eo;
                    printf("capture\t%zu\t%d\t%d\t", i, (int)start, (int)end);
                    if (start >= 0)
                        fwrite(line + start, 1, (size_t)(end - start), stdout);
                    putchar('\n');
                }
            }
        } else if (error != REG_NOMATCH) {
            regex_error(error, &regex);
            result = 2;
            break;
        }
#ifdef LEAK_TEST
        /* Experimental version: lose the allocated getline buffer. */
        line = NULL;
        capacity = 0;
#endif
    }

    if (ferror(stdin) || ferror(stdout)) {
        perror("I/O");
        result = 2;
    }
    free(line);
    free(matches);
    regfree(&regex);
    return result;
}
