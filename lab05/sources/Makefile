CC ?= gcc
BUILD ?= build
GDB = gdb -nx --batch --quiet

.PHONY: all debug conditional range extract check clean

all: $(BUILD)/progression-normal $(BUILD)/progression-debug $(BUILD)/progression-opt \
     $(BUILD)/progression.o $(BUILD)/libprogression.so $(BUILD)/stack-fixed

$(BUILD):
	mkdir -p "$@"

$(BUILD)/progression-normal: progression.c | $(BUILD)
	$(CC) -o "$@" "$<"

$(BUILD)/progression-debug: progression.c | $(BUILD)
	$(CC) -O0 -g -o "$@" "$<"

$(BUILD)/progression-opt: progression.c | $(BUILD)
	$(CC) -O2 -g -o "$@" "$<"

$(BUILD)/progression.o: progression.c | $(BUILD)
	$(CC) -fPIC -c -o "$@" "$<"

$(BUILD)/libprogression.so: $(BUILD)/progression.o
	$(CC) -shared -o "$@" "$<"

$(BUILD)/stack-fixed: stack-fixed.c | $(BUILD)
	$(CC) -O0 -g -Wall -Wextra -o "$@" "$<"

debug: $(BUILD)/progression-debug

conditional: debug
	$(GDB) -x ../gdb/conditional.gdb "$(BUILD)/progression-debug" > "$(BUILD)/conditional.log" 2>&1

range: debug
	$(GDB) -x ../gdb/range.gdb "$(BUILD)/progression-debug" > "$(BUILD)/range.log" 2>&1

extract: conditional range
	grep '^DATA ' "$(BUILD)/conditional.log" > "$(BUILD)/conditional.actual"
	grep '^DATA ' "$(BUILD)/range.log" > "$(BUILD)/range.actual"

check: extract
	diff -u ../check/conditional.expected "$(BUILD)/conditional.actual"
	diff -u ../check/range.expected "$(BUILD)/range.actual"

clean:
	rm -f "$(BUILD)"/progression-normal "$(BUILD)"/progression-debug "$(BUILD)"/progression-opt
	rm -f "$(BUILD)"/progression.o "$(BUILD)"/libprogression.so "$(BUILD)"/stack-fixed
	rm -f "$(BUILD)"/conditional.log "$(BUILD)"/range.log "$(BUILD)"/conditional.actual "$(BUILD)"/range.actual
