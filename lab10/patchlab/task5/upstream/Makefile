CC ?= cc
CFLAGS ?= -O2
PREFIX ?= /usr

all: shepkin-patchdemo

shepkin-patchdemo: main.c message.h
	$(CC) $(CPPFLAGS) $(CFLAGS) $(LDFLAGS) -o $@ main.c

install: shepkin-patchdemo
	install -Dm755 shepkin-patchdemo $(DESTDIR)$(PREFIX)/bin/shepkin-patchdemo

clean:
	rm -f shepkin-patchdemo
