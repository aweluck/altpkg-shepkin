#!/bin/bash
set -uo pipefail
export LC_ALL=C
lab=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
pass=0
fail=0
skip=0

run() {
    local name=$1
    shift
    if "$@" > "$work/result.log" 2>&1; then
        printf 'PASS %s\n' "$name"
        ((pass+=1))
    else
        printf 'FAIL %s\n' "$name"
        tail -15 "$work/result.log"
        ((fail+=1))
    fi
}
skipped() {
    printf 'SKIP %s\n' "$1"
    ((skip+=1))
}

prepare_keyscan() {
    mkdir "$work/keyscan" "$work/minimal" || return 1
    cp "$lab/keyscan/"{keyscan.c,configure.ac,Makefile.am,test-no-terminal.sh} "$work/keyscan/" || return 1
    cp "$lab/keyscan/keyscan.c" "$work/minimal/" || return 1
    cp "$lab/check/keyscan-minimal.ac" "$work/minimal/configure.ac"
}
manual() {
    gcc -Wall -DRECOGNIZE_KEYS -DWINDOW_MARGIN=2 "$work/keyscan/keyscan.c" -lncursesw -o "$work/manual-on" || return 1
    gcc -Wall -DWINDOW_MARGIN=4 "$work/keyscan/keyscan.c" -lncursesw -o "$work/manual-off"
}
no_terminal() {
    local output status
    output=$("$1" </dev/null 2>&1)
    status=$?
    test "$status" -ne 0 && test "$output" = 'keyscan: standard input is not a terminal'
}
pty_test() {
    timeout 30 python3 "$lab/check/check-keyscan-pty.py" "$@"
}
scan() (
    cd "$work/minimal" || return 1
    autoscan || return 1
    grep -q AC_PROG_CC configure.scan && grep -q AC_CHECK_HEADERS configure.scan
)
minimal() (
    cd "$work/minimal" || return 1
    autoconf || return 1
    ./configure || return 1
    test "$(wc -l < configure)" -ge "$((100 * $(wc -l < configure.ac)))"
)
bootstrap() (
    cd "$work/keyscan" || return 1
    autoreconf -fisv > "$work/autoreconf.log" 2>&1 || return 1
    grep -q 'running: aclocal' "$work/autoreconf.log" &&
    grep -q 'running: .*autoconf' "$work/autoreconf.log" &&
    grep -q 'running: .*autoheader' "$work/autoreconf.log" &&
    grep -q 'running: automake' "$work/autoreconf.log"
)
configure_key() (
    mkdir "$work/$1" || return 1
    cd "$work/$1" || return 1
    "$work/keyscan/configure" "$2" "--enable-margin=$3" > configure.out 2>&1
)
mandatory_cache() (
    mkdir "$work/no-ncurses" || return 1
    cd "$work/no-ncurses" || return 1
    ac_cv_lib_ncursesw_initscr=no "$work/keyscan/configure" > configure.out 2>&1
    local status=$?
    test "$status" -ne 0 && grep -q 'ncursesw is required' configure.out
)
check_headers() {
    grep -q 'checking for ncurses.h.*yes' "$work/on/configure.out" &&
    grep -q '^#define HAVE_UNISTD_H 1' "$work/on/config.h" &&
    grep -q 'checking for lab08_missing_function.*no' "$work/on/configure.out"
}
config_help() {
    "$work/keyscan/configure" --help > "$work/help" || return 1
    grep -q -- '--disable-functional-keys' "$work/help" && grep -q -- '--enable-margin=N' "$work/help"
}
config_macros() {
    grep -q '^#define RECOGNIZE_KEYS 1' "$work/on/config.h" &&
    grep -q '^/\* #undef RECOGNIZE_KEYS \*/' "$work/off/config.h" &&
    grep -q '^#define WINDOW_MARGIN 2' "$work/on/config.h" &&
    grep -q '^#define WINDOW_MARGIN 5' "$work/off/config.h" &&
    grep -q '^#define PACKAGE_BUGREPORT "shepkin@altlinux.org"' "$work/on/config.h"
}
build_key() {
    make -C "$work/$1" V=1 > "$work/$1/build.log" 2>&1 || return 1
    grep -q -- '-lncursesw' "$work/$1/build.log"
}
before_tests() (
    mkdir "$work/without-tests" || return 1
    cp "$lab/keyscan/"{keyscan.c,configure.ac,Makefile.am,test-no-terminal.sh} "$work/without-tests/" || return 1
    cd "$work/without-tests" || return 1
    sed -i '/^TESTS =/d; /^EXTRA_DIST =/d' Makefile.am
    autoreconf -fisv >/dev/null 2>&1 || return 1
    ./configure >/dev/null || return 1
    make check > check.out 2>&1 || return 1
    ! grep -q 'Testsuite summary' check.out
)
mutate_test() (
    cd "$work/without-tests" || return 1
    cp "$lab/keyscan/Makefile.am" . || return 1
    autoreconf -fisv >/dev/null 2>&1 || return 1
    ./configure >/dev/null || return 1
    make check > pass.out 2>&1 || return 1
    grep -q '^# PASS: *1' pass.out || return 1
    sed -i 's/standard input is not a terminal/incorrect reference/' test-no-terminal.sh
    make check > fail.out 2>&1
    local status=$?
    test "$status" -ne 0 || return 1
    grep -q '^# FAIL: *1' fail.out || return 1
    cp "$lab/keyscan/test-no-terminal.sh" . || return 1
    make check > restored.out 2>&1 || return 1
    grep -q '^# PASS: *1' restored.out
)
source_tree() (
    cd "$work/keyscan" || return 1
    find . -type f | sort > "$work/before.list"
    mkdir "$work/keyscan/build-check" || return 1
    cd build-check || return 1
    ../configure > configure.out 2>&1 || return 1
    make V=1 > build.out 2>&1 || return 1
    make check > check.out 2>&1 || return 1
    grep -q -- '-I\.\.' build.out || return 1
    cd .. || return 1
    find . -path ./build-check -prune -o -type f -print | sort > "$work/after.list"
    diff -u "$work/before.list" "$work/after.list" || return 1
    rm -rf -- "$work/keyscan/build-check"
    mkdir build-repeat || return 1
    cd build-repeat || return 1
    ../configure >/dev/null || return 1
    make >/dev/null || return 1
    make check >/dev/null
)
git_generated() {
    local files
    files=$(git -C "$lab" ls-files keyscan rhasher) || return 1
    ! grep -Eq '/(configure|aclocal\.m4|config\.h(\.in)?|Makefile(\.in)?|test-driver|depcomp|install-sh|missing|compile|[^/]+\.o)$' <<< "$files"
}
prepare_rhasher() (
    mkdir "$work/rhasher" || return 1
    cp "$lab/rhasher/"{rhasher.c,configure.ac,Makefile.am,test-hashes.sh} "$work/rhasher/" || return 1
    cd "$work/rhasher" || return 1
    autoreconf -fisv
)
build_rhasher() (
    mkdir "$work/$1" || return 1
    cd "$work/$1" || return 1
    "$work/rhasher/configure" "${@:2}" > configure.out 2>&1 || return 1
    make V=1 > build.out 2>&1 || return 1
    make check > check.out 2>&1 || return 1
    grep -q '^# PASS: *1' check.out && grep -q -- '-lrhash' build.out
)
rhash_required() (
    mkdir "$work/no-rhash" || return 1
    cd "$work/no-rhash" || return 1
    ac_cv_header_rhash_h=no "$work/rhasher/configure" > configure.out 2>&1
    local status=$?
    test "$status" -ne 0 && grep -q 'librhash headers are required' configure.out
)
readline_disabled() {
    ldd "$work/rhash-off/rhasher" > "$work/ldd-off" || return 1
    ! grep -q libreadline "$work/ldd-off"
}
hash_reference() {
    printf 'md5 "abc"\nsha1 "abc"\nsha256 "abc"\nMd5 "abc"\nSha1 "abc"\nSha256 "abc"\n' |
        "$work/rhash-off/rhasher" > "$work/abc.actual" || return 1
    diff -u "$lab/check/hashes-abc.expected" "$work/abc.actual"
}
iso_available() {
    command -v hsh-run >/dev/null && test -n "$1" && test -d "$1/chroot"
}
isolated_key() (
    local envdir=$1
    local target=/usr/src/lab08-check-keyscan
    make -C "$work/on" dist >/dev/null || return 1
    hsh-run "$envdir" -- mkdir -p "$target" || return 1
    hsh-copy --workdir="$envdir" "$work/on/keyscan-0.1.tar.gz" /usr/src/ || return 1
    hsh-run "$envdir" -- tar -xzf /usr/src/keyscan-0.1.tar.gz -C "$target" || return 1
    hsh-run "$envdir" -- bash -c "cd $target/keyscan-0.1; ./configure" > "$work/isolated-key.out" 2>&1
    local status=$?
    test "$status" -ne 0 && grep -q 'ncursesw is required' "$work/isolated-key.out"
)
isolated_rhash() (
    local envdir=$1 mode=$2 target=/usr/src/lab08-check-rhasher
    make -C "$work/rhash-on" dist >/dev/null || return 1
    hsh-copy --workdir="$envdir" "$work/rhash-on/rhasher-0.1.tar.gz" /usr/src/ || return 1
    hsh-run "$envdir" -- mkdir -p "$target" || return 1
    hsh-run "$envdir" -- tar -xzf /usr/src/rhasher-0.1.tar.gz -C "$target" || return 1
    hsh-run "$envdir" -- bash -c "cd $target/rhasher-0.1; ./configure" > "$work/isolated-rhash-$mode.out" 2>&1
    local status=$?
    if test "$mode" = missing; then
        test "$status" -ne 0 && grep -Eq 'librhash (headers are|required)' "$work/isolated-rhash-$mode.out"
    else
        test "$status" -eq 0 || return 1
        grep -q 'readline unavailable; using getline' "$work/isolated-rhash-$mode.out" || return 1
        hsh-run "$envdir" -- make -C "$target/rhasher-0.1" check || return 1
        hsh-run "$envdir" -- ldd "$target/rhasher-0.1/rhasher" > "$work/isolated-ldd" || return 1
        ! grep -q libreadline "$work/isolated-ldd"
    fi
)
rpm_logs() {
    local log
    for log in 07-on-build.log 07-off-build.log; do
        grep -q 'autoreconf -fisv' "$lab/logs/$log" || return 1
        grep -q 'checking for initscr.*yes' "$lab/logs/$log" || return 1
        grep -q '^# FAIL: *0' "$lab/logs/$log" || return 1
        grep -q 'Wrote:.*\.rpm' "$lab/logs/$log" || return 1
    done
    grep -Eq -- '--enable-functional[-_]keys' "$lab/logs/07-on-build.log" &&
    grep -Eq -- '--disable-functional[-_]keys' "$lab/logs/07-off-build.log"
}
gear_sources() {
    local name
    for name in keyscan.c configure.ac Makefile.am test-no-terminal.sh; do
        cmp "$lab/keyscan/$name" "$LAB08_GEAR_DIR/$name" || return 1
    done
    cmp "$lab/specs/shepkin-keyscan.spec" "$LAB08_GEAR_DIR/shepkin-keyscan.spec" &&
    cmp "$lab/specs/.gear/rules" "$LAB08_GEAR_DIR/.gear/rules"
}

run '1 prepare independent sources' prepare_keyscan
run '1 manual compilation' manual
run '1 F1 recognition' pty_test on 2 "$work/manual-on"
run '1 F1 disabled' pty_test off 4 "$work/manual-off"
run '1 non-terminal diagnostic' no_terminal "$work/manual-on"
run '1 autoscan compiler and headers' scan
run '1 configure profile growth >= 100' minimal
run '2 generate full configuration' bootstrap
run '2 mandatory library check and exit code' mandatory_cache
run '2 configure with libraries present' configure_key on --enable-functional-keys 2
run '2 headers and optional absent library' check_headers
run '2 detected library in link command' build_key on
if iso_available "${LAB08_HASHER_MISSING:-}"; then
    run '2 Hasher without ncurses-devel' isolated_key "$LAB08_HASHER_MISSING"
else
    skipped '2 Hasher without ncurses-devel (set LAB08_HASHER_MISSING)'
fi
run '3 configure help' config_help
run '3 configure disabled with second margin' configure_key off --disable-functional-keys 5
run '3 generated macro values' config_macros
run '3 compile without manual definitions' build_key off
run '3 configured on behavior' pty_test on 2 "$work/on/keyscan"
run '3 configured off behavior' pty_test off 5 "$work/off/keyscan"
run '4 before TESTS' before_tests
run '4 PASS-FAIL-PASS' mutate_test
run '5 separate source and build, rebuild' source_tree
run '5 generated files excluded from Git' git_generated
run '6 prepare rhasher' prepare_rhasher
run '6 required librhash' rhash_required
run '6 default build and redirected hash tests' build_rhasher rhash-on
run '6 disabled readline hash tests' build_rhasher rhash-off --disable-readline
run '6 no readline dynamic dependency' readline_disabled
run '6 hexadecimal and Base64 fixed reference' hash_reference
if iso_available "${LAB08_HASHER_MISSING:-}"; then
    run '6 Hasher without librhash' isolated_rhash "$LAB08_HASHER_MISSING" missing
else
    skipped '6 Hasher without librhash (set LAB08_HASHER_MISSING)'
fi
if iso_available "${LAB08_HASHER_NO_READLINE:-}"; then
    run '6 Hasher without readline' isolated_rhash "$LAB08_HASHER_NO_READLINE" no-readline
else
    skipped '6 Hasher without readline (set LAB08_HASHER_NO_READLINE)'
fi
run '7 RPM macros, detection, tests and switches in build logs' rpm_logs
if test -n "${LAB08_GEAR_DIR:-}" && test -d "$LAB08_GEAR_DIR/.git"; then
    run '7 GEAR repository sources and spec' gear_sources
else
    skipped '7 GEAR repository comparison (set LAB08_GEAR_DIR)'
fi
if iso_available "${LAB08_RPM_ON_ENV:-}" && iso_available "${LAB08_RPM_OFF_ENV:-}"; then
    run '7 installed RPM enabled' pty_test on 2 hsh-run --pty "$LAB08_RPM_ON_ENV" -- /usr/bin/keyscan
    run '7 installed RPM disabled' pty_test off 2 hsh-run --pty "$LAB08_RPM_OFF_ENV" -- /usr/bin/keyscan
else
    skipped '7 installed RPM enabled (set LAB08_RPM_ON_ENV and LAB08_RPM_OFF_ENV)'
    skipped '7 installed RPM disabled (set LAB08_RPM_ON_ENV and LAB08_RPM_OFF_ENV)'
fi
printf 'PASS=%d FAIL=%d SKIP=%d\n' "$pass" "$fail" "$skip"
test "$fail" -eq 0
