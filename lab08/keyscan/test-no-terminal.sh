#!/bin/sh
expected='keyscan: standard input is not a terminal'
output=$(./keyscan </dev/null 2>&1)
status=$?
printf '%s\n' "$output"
test "$status" -ne 0 && test "$output" = "$expected"
