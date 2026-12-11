CC = gcc
CFLAGS ?= -O2 -g -Wall -Wextra
LDLIBS = -lncurses

Show: Show.o
	$(CC) $(LDFLAGS) -o $@ $^ $(LDLIBS)

Show.o: Show.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c -o $@ $<

.PHONY: clean
clean:
	$(RM) Show Show.o
