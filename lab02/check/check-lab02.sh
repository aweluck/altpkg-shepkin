#!/bin/bash
set -u
export LC_ALL=C TERM=xterm-256color

lab=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work" || exit 1
cp "$lab/sources/Show.c" "$lab/sources/Makefile" "$lab/check/sample.txt" . || exit 1

pass=0 fail=0 skip=0
check() {
    local name=$1
    shift
    if "$@"; then
        printf 'PASS %s\n' "$name"
        ((pass+=1))
    else
        printf 'FAIL %s\n' "$name"
        ((fail+=1))
    fi
}

terminal_settings() {
    script -qec 'stty -a > stty.txt' /dev/null > /dev/null || return 1
    for symbol in intr erase kill eof; do
        grep -q "\b$symbol =" stty.txt || return 1
    done
}

terminal_clear() {
    tput clear > terminfo.bin || return 1
    printf '\033[H\033[2J\033[3J' > direct.bin
    cmp -s direct.bin terminfo.bin
}

terminal_descriptions() {
    infocmp -1 xterm-256color > xterm.txt || return 1
    infocmp -1 vt100 > vt100.txt || return 1
    test "$(wc -l < xterm.txt)" -ne "$(wc -l < vt100.txt)" || return 1
    diff -q xterm.txt vt100.txt > /dev/null
    test "$?" -eq 1
}

man_backspaces() {
    MAN_KEEP_FORMATTING=1 GROFF_NO_SGR=1 MANPAGER=cat man 1 printf > printf-man.txt || return 1
    grep -aqP '([A-Za-z])\x08\1' printf-man.txt && grep -aqP '_\x08[A-Za-z]' printf-man.txt
}

link_negative() {
    if gcc Show.c -o no-library 2> link-error; then
        return 1
    fi
    grep -q 'undefined reference' link-error
}

diagnostic() {
    local expected=$1
    shift
    if ./manual-Show "$@" > diagnostic.out 2> diagnostic.err; then
        return 1
    fi
    test ! -s diagnostic.out && grep -qF "$expected" diagnostic.err
}

pty_manual() {
    # shellcheck disable=SC2016
    (sleep 1; printf '  q') | timeout 10 script -qec '
        stty rows 2 cols 80
        stty -a > before
        ./manual-Show sample.txt
        status=$?
        stty -a > after
        exit "$status"
    ' manual.typescript > /dev/null
}

pty_pages() {
    local log=$1
    grep -aqF 'sample.txt' "$log" &&
        grep -aqF 'Show laboratory 2 - first line' "$log" &&
        grep -aqF 'LONG LINE' "$log" &&
        grep -aqF 'Record 003' "$log" &&
        ! grep -aqF 'END OF LONG LINE' "$log"
}

make_first() {
    make clean > make-clean.log && make > make-first.log && test -x Show && test -f Show.o
}

make_unchanged() {
    test -x Show || return 1
    make -q
}

make_touched() {
    test -x Show || return 1
    sleep 1
    touch Show.c
    make -q
    test "$?" -eq 1 && make > make-touch.log && grep -q 'Show.c' make-touch.log
}

make_clean() {
    make clean > make-clean.log && test ! -e Show && test ! -e Show.o
}

make_bad_tab() {
    sed 's/^\t/    /' Makefile > Broken.mk
    if make -f Broken.mk > broken-tab.log 2>&1; then
        return 1
    fi
    grep -q 'missing separator' broken-tab.log
}

make_bad_dependency() {
    sed 's/^Show: Show.o$/Show: Show.o lab02-missing-input/' Makefile > Broken.mk
    if make -f Broken.mk > broken-input.log 2>&1; then
        return 1
    fi
    grep -q 'No rule to make target.*lab02-missing-input' broken-input.log
}

check '1. stty control characters' terminal_settings
check '1. clear sequences' terminal_clear
check '1. distinct terminfo descriptions' terminal_descriptions
check '1. man overstrike and underline' man_backspaces
check '2. linker error without ncurses' link_negative
check '2. link with ncurses' gcc -g -Wall -Wextra Show.c -o manual-Show -lncurses
check '2. missing argument uses stderr' diagnostic 'Usage: Show FILE'
check '2. absent file uses stderr' diagnostic 'missing.txt:' missing.txt
check '2. PTY exits successfully' pty_manual
check '2. PTY shows filename, page changes and clipping' pty_pages manual.typescript
check '2. terminal settings restored' diff -q before after
check '3. clean build and executable' make_first
check '3. no unnecessary rebuild' make_unchanged
check '3. rebuild after touch' make_touched
check '3. clean removes products' make_clean
check '3. recipe uses a real tab' grep -q $'^\t' Makefile
check '3. damaged tab is rejected' make_bad_tab
check '3. missing prerequisite is rejected' make_bad_dependency

main=${LAB02_HASHER_MAIN:-$HOME/.tmp/.private/shepkin-lab02}
runtime=${LAB02_HASHER_RUNTIME:-$HOME/.tmp/.private/shepkin-lab02-runtime}
auto=${LAB02_HASHER_AUTO:-$HOME/.tmp/.private/shepkin-lab02-auto}
artifacts=${LAB02_ARTIFACTS:-$HOME/work/shepkin/artifacts/lab02}
arch=$(uname -m)
nvr=show-shepkin-1.0-alt1
base="$nvr.$arch.rpm"
source="$nvr.src.rpm"
auto_rpm="$auto/repo/$arch/RPMS.hasher/$base"
auto_debug="$auto/repo/$arch/RPMS.hasher/show-shepkin-debuginfo-1.0-alt1.$arch.rpm"
auto_src="$auto/repo/SRPMS.hasher/$source"
manual_rpm="$main/chroot/usr/src/RPM/RPMS/$arch/$base"
packager=''
# shellcheck source=/dev/null
. "$lab/env/packager.conf"

in_main() {
    hsh-run --workdir="$main" -- "$@"
}

devel_files() {
    in_main test -f /usr/include/curses.h &&
        in_main test -f /usr/lib64/libncurses.so &&
        in_main test -L /usr/lib64/libform.so
}

negative_packager() {
    bash "$lab/sources/make-archive.sh" "$work" || return 1
    mkdir -p negative/{SOURCES,SRPMS} || return 1
    cp show-shepkin-1.0.tar.gz negative/SOURCES/ || return 1
    rpmbuild -bs --define "_topdir $work/negative" \
        --define 'packager Automated package hasher <hasher@localhost>' \
        "$lab/specs/show-shepkin.spec" > negative-source.log 2>&1 || return 1
    hsh-copy --workdir="$main" "negative/SRPMS/$source" /usr/src/negative-lab02.src.rpm || return 1
    if in_main sisyphus_check --files /usr/src/negative-lab02.src.rpm > negative-check.log 2>&1; then
        return 1
    fi
    grep -q 'wrong PACKAGER:' negative-check.log && grep -q 'check-packager' negative-check.log
}

check_archive() {
    bash "$lab/sources/make-archive.sh" "$work" || return 1
    tar tzf show-shepkin-1.0.tar.gz | sort > archive.contents
    diff -q "$lab/check/archive-expected.txt" archive.contents
}

build_rpm() {
    hsh-copy --workdir="$main" show-shepkin-1.0.tar.gz /usr/src/RPM/SOURCES/ || return 1
    hsh-copy --workdir="$main" "$lab/specs/show-shepkin.spec" /usr/src/RPM/SPECS/ || return 1
    in_main rpmbuild -ba /usr/src/RPM/SPECS/show-shepkin.spec > rpmbuild.log 2>&1 || return 1
    grep -q 'Executing(%prep)' rpmbuild.log && grep -q 'make' rpmbuild.log &&
        test -f "$manual_rpm" && test -f "$main/chroot/usr/src/RPM/SRPMS/$source"
}

rpm_packager() {
    test "$(rpm -qp --qf '%{PACKAGER}' "$auto_rpm")" = "$packager"
}

rpm_executable() {
    test "$(rpm -qpl "$manual_rpm")" = /usr/bin/Show
}

installed_pty() {
    local env=$1 log=$2
    cp sample.txt "$env/chroot/.in/sample.txt" || return 1
    # shellcheck disable=SC2016
    (sleep 1; printf '  q') | LAB02_CHECK_ENV=$env timeout 15 script -qec '
        stty rows 2 cols 80
        hsh-run --pty --workdir="$LAB02_CHECK_ENV" -- env TERM=xterm-256color Show sample.txt
    ' "$log" > /dev/null
}

same_session() {
    sed '/^Script started on /d; /^Script done on /d' manual.typescript > manual.normalized
    sed '/^Script started on /d; /^Script done on /d' installed.typescript > installed.normalized
    diff -q manual.normalized installed.normalized
}

rpm_runtime_requirements() {
    rpm -qp --requires "$manual_rpm" > requires.txt || return 1
    grep -q '^libncurses\.so\.6' requires.txt && ! grep -q 'libncurses-devel' requires.txt
}

runtime_negative() {
    mkdir -p runtime-rpmdb || return 1
    tar xf "$artifacts/runtime-rpmdb.tar" -C runtime-rpmdb || return 1
    if rpm --dbpath "$work/runtime-rpmdb" -i --test "$manual_rpm" > runtime-negative.log 2>&1; then
        return 1
    fi
    grep -q 'libncurses.so.6' runtime-negative.log && grep -q '^libncurses\.so\.6' requires.txt
}

runtime_installed() {
    hsh-run --workdir="$runtime" -- env LC_ALL=C rpm -q show-shepkin libncurses6 || return 1
    hsh-run --workdir="$runtime" -- env LC_ALL=C rpm -q libncurses-devel > runtime-devel.log 2>&1
    test "$?" -eq 1 && grep -q 'is not installed' runtime-devel.log
}

package_id() {
    rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}' "$1"
}

auto_ids() {
    test "$(package_id "$auto_rpm")" = "$nvr" && test "$(package_id "$auto_src")" = "$nvr"
}

auto_source() {
    mkdir -p auto-source || return 1
    (cd auto-source && rpm2cpio "$auto_src" | cpio -id --quiet) || return 1
    cmp -s "$lab/specs/show-shepkin.spec" auto-source/show-shepkin.spec || return 1
    tar xzf auto-source/show-shepkin-1.0.tar.gz || return 1
    cmp -s Makefile show-shepkin-1.0/Makefile && cmp -s Show.c show-shepkin-1.0/Show.c
}

auto_separate() {
    rpm -qpl "$auto_rpm" | sort > main.files || return 1
    rpm -qpl "$auto_debug" | sort > debug.files || return 1
    test -s main.files && test -s debug.files && test -z "$(comm -12 main.files debug.files)"
}

auto_arch() {
    test "$(rpm -qp --qf '%{ARCH}' "$auto_rpm")" = "$arch"
}

check_hasher() {
    if command -v hsh > /dev/null; then
        check "$@"
    else
        printf 'SKIP %s (Hasher unavailable)\n' "$1"
        ((skip+=1))
    fi
}

hasher_checks() {
    check_hasher '4. installed development package' in_main rpm -q libncurses-devel
    check_hasher '4. headers, linker script and shared-library symlink' devel_files
    check_hasher '4. invalid Packager rejected by sisyphus_check' negative_packager
    check_hasher '4. configured packager in RPM macros' in_main grep -Fx "%packager $packager" /usr/src/.rpmmacros
    check_hasher '4. Packager metadata after build' rpm_packager
    check '5. source archive structure' check_archive
    check_hasher '5. build binary and source RPM in Hasher' build_rpm
    check_hasher '5. sole /usr/bin/Show payload' rpm_executable
    check_hasher '5. installed Show in PTY' installed_pty "$main" installed.typescript
    check_hasher '5. installed and manual sessions match' same_session
    check_hasher '6. runtime shared library and no devel requirement' rpm_runtime_requirements
    check_hasher '6. dependency failure against clean RPM database' runtime_negative
    check_hasher '6. installed Show and libncurses6 without devel' runtime_installed
    check_hasher '6. runtime Show in PTY' installed_pty "$runtime" runtime.typescript
    check_hasher '6. runtime paging and clipping' pty_pages runtime.typescript
    check_hasher '7. matching binary RPM and SRPM identity' auto_ids
    check_hasher '7. automated SRPM matches current sources' auto_source
    check_hasher '7. debug payload is present' rpm -qpl "$auto_debug"
    check_hasher '7. binary and debug payloads do not intersect' auto_separate
    check_hasher '7. repository and binary match host architecture' auto_arch
}

hasher_checks

printf 'PASS=%d FAIL=%d SKIP=%d TOTAL=%d\n' "$pass" "$fail" "$skip" "$((pass+fail+skip))"
test "$fail" -eq 0
