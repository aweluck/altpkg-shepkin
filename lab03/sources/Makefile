CC = gcc
CFLAGS = -Wall
LDLIBS =
ARFLAGS = rvU

OBJECTS = main.o print.o counter.o
PIC_OBJECTS = print.pic.o counter.pic.o
PROGRAMS = shepkin shepkin-static shepkin-shared
LIBRARIES = libshepkin.a libshepkin.so
RESULTS = $(foreach program,$(PROGRAMS),$(addprefix $(program).,help.out one.out three.out))

.PHONY: all clean distclean run-shared test test-built
all: $(PROGRAMS)

shepkin: $(OBJECTS)
	$(CC) $(LDFLAGS) -o $@ $^ $(LDLIBS)

shepkin-static: main.o libshepkin.a
	$(CC) $(LDFLAGS) -o $@ $< -L. -l:libshepkin.a $(LDLIBS)

shepkin-shared: main.o libshepkin.so
	$(CC) $(LDFLAGS) -o $@ $< -L. -lshepkin $(LDLIBS)

%.o: %.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@

%.pic.o: %.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -fPIC -c $< -o $@

$(OBJECTS) $(PIC_OBJECTS): project.h

.SECONDARY: print.o counter.o
.NOTPARALLEL: libshepkin.a
libshepkin.a: libshepkin.a(print.o) libshepkin.a(counter.o)
	ranlib $@

libshepkin.so: $(PIC_OBJECTS)
	$(CC) $(LDFLAGS) -shared -Wl,-soname,$@ -o $@ $^ $(LDLIBS)

run-shared: shepkin-shared
	LD_LIBRARY_PATH="$(CURDIR)" ./shepkin-shared $(ARGS)

test: all
	$(MAKE) test-built

test-built:
	@set -e; for program in $(PROGRAMS); do \
	    LD_LIBRARY_PATH="$(CURDIR)" ./$$program > $$program.help.out 2>&1; \
	    LD_LIBRARY_PATH="$(CURDIR)" ./$$program red > $$program.one.out 2>&1; \
	    LD_LIBRARY_PATH="$(CURDIR)" ./$$program red green blue > $$program.three.out 2>&1; \
	done
	@set -e; for mode in help one three; do \
	    cmp shepkin.$$mode.out shepkin-static.$$mode.out; \
	    cmp shepkin.$$mode.out shepkin-shared.$$mode.out; \
	    cmp shepkin-static.$$mode.out shepkin-shared.$$mode.out; \
	done

clean:
	$(RM) $(OBJECTS) $(PIC_OBJECTS)

distclean: clean
	$(RM) $(PROGRAMS) $(LIBRARIES) $(RESULTS) single traced

