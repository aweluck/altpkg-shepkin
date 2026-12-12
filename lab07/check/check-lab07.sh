#!/bin/bash
set -u
export LC_ALL=C
base=$(cd "$(dirname "$0")/.." && pwd)
src=$base/sources
logs=$base/logs
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
pass=0 fail=0 skip=0
check() {
    local label=$1
    shift
    if "$@" >"$tmp/check.out" 2>&1; then
        printf 'PASS %s\n' "$label"
        pass=$((pass + 1))
    else
        printf 'FAIL %s\n' "$label"
        cat "$tmp/check.out"
        fail=$((fail + 1))
    fi
}
skip_check() {
    printf 'SKIP %s\n' "$1"
    skip=$((skip + 1))
}
streams() {
    strace /bin/true 2>true.trace || return 1
    strace /bin/ls >ls.stdout 2>ls.trace || return 1
    test "$(wc -l <ls.trace)" -gt "$(wc -l <true.trace)" &&
        grep -q '^execve(' ls.trace && ! grep -q '^execve(' ls.stdout
}
statistics() {
    strace -c /bin/ls >/dev/null 2>stats || return 1
    grep -Eq 'calls +errors syscall' stats &&
        grep -Eq '[0-9]+ +[0-9]+ total$' stats &&
        grep -q 'mmap' stats && grep -q 'close' stats
}
filters() {
    strace -e trace=file /bin/ls >/dev/null 2>file.trace || return 1
    strace -e access /bin/ls >/dev/null 2>access.trace || return 1
    strace -e access -P /etc/ld.so.preload /bin/ls >/dev/null 2>path.trace || return 1
    strace -z -e access -P /etc/ld.so.preload /bin/ls >/dev/null 2>success.trace || return 1
    local previous=1000000 count
    for trace in ls.trace file.trace access.trace path.trace success.trace; do
        count=$(wc -l <"$trace")
        printf '%s %s\n' "$trace" "$count"
        [ "$count" -lt "$previous" ] || return 1
        previous=$count
    done
}
fd_paths() {
    LC_ALL=ru_RU.utf8 strace -y /bin/ls >/dev/null 2>paths || return 1
    LC_ALL=ru_RU.utf8 strace /bin/ls >/dev/null 2>numeric || return 1
    grep -Eq 'close\([0-9]+<[^>]*libc\.so' paths &&
        grep -Eq 'close\([0-9]+<[^>]*locale' paths &&
        grep -Eq 'close\([0-9]+\)' numeric &&
        ! grep -qE 'close\([0-9]+<' numeric
}
length_environment() {
    strace -s 8 /bin/echo ABCDEFGHIJKLMNOPQRSTUVWXYZ >/dev/null 2>short || return 1
    strace -s 80 /bin/echo ABCDEFGHIJKLMNOPQRSTUVWXYZ >/dev/null 2>long || return 1
    env -i PATH=/usr/bin LAB07=example strace -v -e execve /bin/true 2>environment || return 1
    grep -q 'ABCDEFGH".*\.\.\.' short &&
        grep -q ABCDEFGHIJKLMNOPQRSTUVWXYZ long &&
        grep -Fq '["PATH=/usr/bin", "LAB07=example"]' environment
}
children() {
    local command='for i in 1 2 3 4 5; do /bin/ls >/dev/null; done'
    strace -o nochild sh -c "$command" || return 1
    strace -fo child sh -c "$command" || return 1
    strace -f -e execve -o execs sh -c "$command" || return 1
    [ "$(wc -l <child)" -ge "$((2 * $(wc -l <nochild)))" ] &&
        [ "$(grep -cE '^[0-9]+ ' child)" -eq "$(wc -l <child)" ] &&
        [ "$(grep -c 'execve(' execs)" -eq 6 ] &&
        [ "$(grep -c 'execve("/bin/ls"' execs)" -eq 5 ] &&
        grep -q SIGCHLD child
}
stacks() {
    strace -k -e write -o debug "$src/levels" || return 1
    strace -k -e write -o stripped "$src/levels-stripped" || return 1
    grep -Fq '(work+' debug && grep -Fq '(main+' debug &&
        grep -Fq 'levels-stripped()' stripped
}
levels() {
    strace -o syscalls "$src/levels" || return 1
    ltrace -o library "$src/levels" || return 1
    grep -q 'open(' library && grep -q 'write(' library &&
        grep -q 'atoi(' library && grep -q 'strlen(' library &&
        grep -q 'openat(.*"/dev/null"' syscalls && grep -q 'write(' syscalls &&
        ! grep -Eq 'atoi\(|strlen\(' syscalls
}
static_level() {
    file "$src/levels-static" >static.file || return 1
    ldd "$src/levels-static" >static.ldd 2>&1 || :
    ltrace "$src/levels-static" >static.trace 2>&1 || :
    grep -q 'statically linked' static.file &&
        grep -q 'not a dynamic executable' static.ldd &&
        ! grep -Eq 'atoi\(|strlen\(|puts\(' static.trace
}
attach_denied() {
    sleep 30 &
    local pid=$!
    timeout 3 strace -p "$pid" >attach.strace 2>&1
    gdb -q -batch -p "$pid" >attach.gdb 2>&1
    kill "$pid" 2>/dev/null || :
    wait "$pid" 2>/dev/null || :
    grep -q 'Operation not permitted' attach.strace &&
        grep -q 'Operation not permitted' attach.gdb
}
symbols() {
    nm -D "$src/random" >random.nm || return 1
    nm -D "$src/fixed.so" >fixed.nm || return 1
    grep -Eq ' U rand(@|$)' random.nm &&
        grep -Eq ' T rand$' fixed.nm
}
preload() {
    for i in 1 2 3; do
        "$src/random" lab07 || return 1
    done >normal
    for i in 1 2 3; do
        LD_PRELOAD="$src/fixed.so" "$src/random" lab07 || return 1
    done >fixed
    [ "$(sort -u normal | wc -l)" -eq 3 ] &&
        [ "$(sort -u fixed | wc -l)" -eq 1 ] &&
        [ "$(grep -cx 'lab07: 42 42 42' fixed)" -eq 3 ] &&
        ! cmp -s normal fixed
}
load_order() {
    LD_TRACE_LOADED_OBJECTS=1 LD_PRELOAD="$src/fixed.so" "$src/random" >objects || return 1
    LD_DEBUG=bindings LD_PRELOAD="$src/fixed.so" "$src/random" lab07 >/dev/null 2>binding || return 1
    awk '/fixed.so/ {f=NR} /libc.so/ {c=NR} END {exit !(f && c && f<c)}' objects &&
        grep -E 'binding file .*random.*fixed.so.*symbol.*rand' binding
}
build_evidence() {
    grep -q 'Executing(%check)' "$logs/gear-good.log" &&
        grep -q 'normal PASS' "$logs/gear-good.log" &&
        grep -q 'missing-handler PASS' "$logs/gear-good.log" &&
        grep -q 'Wrote:.*\.rpm' "$logs/gear-good.log"
}
negative_build_evidence() {
    grep -q 'normal FAIL' "$logs/gear-bad-reference.log" &&
        grep -q 'Bad exit status' "$logs/gear-bad-reference.log" &&
        grep -q 'normal PASS' "$logs/gear-restored.log" &&
        grep -q 'Wrote:.*\.rpm' "$logs/gear-restored.log"
}
dependency_evidence() {
    grep -q 'strace: command not found' "$logs/gear-no-strace.log" &&
        grep -q 'Bad exit status' "$logs/gear-no-strace.log" &&
        grep -q 'normal PASS' "$logs/gear-final.log" &&
        grep -q 'Wrote:.*\.rpm' "$logs/gear-final.log"
}
check '1 stdout/stderr and call counts' streams
check '1 summary statistics' statistics
check '1 monotonically decreasing filters' filters
check '1 descriptor paths and locale' fd_paths
check '1 string length and test environment' length_environment
check '2 child ratio, execve, PID and SIGCHLD' children
check '2 compile programs' make -C "$src" all
check '2 debug and stripped stacks' stacks
check '3 library and system calls' levels
check '3 static linking' static_level
if [ -r /sys/kernel/debug/tracing/available_tracers ]; then
    check '3 ftrace available tracers' grep -qw function /sys/kernel/debug/tracing/available_tracers
elif [ -r /sys/kernel/tracing/available_tracers ]; then
    check '3 ftrace available tracers' grep -qw function /sys/kernel/tracing/available_tracers
else
    skip_check '3 ftrace live (administrator resource)'
fi
check '3 saved ftrace evidence' grep -qw function "$logs/ftrace.log"
if [ "$(id -u)" -ne 0 ] && [ "$(cat /proc/sys/kernel/yama/ptrace_scope 2>/dev/null)" = 1 ]; then
    check '3 ptrace and gdb restriction' attach_denied
else
    skip_check '3 ptrace restriction (requires ordinary user and scope=1)'
fi
check '4 rand symbols' symbols
check '4 three normal and preloaded runs' preload
check '4 preload resolution order' load_order
if [ "$(id -u)" -eq 0 ]; then
    skip_check '5-6 permission and injection tests (ordinary user required)'
else
    check '5-6 move cases, errors, signals, protection and expected output' make -C "$src" check-move
fi
check '6 saved loader offset' grep -q 'read(3, "\\177ELF' "$logs/move-injection.log"
check '7 four signal tests and expected output' make -C "$src" check-signals
check '7 RPM spec check and dependency' grep -Eq '^BuildRequires:.*strace' "$base/specs/shepkin-tracing.spec"
check '7 successful RPM and check log' build_evidence
check '7 mutated reference and restored build' negative_build_evidence
check '7 missing dependency and final build' dependency_evidence
if [ -n "${LAB07_GEAR_DIR:-}" ] && [ -n "${LAB07_HASHER_DIR:-}" ] &&
   [ -n "${LAB07_APT_CONFIG:-}" ] && command -v gear-hsh >/dev/null; then
    check '7 live Hasher build' bash -c 'cd "$1" && gear-hsh --lazy --apt-config="$2" "$3"' _ "$LAB07_GEAR_DIR" "$LAB07_APT_CONFIG" "$LAB07_HASHER_DIR"
else
    skip_check '7 live Hasher build (configure LAB07_GEAR_DIR, LAB07_HASHER_DIR, LAB07_APT_CONFIG)'
fi
printf 'PASS=%d FAIL=%d SKIP=%d\n' "$pass" "$fail" "$skip"
[ "$fail" -eq 0 ]
