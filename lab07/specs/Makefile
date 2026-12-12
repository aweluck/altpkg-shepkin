CC ?= gcc
CFLAGS ?= -Wall -Wextra -g
.PHONY: all check clean
all: signals
signals: signals.c
	$(CC) $(CFLAGS) -o $@ $<
check: signals
	bash ../check/test-signals.sh
clean:
	rm -f signals
