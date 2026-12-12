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

static int validate_replacement(const char *replacement, size_t groups)
{
    for (size_t i = 0; replacement[i] != '\0'; ++i) {
        if (replacement[i] != '\\')
            continue;
        char next = replacement[++i];
        if (next == '\0') {
            fputs("Incomplete escape in replacement\n", stderr);
            return 0;
        }
        if (next >= '0' && next <= '9' && (size_t)(next - '0') > groups) {
            fprintf(stderr, "Invalid capture reference: \\%c\n", next);
            return 0;
        }
    }
    return 1;
}

static void print_capture(const char *input, regmatch_t match, int index, int color)
{
    static const int colors[] = {0, 31, 32, 33, 34, 35, 36, 91, 92, 93};
    if (match.rm_so < 0)
        return;
    if (color && index > 0)
        printf("\033[%dm", colors[index]);
    fwrite(input + match.rm_so, 1, (size_t)(match.rm_eo - match.rm_so), stdout);
    if (color && index > 0)
        fputs("\033[0m", stdout);
}

int main(int argc, char **argv)
{
    setlocale(LC_ALL, "");
    int color = argc == 5 && strcmp(argv[1], "--color") == 0;
    if (argc != 4 && !color) {
        fprintf(stderr, "Usage: %s [--color] REGEX REPLACEMENT STRING\n", argv[0]);
        return 2;
    }
    const char *pattern = argv[1 + color];
    const char *replacement = argv[2 + color];
    const char *input = argv[3 + color];

    regex_t regex;
    int error = regcomp(&regex, pattern, REG_EXTENDED);
    if (error != 0) {
        regex_error(error, &regex);
        return 2;
    }
    if (!validate_replacement(replacement, regex.re_nsub)) {
        regfree(&regex);
        return 2;
    }

    regmatch_t matches[10];
    size_t count = regex.re_nsub < 9 ? regex.re_nsub + 1 : 10;
    error = regexec(&regex, input, count, matches, 0);
    if (error == REG_NOMATCH) {
        puts(input);
        regfree(&regex);
        return ferror(stdout) ? 2 : 0;
    }
    if (error != 0) {
        regex_error(error, &regex);
        regfree(&regex);
        return 2;
    }

    fwrite(input, 1, (size_t)matches[0].rm_so, stdout);
    for (size_t i = 0; replacement[i] != '\0'; ++i) {
        char c = replacement[i];
        if (c == '&') {
            print_capture(input, matches[0], 0, color);
        } else if (c == '\\') {
            c = replacement[++i];
            if (c >= '0' && c <= '9')
                print_capture(input, matches[c - '0'], c - '0', color);
            else if (c == 'n')
                putchar('\n');
            else if (c == 't')
                putchar('\t');
            else
                putchar(c);
        } else {
            putchar(c);
        }
    }
    puts(input + matches[0].rm_eo);
    regfree(&regex);
    return ferror(stdout) ? 2 : 0;
}
