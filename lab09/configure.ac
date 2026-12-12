AC_PREREQ([2.71])
AC_INIT([shepkin-i18n], [0.1], [shepkin@altlinux.org])
AC_CONFIG_SRCDIR([src/counter.c])
AC_CONFIG_HEADERS([config.h])
AC_CONFIG_AUX_DIR([build-aux])
AC_CONFIG_MACRO_DIRS([m4])
AM_INIT_AUTOMAKE([foreign])
AC_PROG_CC

ALL_LINGUAS="ru"
AM_GNU_GETTEXT([external])
AM_GNU_GETTEXT_REQUIRE_VERSION([0.21])

AC_ARG_ENABLE([summary],
    [AS_HELP_STRING([--disable-summary], [omit the final summary line])],
    [], [enable_summary=yes])
AS_IF([test "x$enable_summary" = xyes],
    [AC_DEFINE([ENABLE_SUMMARY], [1], [Print a final summary line])],
    [AS_IF([test "x$enable_summary" != xno],
        [AC_MSG_ERROR([summary must be yes or no])])])

AC_CONFIG_FILES([Makefile src/Makefile po/Makefile.in])
AC_OUTPUT
