CC ?= gcc
CFLAGS ?= -Wall -Wextra -g
.PHONY: all clean check check-move check-signals
all: levels levels-stripped levels-static random fixed.so move protect.so signals
levels: levels.c
	$(CC) $(CFLAGS) -fno-builtin -o $@ $<
levels-stripped: levels
	cp $< $@
	strip $@
levels-static: levels.c
	$(CC) $(CFLAGS) -fno-builtin -static -o $@ $<
random: random.c
	$(CC) $(CFLAGS) -o $@ $<
fixed.so: fixed.c
	$(CC) $(CFLAGS) -shared -fPIC -o $@ $<
move: move.c
	$(CC) $(CFLAGS) -o $@ $<
protect.so: protect.c
	$(CC) $(CFLAGS) -shared -fPIC -o $@ $< -ldl
signals: signals.c
	$(CC) $(CFLAGS) -o $@ $<
check: check-move check-signals
check-move: move protect.so
	bash -o pipefail -c 'bash ../check/test-move.sh | diff -u ../check/move.expected -'
check-signals: signals
	bash ../check/test-signals.sh
clean:
	rm -f levels levels-stripped levels-static random fixed.so move protect.so signals
