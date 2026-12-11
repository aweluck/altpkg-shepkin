#define _POSIX_C_SOURCE 200809L
#include <curses.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Usage: Show FILE\n");
        return EXIT_FAILURE;
    }

    FILE *input = fopen(argv[1], "r");
    if (!input) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    char **lines = NULL;
    size_t count = 0;
    char *line = NULL;
    size_t capacity = 0;
    int status = EXIT_FAILURE;
    while (getline(&line, &capacity, input) >= 0) {
        if (count == SIZE_MAX / sizeof(*lines))
            break;
        char **next = realloc(lines, (count + 1) * sizeof(*lines));
        if (!next)
            break;
        lines = next;
        line[strcspn(line, "\r\n")] = '\0';
        lines[count++] = line;
        line = NULL;
        capacity = 0;
    }
    int at_end = feof(input);
    fclose(input);
    free(line);
    if (!at_end) {
        fprintf(stderr, "Cannot read %s\n", argv[1]);
        goto cleanup;
    }

    initscr();
    noecho();
    cbreak();
    int height = LINES - 1;
    int width = COLS;
    WINDOW *body = height > 0 ? newwin(height, width, 1, 0) : NULL;
    if (!body) {
        endwin();
        fprintf(stderr, "Cannot create the viewing window\n");
        goto cleanup;
    }
    keypad(body, TRUE);
    addnstr(argv[1], width);
    refresh();

    size_t first = 0;
    int key;
    do {
        werase(body);
        for (int row = 0; row < height && first + row < count; ++row) {
            const char *content = lines[first + row];
            wmove(body, row, 0);
            for (int column = 0; column < width && *content; ++column) {
                unsigned char ch = *content++;
                waddch(body, ch < ' ' || ch == 127 ? ' ' : ch);
            }
        }
        wrefresh(body);
        key = wgetch(body);
        if (key == ' ' && count - first > (size_t)height)
            first += (size_t)height;
    } while (key != 'q' && key != ERR);

    delwin(body);
    endwin();
    status = key == 'q' ? EXIT_SUCCESS : EXIT_FAILURE;

cleanup:
    for (size_t i = 0; i < count; ++i)
        free(lines[i]);
    free(lines);
    return status;
}
