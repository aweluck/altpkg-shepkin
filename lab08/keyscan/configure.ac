AC_PREREQ([2.71])
AC_INIT([keyscan], [0.1], [shepkin@altlinux.org])
AC_CONFIG_SRCDIR([keyscan.c])
AC_CONFIG_HEADERS([config.h])
AM_INIT_AUTOMAKE([foreign])
AC_PROG_CC
AC_CHECK_LIB([ncursesw], [initscr], [], [AC_MSG_ERROR([ncursesw is required])])
AC_CHECK_LIB([lab08_missing], [lab08_missing_function])
AC_CHECK_HEADERS([unistd.h stdio.h])
AC_CHECK_HEADER([ncurses.h], [], [AC_MSG_ERROR([ncurses.h is required])])
AC_ARG_ENABLE([functional-keys],
    [AS_HELP_STRING([--disable-functional-keys], [disable recognition of function keys])],
    [], [enable_functional_keys=yes])
AS_CASE([$enable_functional_keys],
    [yes], [AC_DEFINE([RECOGNIZE_KEYS], [1], [Recognize function keys])],
    [no], [], [AC_MSG_ERROR([functional-keys must be yes or no])])
AC_ARG_ENABLE([margin],
    [AS_HELP_STRING([--enable-margin=N], [window margin in characters (default 2)])],
    [], [enable_margin=2])
AS_CASE([$enable_margin], [0|1|2|3|4|5|6|7|8|9], [],
    [AC_MSG_ERROR([margin must be an integer from 0 to 9])])
AC_DEFINE_UNQUOTED([WINDOW_MARGIN], [$enable_margin], [Window margin])
AC_CONFIG_FILES([Makefile])
AC_OUTPUT
