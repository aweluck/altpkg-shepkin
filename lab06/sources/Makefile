CC ?= gcc
CFLAGS ?= -O2 -g -Wall -Wextra
PREFIX ?= /usr
BINDIR ?= $(PREFIX)/bin
PROGRAMS = shepkin-regex-find shepkin-regex-replace

.PHONY: all leak check check-search check-replace install clean
all: $(PROGRAMS)

shepkin-regex-find: regex-find.c
	$(CC) $(CPPFLAGS) $(CFLAGS) $(LDFLAGS) -o $@ $<

shepkin-regex-replace: regex-replace.c
	$(CC) $(CPPFLAGS) $(CFLAGS) $(LDFLAGS) -o $@ $<

leak: regex-find-leak
regex-find-leak: regex-find.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -DLEAK_TEST $(LDFLAGS) -o $@ $<

check-search: shepkin-regex-find
	bash ../check/program-tests.sh search "$(CURDIR)"

check-replace: shepkin-regex-replace
	bash ../check/program-tests.sh replace "$(CURDIR)"

check: check-search check-replace

install: all
	install -d "$(DESTDIR)$(BINDIR)"
	install -m 755 $(PROGRAMS) "$(DESTDIR)$(BINDIR)/"

clean:
	rm -f $(PROGRAMS) regex-find-leak
