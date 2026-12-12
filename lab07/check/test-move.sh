#!/bin/bash
set -u
export LC_ALL=C
base=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'chmod -R u+rwX "$tmp"; rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
move=$base/sources/move
protect=$base/sources/protect.so
fail=0
run() {
    label=$1 expected=$2
    shift 2
    "$@" >"$label.out" 2>&1
    code=$?
    printf '%s exit=%s\n' "$label" "$code"
    cat "$label.out"
    if [ "$code" -ne "$expected" ]; then fail=1; fi
}
state() {
    if [ -e "$1" ]; then printf '%s exists\n' "$1"; else printf '%s absent\n' "$1"; fi
}
absent() { state "$1"; [ ! -e "$1" ] || fail=1; }
present() { state "$1"; [ -f "$1" ] || fail=1; }
printf 'original content\n' >reference
run arguments 2 "$move"
run missing 3 "$move" missing target
absent target
cp reference source
chmod 000 source
run unreadable 3 "$move" source target
chmod 600 source
present source
absent target
mkdir blocked
chmod 500 blocked
run unwritable 4 "$move" source blocked/target
chmod 700 blocked
present source
absent blocked/target
printf 'old target\n' >target
run success 0 "$move" source target
absent source
present target
cmp reference target || fail=1
rm target
cp reference source
strace -o baseline.trace -e read,write,close,unlink,openat "$move" source target
cat baseline.trace >&2
rm target
cp reference source
run read_error 5 strace -o read.trace -e inject=read:error=EIO:when=2 "$move" source target
present source
absent target
run write_error 6 strace -o write.trace -e inject=write:error=ENOSPC:when=1 "$move" source target
present source
absent target
run close_error 7 strace -o close.trace -e inject=close:error=EIO:when=3 "$move" source target
present source
absent target
run unlink_error 9 strace -o unlink.trace -e inject=unlink:error=EPERM:when=1 "$move" source target
present source
present target
cmp source target || fail=1
rm target
cp reference protected-source
run protected 9 env LD_PRELOAD="$protect" "$move" protected-source target
present protected-source
present target
cmp protected-source target || fail=1
rm target
run unprotected 0 env LD_PRELOAD="$protect" "$move" source target
absent source
present target
cmp reference target || fail=1
rm target
cp reference source
run zero_write 6 strace -o zero.trace -e inject=write:retval=0:when=1 "$move" source target
present source
absent target
for trace in read write close unlink zero; do
    grep INJECTED "$trace.trace" >&2 || fail=1
done
dd if=/dev/zero of=large bs=4096 count=3 status=none
cp large source
run one_signal 0 strace -o once.trace -e inject=write:signal=SIGCONT:when=1 "$move" source target
cmp large target || fail=1
rm target
cp large source
run repeated_signal 0 strace -o repeat.trace -e inject=write:signal=SIGCONT:when=1+ "$move" source target
cmp large target || fail=1
printf 'once=%s repeated=%s\n' "$(grep -c 'SIGCONT.*si_signo' once.trace)" "$(grep -c 'SIGCONT.*si_signo' repeat.trace)"
[ "$(grep -c 'SIGCONT.*si_signo' once.trace)" -eq 1 ] || fail=1
[ "$(grep -c 'SIGCONT.*si_signo' repeat.trace)" -eq 3 ] || fail=1
exit "$fail"
