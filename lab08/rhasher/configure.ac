AC_PREREQ([2.71])
AC_INIT([rhasher], [0.1], [shepkin@altlinux.org])
AC_CONFIG_SRCDIR([rhasher.c])
AC_CONFIG_HEADERS([config.h])
AM_INIT_AUTOMAKE([foreign])
AC_PROG_CC
AC_USE_SYSTEM_EXTENSIONS
PKG_PROG_PKG_CONFIG
PKG_CHECK_MODULES([RHASH], [librhash], [], [
    RHASH_CFLAGS=""
    RHASH_LIBS="-lrhash"
    AC_MSG_NOTICE([librhash.pc unavailable; probing compiler and linker])
])
save_LIBS=$LIBS
save_CPPFLAGS=$CPPFLAGS
CPPFLAGS="$CPPFLAGS $RHASH_CFLAGS"
AC_CHECK_HEADER([rhash.h], [], [AC_MSG_ERROR([librhash headers are required])])
AC_CHECK_LIB([rhash], [rhash_msg], [], [AC_MSG_ERROR([librhash is required])])
LIBS=$save_LIBS
CPPFLAGS=$save_CPPFLAGS
AC_ARG_ENABLE([readline],
    [AS_HELP_STRING([--disable-readline], [use getline even if readline is installed])],
    [], [enable_readline=auto])
AS_CASE([$enable_readline], [auto|yes|no], [], [AC_MSG_ERROR([invalid readline option])])
AS_IF([test "x$enable_readline" != xno], [
    PKG_CHECK_MODULES([READLINE], [readline], [
        AC_DEFINE([HAVE_READLINE], [1], [Use readline for terminal input])
    ], [
        AS_IF([test "x$enable_readline" = xyes], [AC_MSG_ERROR([readline requested but absent])])
        READLINE_CFLAGS=""
        READLINE_LIBS=""
        AC_MSG_NOTICE([readline unavailable; using getline])
    ])
], [READLINE_CFLAGS=""; READLINE_LIBS=""])
AC_SUBST([RHASH_CFLAGS])
AC_SUBST([RHASH_LIBS])
AC_SUBST([READLINE_CFLAGS])
AC_SUBST([READLINE_LIBS])
AC_CONFIG_FILES([Makefile])
AC_OUTPUT
