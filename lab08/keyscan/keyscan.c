#include <ncurses.h>
#include <stdio.h>
#include <unistd.h>

#ifdef HAVE_CONFIG_H
#include "config.h"
#endif
#ifndef WINDOW_MARGIN
#define WINDOW_MARGIN 2
#endif
#ifndef PACKAGE_NAME
#define PACKAGE_NAME "keyscan"
#define PACKAGE_VERSION "0.1"
#define PACKAGE_BUGREPORT "shepkin@altlinux.org"
#endif

int main(void)
{
    if (!isatty(STDIN_FILENO)) {
        fprintf(stderr, "keyscan: standard input is not a terminal\n");
        return 1;
    }

    initscr();
    cbreak();
    noecho();
    if (LINES <= 2 * WINDOW_MARGIN + 5 || COLS <= 2 * WINDOW_MARGIN + 10) {
        endwin();
        fprintf(stderr, "keyscan: terminal is too small\n");
        return 1;
    }
    WINDOW *window = newwin(LINES - 2 * WINDOW_MARGIN,
                            COLS - 2 * WINDOW_MARGIN,
                            WINDOW_MARGIN, WINDOW_MARGIN);
    if (!window) {
        endwin();
        return 1;
    }
#ifdef RECOGNIZE_KEYS
    keypad(window, TRUE);
#else
    keypad(window, FALSE);
#endif
    box(window, 0, 0);
    mvwprintw(window, 1, 2, "%s %s", PACKAGE_NAME, PACKAGE_VERSION);
    mvwprintw(window, 2, 2, "%s", PACKAGE_BUGREPORT);
    mvwprintw(window, 3, 2, "Margin: %d; press a key (Esc to exit)", WINDOW_MARGIN);
    wrefresh(window);
    int key;
    while ((key = wgetch(window)) != ERR) {
        if (key == 27)
            break;
        wmove(window, 4, 2);
        wclrtoeol(window);
        mvwprintw(window, 4, 2, "Code: %d Name: %s", key, keyname(key));
        box(window, 0, 0);
        wrefresh(window);
    }
    delwin(window);
    endwin();
    return 0;
}
