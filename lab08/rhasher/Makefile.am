bin_PROGRAMS = rhasher
rhasher_SOURCES = rhasher.c
AM_CFLAGS = -Wall -Wextra
AM_CPPFLAGS = $(RHASH_CFLAGS) $(READLINE_CFLAGS)
rhasher_LDADD = $(RHASH_LIBS) $(READLINE_LIBS)
TESTS = test-hashes.sh
EXTRA_DIST = $(TESTS)
