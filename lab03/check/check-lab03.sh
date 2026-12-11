#!/usr/bin/env bash
set -u
set -o pipefail
export LC_ALL=C
unset LD_LIBRARY_PATH LD_PRELOAD
apt_options=()
if [[ -v LAB03_APT_CONFIG ]]; then
    apt_options=(--apt-config="$LAB03_APT_CONFIG")
fi
base=$(cd -- "$(dirname -- "$0")/.." && pwd) || exit 1
scratch=$(mktemp -d) || exit 1
pass=0 fail=0 skip=0
cleanup() { rm -rf -- "$scratch"; }
trap cleanup EXIT
result() {
    local title=$1
    shift
    if "$@" > "$scratch/current.log" 2>&1; then
        printf 'PASS %s\n' "$title"
        ((pass+=1))
    else
        printf 'FAIL %s\n' "$title"
        cat "$scratch/current.log"
        ((fail+=1))
    fi
}
omit() { printf 'SKIP %s\n' "$1"; ((skip+=1)); }
prepare() {
    mkdir -- "$1" &&
    cp -- "$base/sources/"{main.c,print.c,counter.c,project.h,Makefile} "$1/"
}
ordinary() { gcc -Wall main.c print.c counter.c -o ordinary; }
help_mode() {
    ./ordinary > help.stdout 2> help.stderr &&
    test ! -s help.stdout &&
    cmp "$base/check/noargs.expected" help.stderr
}
arguments() {
    ./ordinary red > one.out && cmp "$base/check/one.expected" one.out &&
    ./ordinary red green blue > three.out &&
    test "$(wc -l < three.out)" -eq 5 &&
    cmp "$base/check/three.expected" three.out
}
preprocessor() {
    gcc -E main.c -o main.i &&
    grep -F 'void print_argument(const char *argument);' main.i
}
objects() {
    gcc -Wall -c main.c print.c counter.c &&
    test "$(file main.o print.o counter.o | grep -c 'ELF.*relocatable')" -eq 3
}
trace() {
    strace -f -e trace=execve -o exec.log gcc main.c print.c counter.c -o traced &&
    grep -E 'execve\("[^"]*/cc1".* = 0$' exec.log &&
    grep -E 'execve\("[^"]*/as".* = 0$' exec.log &&
    grep -E 'execve\("[^"]*/ld(\.default)?".* = 0$' exec.log
}
duplicate() (
    prepare "$scratch/duplicate" && cd "$scratch/duplicate" &&
    cp "$base/check/fixtures/bad-header.h" project.h &&
    cp "$base/check/fixtures/bad-print.c" print.c || return 1
    if gcc -Wall main.c print.c counter.c -o duplicate 2> link.log; then return 1; fi
    grep -E 'multiple definition.*print_help' link.log &&
    cp "$base/sources/project.h" "$base/sources/print.c" . &&
    gcc -Wall main.c print.c counter.c -o restored
)
symbols_counter() {
    test "$(nm -g --defined-only main.o print.o counter.o | awk '$3=="counter" {n++} END {print n+0}')" -eq 1 &&
    nm --defined-only counter.o | grep -E ' B counter$' &&
    nm --undefined-only main.o | grep -E ' U counter$' &&
    nm --undefined-only print.o | grep -E ' U counter$'
}
ordinary_deps() {
    ldd ./ordinary > ordinary.ldd &&
    test "$(wc -l < ordinary.ldd)" -ge 2 &&
    grep -F 'libc.so.6 =>' ordinary.ldd &&
    ! grep -F 'not found' ordinary.ldd
}
symbols_libc() {
    local libc
    libc=$(awk '/libc\.so\.6 => \// {print $3}' ordinary.ldd)
    test -n "$libc" &&
    nm -g --defined-only main.o print.o counter.o | awk 'NF==3 {print $3}' | sort -u > defined &&
    nm -u main.o print.o counter.o | awk '$1=="U" {print $2}' | sort -u > undefined &&
    comm -23 undefined defined > external &&
    test -s external &&
    nm -D --defined-only "$libc" | awk 'NF==3 {sub(/@.*/, "", $3); print $3}' | sort -u > libc.exports &&
    comm -23 external libc.exports > unresolved &&
    test ! -s unresolved
}
make_stage() {
    make -B -f "$base/check/fixtures/Makefile.$1" > "$1.log" &&
    test -x shepkin &&
    test "$(grep -c ' -c ' "$1.log")" -eq 3
}
make_pattern() { make_stage pattern && cmp explicit.log pattern.log; }
make_builtin() {
    make_stage builtin &&
    make -p -f "$base/check/fixtures/Makefile.builtin" > make.database &&
    grep -F 'COMPILE.c)' make.database | grep -F 'OUTPUT_OPTION)'
}
selective() {
    make_stage pattern &&
    touch print.c &&
    make -f "$base/check/fixtures/Makefile.pattern" > selective.log &&
    test "$(wc -l < selective.log)" -eq 2 &&
    grep -E ' -c print\.c ' selective.log &&
    grep -E ' -o shepkin ' selective.log
}
header_rebuild() {
    make_stage pattern &&
    touch project.h &&
    make -f "$base/check/fixtures/Makefile.pattern" > unchanged.log &&
    grep -E 'up to date|Nothing to be done' unchanged.log &&
    make_stage header &&
    touch project.h &&
    make -f "$base/check/fixtures/Makefile.header" > header-rebuild.log &&
    test "$(grep -c ' -c ' header-rebuild.log)" -eq 3
}
cflags() {
    make -B -f "$base/check/fixtures/Makefile.phony" CFLAGS='-Wall -O2 -g' > cflags.log &&
    test "$(grep -c -- '-Wall -O2 -g -c' cflags.log)" -eq 3
}
phony() {
    local fixture="$base/check/fixtures"
    touch clean &&
    make -f "$fixture/Makefile.phony" clean &&
    test -f clean && test ! -e main.o &&
    make -f "$fixture/Makefile.no-phony" &&
    make -f "$fixture/Makefile.no-phony" clean &&
    test -f main.o &&
    make -f "$fixture/Makefile.phony" clean &&
    test ! -e main.o && rm clean
}
archive() {
    make shepkin-static &&
    ar -t libshepkin.a | sort > archive.members &&
    printf '%s\n' counter.o print.o > archive.expected &&
    cmp archive.expected archive.members &&
    test -f print.o && test -f counter.o
}
static_project() {
    ./ordinary red green blue > ordinary.out &&
    ./shepkin-static red green blue > static.out &&
    cmp ordinary.out static.out &&
    readelf -d ./shepkin-static > static.dynamic &&
    ! grep -F libshepkin.so static.dynamic
}
no_pic() {
    gcc -fno-pic -fno-PIE -c print.c -o print.nopic.o &&
    gcc -fno-pic -fno-PIE -c counter.c -o counter.nopic.o || return 1
    if gcc -shared -o nopic.so print.nopic.o counter.nopic.o 2> nopic.log; then return 1; fi
    grep -Ei 'relocation.*(shared object|recompile)' nopic.log
}
pic_exports() {
    make shepkin-shared &&
    file libshepkin.so | grep -F 'shared object' &&
    nm -D --defined-only libshepkin.so > exports &&
    grep -E ' T print_help$' exports &&
    grep -E ' T print_argument$' exports &&
    grep -E ' B counter$' exports
}
missing_shared() {
    readelf -d ./shepkin-shared | grep -F '[libshepkin.so]' || return 1
    if ./shepkin-shared red > missing.out 2> missing.log; then return 1; fi
    grep -E 'libshepkin.so: cannot open shared object file' missing.log &&
    ldd ./shepkin-shared | grep -F 'libshepkin.so => not found'
}
find_shared() {
    LD_LIBRARY_PATH="$PWD" ./shepkin-shared red green blue > shared.out &&
    LD_LIBRARY_PATH="$PWD" ldd ./shepkin-shared > shared.ldd &&
    grep -F 'libshepkin.so =>' shared.ldd &&
    ! grep -F 'not found' shared.ldd &&
    cmp static.out shared.out
}
positive_tests() {
    make test &&
    for name in shepkin shepkin-static shepkin-shared; do
        test -x "$name" &&
        cmp "$base/check/noargs.expected" "$name.help.out" &&
        cmp "$base/check/one.expected" "$name.one.out" &&
        cmp "$base/check/three.expected" "$name.three.out" || return 1
    done &&
    test "$(find . -maxdepth 1 \( -name '*.help.out' -o -name '*.one.out' -o -name '*.three.out' \) | wc -l)" -eq 9
}
negative_tests() {
    cp "$base/check/fixtures/changed-main.c" main.c &&
    make shepkin || return 1
    local status=0
    make test-built > mismatch.log 2>&1 || status=$?
    cp "$base/sources/main.c" main.c || return 1
    test "$status" -ne 0 &&
    grep -E 'differ: (byte|char)' mismatch.log &&
    test -f shepkin.three.out &&
    ! cmp -s shepkin.three.out shepkin-static.three.out
}
full_cleanup() {
    prepare "$scratch/cleanup" &&
    (
        cd "$scratch/cleanup" &&
        make test &&
        make distclean &&
        find . -maxdepth 1 -type f -printf '%f\n' | sort > "$scratch/clean.actual"
    ) &&
    printf '%s\n' Makefile counter.c main.c print.c project.h > "$scratch/clean.expected" &&
    cmp "$scratch/clean.expected" "$scratch/clean.actual"
}
release=1.0-alt1
package=multifile-shepkin
source_tar="$scratch/$package-1.0.tar.gz"
source_archive() {
    prepare "$scratch/$package-1.0" &&
    tar czf "$source_tar" -C "$scratch" "$package-1.0" &&
    tar tzf "$source_tar" | sort > "$scratch/archive.actual" &&
    printf '%s\n' "$package-1.0/" "$package-1.0/Makefile" "$package-1.0/counter.c" \
        "$package-1.0/main.c" "$package-1.0/print.c" "$package-1.0/project.h" > "$scratch/archive.expected" &&
    cmp "$scratch/archive.expected" "$scratch/archive.actual"
}
rpm_build() {
    local packager
    packager=$(cat "$base/env/packager.conf")
    if ! hsh-run --workdir="$build" -- rpm -q gcc make diffutils sisyphus_check >/dev/null 2>&1; then
        if ! hsh-run --workdir="$build" -- rpm -q rpm-build >/dev/null 2>&1; then
            hsh "${apt_options[@]}" --initroot-only --workdir="$build" --packager="$packager" || return 1
        fi
        hsh-install --workdir="$build" gcc make diffutils sisyphus_check || return 1
    fi
    hsh-run --workdir="$build" -- mkdir -p "$top/SOURCES" "$top/SPECS" &&
    hsh-copy --workdir="$build" "$source_tar" "$top/SOURCES/" &&
    hsh-copy --workdir="$build" "$base/specs/$package.spec" "$top/SPECS/" &&
    hsh-run --workdir="$build" -- rpmbuild --define "_topdir $top" -ba "$top/SPECS/$package.spec"
}
rpm_results() {
    local arch
    arch=$(uname -m)
    binary="$top/RPMS/$arch/$package-$release.$arch.rpm"
    debug="$top/RPMS/$arch/$package-debuginfo-$release.$arch.rpm"
    hsh-run --workdir="$build" -- test -s "$top/SRPMS/$package-$release.src.rpm" &&
    hsh-run --workdir="$build" -- rpm -qpl "$binary" > "$scratch/rpm.files" &&
    hsh-run --workdir="$build" -- rpm -qpl "$debug" > "$scratch/debug.files" &&
    grep -E '/usr/lib/debug/' "$scratch/debug.files"
}
rpm_structure() {
    local bindir libdir
    bindir=$(hsh-run --workdir="$build" -- rpm --eval '%_bindir') &&
    libdir=$(hsh-run --workdir="$build" -- rpm --eval '%_libdir') &&
    test "$(wc -l < "$scratch/rpm.files")" -eq 3 &&
    grep -Fx "$bindir/shepkin-static" "$scratch/rpm.files" &&
    grep -Fx "$bindir/shepkin-shared" "$scratch/rpm.files" &&
    grep -Fx "$libdir/libshepkin.so" "$scratch/rpm.files"
}
rpm_install() {
    if hsh-run --workdir="$build" -- rpm -q "$package" >/dev/null 2>&1; then
        hsh-run --rooter --workdir="$build" -- rpm -e --allmatches "$package" || return 1
    fi
    hsh-run --rooter --workdir="$build" -- rpm -Uvh "$binary"
}
rpm_runtime() {
    hsh-run --workdir="$build" -- env -u LD_LIBRARY_PATH sh -ec \
        'cd /tmp; shepkin-static red green blue > static.out; shepkin-shared red green blue > shared.out; cmp static.out shared.out; cat shared.out' \
        > "$scratch/installed.out" &&
    cmp "$base/check/three.expected" "$scratch/installed.out"
}
rpm_deps() {
    local package_so bindir
    bindir=$(hsh-run --workdir="$build" -- rpm --eval '%_bindir') &&
    hsh-run --workdir="$build" -- env -u LD_LIBRARY_PATH ldd "$bindir/shepkin-shared" > "$scratch/installed.ldd" &&
    ! grep -F 'not found' "$scratch/installed.ldd" &&
    package_so=$(awk '/libshepkin.so => \// {print $3}' "$scratch/installed.ldd") &&
    test -n "$package_so" &&
    hsh-run --workdir="$build" -- rpm -qf "$package_so" | grep -F "$package-$release" &&
    hsh-run --workdir="$build" -- rpm -qp --provides "$binary" | grep -F libshepkin.so &&
    hsh-run --workdir="$build" -- readelf -d "$bindir/shepkin-shared" | grep -F '[libshepkin.so]'
}
static_files_in() {
    local work=$1 input
    hsh-run --workdir="$work" -- mkdir -p "$compile_dir" || return 1
    for input in main.c print.c counter.c project.h; do
        hsh-copy --workdir="$work" "$base/sources/$input" "$compile_dir/$input" || return 1
    done
}
static_files() {
    if ! hsh-run --workdir="$static" -- rpm -q gcc glibc-devel >/dev/null 2>&1; then
        if ! hsh-run --workdir="$static" -- rpm -q rpm-build >/dev/null 2>&1; then
            hsh "${apt_options[@]}" --initroot-only --workdir="$static" || return 1
        fi
        hsh-install --workdir="$static" gcc glibc-devel || return 1
    fi
    static_files_in "$static" &&
    { test "$static" = "$before" || static_files_in "$before"; }
}
static_link() {
    hsh-run --workdir="$1" -- gcc -static "$compile_dir/main.c" "$compile_dir/print.c" \
        "$compile_dir/counter.c" -o "$compile_dir/full-static"
}
static_missing() {
    if hsh-run --workdir="$before" -- rpm -q glibc-devel-static; then return 1; fi
    if static_link "$before" > "$scratch/static-error.log" 2>&1; then return 1; fi
    grep -E 'cannot find -lc[: ]' "$scratch/static-error.log"
}
static_full() {
    if ! hsh-run --workdir="$static" -- rpm -q glibc-devel-static; then
        hsh-install --workdir="$static" glibc-devel-static || return 1
    fi
    static_link "$static" &&
    hsh-run --workdir="$static" -- cat "$compile_dir/full-static" > "$scratch/full-static" &&
    file "$scratch/full-static" | grep -F 'statically linked' || return 1
    ldd "$scratch/full-static" > "$scratch/static.ldd" 2>&1 || :
    grep -E 'not a dynamic executable|statically linked' "$scratch/static.ldd" &&
    test "$(stat -c %s "$scratch/full-static")" -gt "$(stat -c %s ordinary)" &&
    test "$(nm "$scratch/full-static" | wc -l)" -gt "$(nm ordinary | wc -l)"
}

prepare "$scratch/source" && cd "$scratch/source" || exit 1
result '1: one-command build' ordinary
result '1: help on stderr' help_mode
result '1: independent argument output and five lines' arguments
result '1: preprocessed declaration' preprocessor
result '1: three relocatable objects' objects
result '1: compiler, assembler and linker trace' trace
result '1: repeated definition and restoration' duplicate
result '2: one counter definition and two references' symbols_counter
result '2: libc present, dependencies resolved' ordinary_deps
result '2: external symbols from libc' symbols_libc
result '3: explicit rules' make_stage explicit
result '3: equivalent pattern rule' make_pattern
result '3: builtin rule' make_builtin
result '3: selective rebuild, exactly two commands' selective
result '3: header dependency' header_rebuild
result '3: command-line CFLAGS' cflags
result '3: .PHONY with a conflicting file' phony
result '4: project archive and retained objects' archive
result '4: identical normal and archive-based output' static_project
result '5: link failure without PIC' no_pic
result '5: PIC library exports' pic_exports
result '5: loader error without local path' missing_shared
result '5: resolved loading and matching output' find_shared
result '6: three programs, nine outputs, expected results' positive_tests
result '6: changed variant causes actual mismatch' negative_tests
result '6: rebuild and restore tests' bash -c 'make distclean && make test'
result '6: complete cleanup' full_cleanup
result '7: source archive layout' source_archive

if command -v hsh >/dev/null; then
    prefix="$HOME/.tmp/.private"
    mkdir -p "$prefix" || exit 1
    if [[ -v LAB03_REUSE_HASHER && $LAB03_REUSE_HASHER == 1 ]]; then
        static="$prefix/shepkin-lab03-static"
        build="$prefix/shepkin-lab03"
        before="$build"
    else
        static=$(mktemp -d "$prefix/shepkin-lab03-check-static.XXXXXX") || exit 1
        build=$(mktemp -d "$prefix/shepkin-lab03-check-rpm.XXXXXX") || exit 1
        before="$static"
    fi
    top="/usr/src/RPM/lab03-check.$(basename "$scratch")"
    compile_dir="/tmp/lab03-check.$(basename "$scratch")"
    printf 'Hasher: %s %s\n' "$static" "$build"
    result '4: isolated C toolchain' static_files
    result '4: full static failure before installation' static_missing
    result '4: full static success, measurements, no shared deps' static_full
    result '7: isolated RPM build' rpm_build
    result '7: binary, source and debug RPMs' rpm_results
    result '7: standard installation paths' rpm_structure
    result '7: isolated package installation' rpm_install
    result '7: installed binaries and identical expected outputs' rpm_runtime
    result '7: resolved and package-owned shared library' rpm_deps
else
    omit '4: full static comparison in Hasher'
    omit '7: RPM build and installation in Hasher'
fi
printf 'PASS=%d FAIL=%d SKIP=%d TOTAL=%d\n' "$pass" "$fail" "$skip" "$((pass+fail+skip))"
test "$fail" -eq 0
