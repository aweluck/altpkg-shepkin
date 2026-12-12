#!/bin/bash
set -uo pipefail
export LC_ALL=C

root=$(cd -- "$(dirname -- "$0")/.." && pwd) || exit 2
scratch=$(mktemp -d) || exit 2
trap 'rm -rf -- "$scratch"' EXIT
cd "$root/sources" || exit 2

passed=0
failed=0
skipped=0
build="$scratch/build"
normal="$build/progression-normal"
debug="$build/progression-debug"
optimized="$build/progression-opt"
first="$HOME/.tmp/.private/shepkin-lab05"
second="$HOME/.tmp/.private/shepkin-lab05-remote"

check() {
    local name=$1
    shift
    if "$@" > "$scratch/current.log" 2>&1; then
        printf 'PASS %s\n' "$name"
        ((passed += 1))
    else
        printf 'FAIL %s\n' "$name"
        sed 's/^/     /' "$scratch/current.log"
        ((failed += 1))
    fi
}

skip() {
    printf 'SKIP %s (%s)\n' "$1" "$2"
    ((skipped += 1))
}

elf_types() {
    file "$build/progression.o" | grep -E ' relocatable([, ]|$)' || return
    readelf -h "$build/progression.o" | grep -q 'Type:.*REL ' || return
    file "$build/libprogression.so" | grep -q ' shared object' || return
    readelf -h "$build/libprogression.so" | grep -q 'Type:.*DYN ' || return
    file "$debug" | grep -q ' executable' || return
    readelf -h "$debug" | grep -Eq 'Type:.*(EXEC|DYN) ' || return
    readelf -Wl "$debug" | grep '^[[:space:]]*INTERP '
}

headers() {
    local segments sections actual_segments actual_sections
    readelf -h "$debug" > "$scratch/header" || return
    readelf -Wl "$debug" > "$scratch/segments" || return
    readelf -WS "$debug" > "$scratch/sections" || return
    segments=$(awk '/Number of program headers:/{print $NF}' "$scratch/header")
    sections=$(awk '/Number of section headers:/{print $NF}' "$scratch/header")
    actual_segments=$(grep -Ec '^[[:space:]]+[A-Z_]+ +0x' "$scratch/segments")
    actual_sections=$(grep -Ec '^[[:space:]]*\[[[:space:]]*[0-9]+\]' "$scratch/sections")
    printf 'Program headers %s/%s; section headers %s/%s\n' "$segments" "$actual_segments" "$sections" "$actual_sections"
    [[ $segments == "$actual_segments" && $sections == "$actual_sections" ]]
}

build_id() {
    local file_id readelf_id
    file_id=$(file "$debug" | sed -n 's/.*BuildID\[[^]]*\]=\([0-9a-f]*\).*/\1/p')
    readelf_id=$(readelf -n "$debug" | sed -n 's/.*Build ID: \([0-9a-f]*\).*/\1/p')
    printf 'file %s\nreadelf %s\n' "$file_id" "$readelf_id"
    [[ -n $file_id && $file_id == "$readelf_id" ]]
}

entry_point() {
    local entry
    entry=$(readelf -h "$debug" | awk '/Entry point address:/{print $NF}')
    [[ $entry =~ ^0x[0-9a-f]+$ ]] || return 1
    objdump -d "$debug" > "$scratch/disassembly" || return
    grep -E "^[[:space:]]*0*${entry#0x}:" "$scratch/disassembly"
}

debug_sections() {
    readelf -WS "$1" | grep -E '\.debug_(info|line)[[:space:]]'
}

progression_modes() {
    "$normal" | diff ../check/usage.expected - || return
    "$normal" 4 | diff ../check/one.expected - || return
    "$normal" 2 5 | diff ../check/two.expected - || return
    "$normal" 8 0 -3 | diff ../check/three.expected - || return
    "$normal" 1 4 0
    [[ $? == 2 ]] || return 1
    "$normal" 4x
    [[ $? == 2 ]]
}

gdb_list() {
    gdb -nx --batch --quiet -iex 'set debuginfod enabled off' -ex 'list progression.c:12' "$1"
}

build_variants() {
    local plain optimized_size debug_size
    [[ -x $normal && -x $debug && -x $optimized ]] || return 1
    plain=$(stat -c %s "$normal") || return
    debug_size=$(stat -c %s "$debug") || return
    optimized_size=$(stat -c %s "$optimized") || return
    printf 'Sizes %s %s %s\n' "$plain" "$debug_size" "$optimized_size"
    ((plain < debug_size && plain < optimized_size && debug_size != optimized_size))
}

gdb_variants() {
    gdb_list "$normal" > "$scratch/normal" 2>&1
    grep -E 'No source file named|No symbol table' "$scratch/normal" || return
    gdb -nx --batch --quiet -iex 'set debuginfod enabled off' \
        -ex 'break progression' -ex 'run 2 14 3' -ex 'info locals' "$normal" > "$scratch/normal-locals" 2>&1 || return
    grep 'No symbol table info available' "$scratch/normal-locals" || return
    gdb_list "$debug" > "$scratch/debug" 2>&1 || return
    gdb_list "$optimized" > "$scratch/optimized" 2>&1 || return
    grep 'printf(' "$scratch/debug" || return
    grep 'printf(' "$scratch/optimized" || return
    gdb -nx --batch --quiet -iex 'set debuginfod enabled off' \
        -ex 'break progression.c:12' -ex 'run 2 14 3' -ex 'next' \
        "$optimized" > "$scratch/optimized-step" 2>&1 || return
    grep -E '<optimized out>|^10[[:space:]]+step > 0' "$scratch/optimized-step"
}

source_unavailable() {
    local project="$scratch/source"
    mkdir -p "$project/bin" || return
    cp progression.c "$project/progression.c" || return
    (cd "$project" && gcc -O0 -g -o bin/progression "$project/progression.c") || return
    mv "$project/progression.c" "$project/progression.saved" || return
    (cd "$project/bin" && gdb_list ./progression) > "$scratch/source-missing" 2>&1
    grep 'No such file or directory' "$scratch/source-missing" || return
    mv "$project/progression.saved" "$project/progression.c" || return
    (cd "$project/bin" && gdb_list ./progression) > "$scratch/source-restored" 2>&1 || return
    grep 'printf(' "$scratch/source-restored"
}

compiler_warning() {
    gcc -g -O0 -Wall -Wextra -o "$scratch/stack-bug" stack-bug.c > "$scratch/warning" 2>&1 || return
    grep -E 'warning:.*(uninitialized|uninitialised)' "$scratch/warning"
}

stack_frames() {
    local trace="$scratch/stack"
    gdb -nx --batch --quiet -iex 'set debuginfod enabled off' \
        -ex 'break update' -ex run -ex backtrace -ex "x/4gx \$sp" "$scratch/stack-bug" > "$trace" 2>&1 || return
    grep -E '^#0 .*update' "$trace" || return
    grep -E '^#1 .*calculate' "$trace" || return
    grep -E '^#2 .*main' "$trace" || return
    grep -E '0x[0-9a-f]+:' "$trace" || return
    [[ -s ../logs/gdb-stack.log ]]
}

fixed_output() {
    "$build/stack-fixed" | diff ../check/fixed.expected -
}

stripping() {
    local stripped="$scratch/progression-stripped"
    cp "$debug" "$stripped" || return
    strip "$stripped" || return
    (( $(stat -c %s "$stripped") < $(stat -c %s "$debug") )) || return
    file "$stripped" | grep -E ', stripped$' || return
    debug_sections "$debug" || return
    if debug_sections "$stripped"; then return 1; fi
    gdb_list "$stripped" > "$scratch/stripped-gdb" 2>&1
    grep -E 'No symbol table|No source file named' "$scratch/stripped-gdb"
}

stable_gdb() {
    local scenario=$1 iteration
    for iteration in 1 2 3; do
        gdb -nx --batch --quiet -x "../gdb/$scenario.gdb" "$debug" > "$scratch/$scenario-$iteration.log" 2>&1 || return
        grep '^DATA ' "$scratch/$scenario-$iteration.log" > "$scratch/$scenario-$iteration.data" || return
        wc -l < "$scratch/$scenario-$iteration.data"
        diff -u "../check/$scenario.expected" "$scratch/$scenario-$iteration.data" || return
    done
}

negative_make() {
    mkdir "$scratch/negative" || return
    cp -R ../gdb ../check "$scratch/negative/" || return
    mkdir "$scratch/negative/sources" || return
    cp Makefile progression.c "$scratch/negative/sources/" || return
    sed -i 's/value=8/value=999/' "$scratch/negative/check/conditional.expected" || return
    if make -C "$scratch/negative/sources" check > "$scratch/negative.log" 2>&1; then
        return 1
    fi
    grep '^[-+]DATA conditional' "$scratch/negative.log" || return
    cp ../check/conditional.expected "$scratch/negative/check/" || return
    make -C "$scratch/negative/sources" check
}

hasher_debug() {
    local flags=(--number=2 --workdir="$first" --mountpoints=/proc)
    hsh-run "${flags[@]}" -- test -r /proc/self/status || return
    hsh-run "${flags[@]}" -- gdb -nx --batch --quiet \
        -iex 'set debuginfod enabled off' -ex 'break progression' -ex 'run 4' -ex backtrace \
        /usr/src/progression-debug
}

hasher_baseline() {
    local flags=(--number=2 --workdir="$first")
    if hsh-run "${flags[@]}" -- test -r /proc/self/mountinfo; then
        hsh-run "${flags[@]}" -- gdb -nx --batch --quiet \
            -iex 'set debuginfod enabled off' -ex 'break progression' -ex 'run 4' -ex backtrace \
            /usr/src/progression-debug > "$scratch/hasher-gdb" 2>&1 || return
        grep -E 'Breakpoint [0-9]+,.*progression' "$scratch/hasher-gdb"
    else
        hsh-run "${flags[@]}" -- gdb -nx --batch --quiet \
            -iex 'set debuginfod enabled off' -ex 'break progression' -ex 'run 4' \
            /usr/src/progression-debug > "$scratch/hasher-gdb" 2>&1
        grep -E '/proc is not accessible|Cannot insert breakpoint' "$scratch/hasher-gdb"
    fi
}

hasher_reuse() {
    local inode
    inode=$(stat -c %i "$first/chroot") || return
    ../env/prepare-hasher.sh -- rpm -q gcc glibc-devel make gdb gdb-common gdbserver binutils file || return
    [[ $inode == "$(stat -c %i "$first/chroot")" ]]
}

hasher_identity() {
    hsh-run --number=2 --workdir="$first" -- sha256sum /usr/src/progression-debug > "$scratch/target.sum" || return
    hsh-run --number=0 --workdir="$second" -- sha256sum /usr/src/progression-debug > "$scratch/client.sum" || return
    diff -u "$scratch/target.sum" "$scratch/client.sum"
}

attach_policy() {
    local pid status scope
    read -r scope < /proc/sys/kernel/yama/ptrace_scope || return
    sleep 30 &
    pid=$!
    gdb -nx --batch --quiet -iex 'set debuginfod enabled off' -p "$pid" > "$scratch/attach" 2>&1
    status=$?
    kill "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
    if [[ $scope == 0 ]]; then
        ((status == 0))
    else
        ((status != 0)) && grep 'Operation not permitted' "$scratch/attach"
    fi
}

kernel_restored() {
    diff -u ../logs/ptrace-scope-before.txt /proc/sys/kernel/yama/ptrace_scope || return
    diff -u ../logs/ptrace-scope-before.txt ../logs/ptrace-scope-after.txt
}

printf '%s\n' 'Local checks'
check '01 build ELF objects and programs' make BUILD="$build" all
check '01 ELF types' elf_types
check '01 header counts' headers
check '01 Build ID' build_id
check '01 entry point' entry_point
check '01 DWARF sections' debug_sections "$debug"
check '01 progression modes against independent references' progression_modes
check '02 sizes of three builds' build_variants
check '02 source, variables and optimized stepping' gdb_variants
check '02 missing and restored source' source_unavailable
check '03 compiler warning' compiler_warning
check '03 current backtrace and saved stack protocol' stack_frames
check '03 fixed output' fixed_output
check '04 strip and debug information' stripping
check '05 conditional script (three runs)' stable_gdb conditional
check '05 range script (three runs)' stable_gdb range
check '05 Makefile check' make BUILD="$build" check
check '05 changed reference and restoration' negative_make
check '06 preparation script syntax' bash -n ../env/prepare-hasher.sh
if [[ -r /proc/sys/kernel/yama/ptrace_scope ]]; then
    check '07 kernel policy on a newly started own process' attach_policy
else
    skip '07 kernel policy on a newly started own process' 'Yama parameter unavailable'
fi

printf '%s\n' 'Hasher checks'
if [[ -f $first/chroot/etc/os-release ]]; then
    check '06 first Hasher toolchain' timeout 30 hsh-run --number=2 --workdir="$first" -- rpm -q gcc glibc-devel make gdb gdb-common gdbserver binutils file
    check '06 repeat preparation preserves chroot and packages' hasher_reuse
    check '06 baseline GDB behavior' hasher_baseline
    if [[ ${LAB05_HASHER_MOUNTS:-0} == 1 ]]; then
        check '06 approved /proc and GDB' hasher_debug
    else
        skip '06 approved /proc and GDB' 'LAB05_HASHER_MOUNTS is unset'
    fi
else
    skip '06 first Hasher' 'dedicated environment unavailable'
fi

if [[ -f $first/chroot/etc/os-release && -f $second/chroot/etc/os-release ]]; then
    check '07 separate Hasher service groups' getent group user_a user_b user_c user_d
    check '07 gdbserver in first Hasher' hsh-run --number=2 --workdir="$first" -- rpm -q gdbserver
    check '07 GDB in second Hasher' hsh-run --number=0 --workdir="$second" -- rpm -q gdb
    check '07 matching remote binaries' hasher_identity
    check '07 recorded local server connection' grep -E 'accepting connection from AF=2 127\.0\.0\.1|Remote debugging from host 127\.0\.0\.1' ../logs/gdbserver.log
    if [[ ${LAB05_REMOTE_APPROVED:-0} == 1 ]]; then
        check '07 recorded remote breakpoint' grep -E 'Breakpoint [0-9]+,.*progression' ../logs/gdb-remote.log
    else
        skip '07 breakpoint in prepared Hasher' 'LAB05_REMOTE_APPROVED is unset'
    fi
else
    skip '07 second Hasher' 'two dedicated environments are required'
fi

printf '%s\n' 'Network checks'
if [[ -n ${LAB05_DEBUGINFOD_URL:-} && -n ${LAB05_DEBUGINFOD_BUILD_ID:-} ]]; then
    check '04 debuginfod lookup' curl -fsS --max-time 30 "${LAB05_DEBUGINFOD_URL%/}/buildid/$LAB05_DEBUGINFOD_BUILD_ID/debuginfo" -o "$scratch/debuginfo"
    check '04 downloaded ELF debug data' debug_sections "$scratch/debuginfo"
else
    skip '04 debuginfod lookup' 'URL and Build ID for the designated object required'
fi

printf '%s\n' 'Administrator-prepared checks'
if [[ -n ${LAB05_DEBUG_PACKAGE:-} ]]; then
    rpm -ql "$LAB05_DEBUG_PACKAGE" > "$scratch/rpm-debug"
    check '04 installed debug file list' grep -E '/usr/lib/debug/.*\.debug$' "$scratch/rpm-debug"
else
    skip '04 installed debug package list' 'LAB05_DEBUG_PACKAGE is unset'
fi
if [[ ${LAB05_PTRACE_APPROVED:-0} == 1 ]]; then
    check '07 initial kernel policy restored' kernel_restored
else
    skip '07 kernel policy restoration experiment' 'LAB05_PTRACE_APPROVED is unset'
fi

printf 'PASS=%d FAIL=%d SKIP=%d TOTAL=%d\n' "$passed" "$failed" "$skipped" "$((passed + failed + skipped))"
((failed == 0))
