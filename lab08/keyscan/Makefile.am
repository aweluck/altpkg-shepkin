bin_PROGRAMS = keyscan
keyscan_SOURCES = keyscan.c
AM_CFLAGS = -Wall -Wextra
TESTS = test-no-terminal.sh
EXTRA_DIST = $(TESTS)

.PHONY: git-clean
git-clean:
	git -C "$(srcdir)" clean -ndfX -- .
	git -C "$(srcdir)" clean -dfX -- .
