#!/bin/bash
set -u
export LC_ALL=C
base=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
program=$base/sources/signals
fail=0
run() {
    label=$1 expected=$2
    shift 2
    strace -o "$label.trace" "$@" "$program"
    code=$?
    cp output.log "$label.actual"
    if [ "$label" = missing-handler ]; then
        grep '+++ killed by SIGUSR1 +++' "$label.trace" >>"$label.actual" || fail=1
    fi
    if [ "$code" -eq "$expected" ] && diff -u "$base/check/$label.expected" "$label.actual"; then
        printf '%s PASS exit=%s\n' "$label" "$code"
    else
        printf '%s FAIL exit=%s expected=%s\n' "$label" "$code" "$expected"
        fail=1
    fi
    cat "$label.actual"
    grep INJECTED "$label.trace" || :
}
run normal 0
run read-error 0 -e inject=read:error=EIO:when=2
run signals 0 -e inject=read:retval=0:signal=SIGUSR1:when=2 -e inject=getpid:signal=SIGUSR2:when=1+
run missing-handler 138 -e inject=rt_sigaction:error=EINVAL:when=1 -e inject=read:signal=SIGUSR1:when=2
exit "$fail"
