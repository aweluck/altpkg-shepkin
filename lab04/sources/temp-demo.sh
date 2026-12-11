#!/bin/bash

mode=${1:-normal}
case "$mode" in
    normal|error) ;;
    *) echo "Use: temp-demo.sh [normal|error] [wait]" >&2; exit 2 ;;
esac

temp=$(mktemp) || exit 1
cleanup() {
    local status=$?
    rm -f -- "$temp"
    return "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'File: %s\nPID: %s\n' "$temp" "$$"
printf '%s\n' alpha beta gamma > "$temp"
wc -l < "$temp"

if [[ ${2-} == wait ]]; then
    read -r -p 'Press Enter to continue: ' answer
fi
if [[ $mode == error ]]; then
    echo 'Requested error' >&2
    exit 7
fi
