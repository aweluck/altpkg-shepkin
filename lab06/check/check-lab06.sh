#!/bin/bash
set -uo pipefail
export LC_ALL=C
root=$(cd "$(dirname "$0")/.." && pwd) || exit 2
data="$root/check/data.txt"
expected="$root/check"
temp=$(mktemp -d) || exit 2
trap 'rm -rf "$temp"' EXIT

pass=0
fail=0
skip=0
check() {
    local name=$1
    shift
    if "$@" > "$temp/result" 2>&1; then
        printf 'PASS %s\n' "$name"
        ((pass += 1))
    else
        printf 'FAIL %s\n' "$name"
        sed 's/^/    /' "$temp/result"
        ((fail += 1))
    fi
}
skipped() {
    printf 'SKIP %s (%s)\n' "$1" "$2"
    ((skip += 1))
}

mkdir "$temp/globs"
touch "$temp/globs/"{a,ab,ab1,abc,ac,f1,q1.txt,q2.txt,q3.log,x1.txt,x9.txt}

glob_checks() (
    cd "$temp/globs" || exit 2
    printf '%s\n' *.txt | diff "$expected/glob-suffix.expected" - || exit
    printf '%s\n' q?.txt | diff "$expected/glob-single.expected" - || exit
    printf '%s\n' [qx][12].txt | diff "$expected/glob-set.expected" - || exit
    printf '%s\n' x[1-9].txt | diff "$expected/glob-range.expected" - || exit
    printf '%s\n' q[!2].txt | diff "$expected/glob-exclude.expected" -
)
case_check() (
    cd "$temp/globs" || exit 2
    for file in *.txt; do
        case "$file" in
            q?.txt) echo "$file: q" ;;
            *) echo "$file: other" ;;
        esac
    done | diff "$expected/glob-case.expected" -
)
glob_regex() (
    cd "$temp/globs" || exit 2
    printf '%s\n' * > "$temp/names"
    printf '%s\n' ab* | diff "$expected/glob-pattern.expected" - || exit
    # The different meaning of b* in a regex is being tested here.
    # shellcheck disable=SC2022
    grep -E 'ab*' "$temp/names" | diff "$expected/regex-pattern.expected" -
)
quoting() (
    cd "$temp/globs" || exit 2
    [[ $(echo missing*.txt) == 'missing*.txt' ]] || exit 1
    # Unquoted on purpose: f[12] is expanded to the file f1.
    # shellcheck disable=SC2062
    grep -E f[12] "$data" | diff "$expected/glob-unquoted.expected" - || exit
    grep -E 'f[12]' "$data" | diff "$expected/glob-quoted.expected" - || exit
    set -f
    # shellcheck disable=SC2062
    grep -E f[12] "$data" | diff "$expected/glob-quoted.expected" -
)

expression_counts() {
    local pattern count description actual code result=0
    while IFS=$'\t' read -r pattern count description; do
        actual=$(grep -Ec -- "$pattern" "$data")
        code=$?
        printf '%s: expected %s, actual %s (%s)\n' "$pattern" "$count" "$actual" "$description"
        if ((code > 1)) || [[ "$actual" != "$count" ]]; then
            result=1
        fi
    done < "$expected/patterns.tsv"
    return "$result"
}
repeaters() {
    local all zero plus
    all=$(wc -l < "$data")
    # Empty matches are the subject of this experiment.
    # shellcheck disable=SC2063
    zero=$(grep -Ec 'a*' "$data") || return
    plus=$(grep -Ec 'a+' "$data") || return
    ((zero == all && plus > 0 && plus < all))
}
whole_line() {
    grep -E '^ab$' "$data" | diff "$expected/whole.expected" -
}
longest() {
    grep -Ebo 'ab|abbb' "$expected/longest.txt" | diff "$expected/longest.expected" -
}
identifiers() {
    grep -E '^[A-Za-z_][A-Za-z0-9_]*$' "$data" | diff "$expected/identifiers.expected" - || return
    grep -E '^[0-9]+$' "$data" | diff "$expected/integers.expected" -
}
bre_ere() {
    grep '^\(ab\)\{2\}$' "$data" > "$temp/bre" || return
    grep -E '^(ab){2}$' "$data" > "$temp/ere" || return
    diff "$temp/bre" "$temp/ere" || return
    diff "$expected/bre-ere.expected" "$temp/ere"
}
bre_repeat() {
    grep '^b+$' "$data" > "$temp/unescaped-bre"
    [[ $? == 1 && ! -s "$temp/unescaped-bre" ]] || return 1
    grep -E '^b+$' "$data" | diff "$expected/b-plus.expected" - || return
    grep '^b\+$' "$data" | diff "$expected/b-plus.expected" -
}
extended_syntax() {
    grep -E '^(alpha|beta)$' "$data" | diff "$expected/alternative.expected" - || return
    grep -E '^ab{2}$' "$data" | diff "$expected/exact-repeat.expected" - || return
    grep -E '^ab{1,3}$' "$data" | diff "$expected/range-repeat.expected" -
}
locale_check() {
    LC_ALL=C grep -E '^[[:alpha:]]+$' "$data" > "$temp/alpha-C" || return
    LC_ALL=ru_RU.utf8 grep -E '^[[:alpha:]]+$' "$data" > "$temp/alpha-ru" || return
    diff "$expected/alpha-C.expected" "$temp/alpha-C" || return
    diff "$expected/alpha-ru.expected" "$temp/alpha-ru" || return
    [[ $(wc -l < "$temp/alpha-C") -lt $(wc -l < "$temp/alpha-ru") ]]
}
shell_escaping() {
    bash --noprofile --norc "$expected/echo-forms.txt" > "$temp/bash" || return
    zsh -f "$expected/echo-forms.txt" > "$temp/zsh" || return
    diff "$expected/echo-bash.expected" "$temp/bash" || return
    diff "$expected/echo-zsh.expected" "$temp/zsh"
}

backrefs() {
    grep -E '^([a-z]+) \1$' "$data" | diff "$expected/backref.expected" -
}
backref10() {
    grep -E '^([a-z]+) \10$' "$data" > "$temp/ten" || return
    grep -E '^([a-z]+) \1[0]$' "$data" > "$temp/one-zero" || return
    diff "$temp/ten" "$temp/one-zero" || return
    diff "$expected/backref10.expected" "$temp/ten" || return
    sed -E 's/^(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)$/\9 \10/' "$expected/groups10.txt" |
        diff "$expected/groups10.expected" -
}
replace_modes() {
    sed 's/red/blue/' "$expected/replace-input.txt" | diff "$expected/replace-once.expected" - || return
    sed 's/red/blue/g' "$expected/replace-input.txt" | diff "$expected/replace-global.expected" -
}
nested_groups() {
    sed -E 's/^(([a-z]+)-([0-9]+))$/all=\1 name=\2 number=\3/' "$expected/nested-input.txt" |
        diff "$expected/nested.expected" -
}
translation() {
    sed 's/ab/X/g' "$expected/trans-input.txt" | diff "$expected/trans-regex.expected" - || return
    sed 'y/ab/XY/' "$expected/trans-input.txt" | diff "$expected/trans-char.expected" -
}

compile() {
    cp -R "$root/sources" "$temp/sources" || return
    cp -R "$root/check" "$temp/check" || return
    make -C "$temp/sources" clean || return
    make -C "$temp/sources" all leak
}
find_program="$temp/sources/shepkin-regex-find"
replace_program="$temp/sources/shepkin-regex-replace"
expect_error() {
    local code
    "$@" > "$temp/error-out" 2> "$temp/error-err"
    code=$?
    cat "$temp/error-err"
    [[ $code == 2 && ! -s "$temp/error-out" && -s "$temp/error-err" ]]
}
search_errors() {
    expect_error "$find_program" || return
    expect_error "$find_program" '(' || return
    printf 'abc\n' | "$find_program" '^z$' > "$temp/nomatch"
    [[ $? == 1 && ! -s "$temp/nomatch" ]]
}
long_input() {
    awk 'BEGIN { for (i=0;i<20000;i++) printf "A"; print "" }' > "$temp/long"
    "$find_program" '^A+$' < "$temp/long" > "$temp/long-actual" || return
    diff "$temp/long" "$temp/long-actual"
}
memory_check() {
    local fixed leak
    awk 'BEGIN { for (i=0;i<180000;i++) printf "row%06d %0200d\n",i,0 }' > "$temp/large"
    /usr/bin/time -v "$find_program" '^row' < "$temp/large" > /dev/null 2> "$temp/fixed-memory" || return
    /usr/bin/time -v "$temp/sources/regex-find-leak" '^row' < "$temp/large" > /dev/null 2> "$temp/leak-memory" || return
    fixed=$(awk '/Maximum resident set size/{print $NF}' "$temp/fixed-memory")
    leak=$(awk '/Maximum resident set size/{print $NF}' "$temp/leak-memory")
    printf 'Corrected: %s KiB, experimental: %s KiB\n' "$fixed" "$leak"
    [[ $fixed =~ ^[0-9]+$ && $leak =~ ^[0-9]+$ ]] || return 1
    ((leak > fixed * 2 && leak - fixed > 1024))
}
replacement_errors() {
    expect_error "$replace_program" '(a)' '\2' 'a' || return
    expect_error "$replace_program" '(' 'x' 'a' || return
    # shellcheck disable=SC1003
    expect_error "$replace_program" 'a' '\' 'a' || return
    expect_error "$replace_program"
}
colors() {
    "$replace_program" --color '([a-z]+)-([0-9]+)' '\2:\1' 'pkg-42' > "$temp/color" || return
    grep -F $'\033[31mpkg\033[0m' "$temp/color" || return
    grep -F $'\033[32m42\033[0m' "$temp/color" || return
    sed -E 's/\x1b\[[0-9;]*m//g' "$temp/color" | diff <(printf '42:pkg\n') -
}
backslash_bytes() {
    # Four literal backslashes in single quotes.
    # shellcheck disable=SC1003
    [[ $(/bin/printf '%s' '\\\\' | wc -c) == 4 ]] || return 1
    [[ $(/bin/printf '%s' "\\" | wc -c) == 1 ]] || return 1
    [[ $(/bin/printf '%s' \\\\ | wc -c) == 2 ]]
}

check "01 glob selections" glob_checks
check "01 case patterns" case_check
check "01 glob and regex difference" glob_regex
check "01 quoting and set -f" quoting
check "02 expression count table" expression_counts
check "02 zero and one or more" repeaters
check "02 full line" whole_line
check "02 leftmost longest positions" longest
check "02 identifier and integer" identifiers
check "03 equivalent BRE and ERE" bre_ere
check "03 repeat syntax" bre_repeat
check "03 alternative and repetition range" extended_syntax
check "03 national and C locale" locale_check
check "03 Bash and Zsh escaping" shell_escaping
check "04 backreferences" backrefs
check "04 double-digit reference" backref10
check "04 single and global replacements" replace_modes
check "04 nested captures" nested_groups
check "04 character substitution" translation
check "05 build programs" compile
check "05 six expressions and capture positions" make -C "$temp/sources" check-search
check "05 missing and invalid regex" search_errors
check "05 long input" long_input
check "05 allocation measurement" memory_check
check "06 twelve sed comparisons" make -C "$temp/sources" check-replace
check "06 invalid reference and regex" replacement_errors
check "06 backslash argument bytes" backslash_bytes
check "06 color per capture" colors
check "06 combined Makefile check" make -C "$temp/sources" check

build_root=${LAB06_BUILD_ROOT:-"$HOME/.tmp/.private/shepkin-lab06-build"}
install_root=${LAB06_INSTALL_ROOT:-"$HOME/.tmp/.private/shepkin-lab06-install"}
export_rules() {
    grep -Fx 'tar.gz: . name=@name@-@version@' "$root/specs/rules" || return
    grep -Fx 'Source0: %name-%version.tar.gz' "$root/specs/shepkin-regex.spec" || return
    grep -Fx '%_bindir/shepkin-regex-find' "$root/specs/shepkin-regex.spec" || return
    grep -Fx '%_bindir/shepkin-regex-replace' "$root/specs/shepkin-regex.spec"
}
package_pair() {
    local main debug main_vr debug_vr
    main=$(find -L "$build_root/repo" -type f -name 'shepkin-regex-[0-9]*.x86_64.rpm' -print -quit) || return
    debug=$(find -L "$build_root/repo" -type f -name 'shepkin-regex-debuginfo-*.x86_64.rpm' -print -quit) || return
    [[ -n $main && -n $debug ]] || return 1
    main_vr=$(rpm -qp --qf '%{VERSION}-%{RELEASE}' "$main") || return
    debug_vr=$(rpm -qp --qf '%{VERSION}-%{RELEASE}' "$debug") || return
    [[ "$main_vr" == "$debug_vr" ]] || return 1
    rpm -qpl "$main" | grep '^/usr/bin/' | sort | diff "$expected/install-files.expected" - || return
    rpm -qpl "$debug" | grep -Fx '/usr/lib/debug/usr/bin/shepkin-regex-find.debug' || return
    rpm -qpl "$debug" | grep -Fx '/usr/lib/debug/usr/bin/shepkin-regex-replace.debug'
}
installed_programs() {
    local flags=(--number=0 --workdir="$install_root")
    hsh-run "${flags[@]}" -- rpm -q shepkin-regex || return
    hsh-run "${flags[@]}" -- which shepkin-regex-find shepkin-regex-replace | sort |
        diff "$expected/install-files.expected" - || return
    hsh-run "${flags[@]}" -- sha256sum /usr/src/lab06-data.txt /usr/src/lab06-captures.txt > "$temp/sums" || return
    diff <(sha256sum "$data" "$expected/captures-input.txt" | cut -d ' ' -f1) \
        <(cut -d ' ' -f1 "$temp/sums") || return
    hsh-run "${flags[@]}" -- sh -c 'LC_ALL=C shepkin-regex-find "^[0-9]+$" < /usr/src/lab06-data.txt' |
        diff "$expected/integers.expected" - || return
    hsh-run "${flags[@]}" -- sh -c 'LC_ALL=C shepkin-regex-find --captures "^([a-z]+)([0-9]+)$" < /usr/src/lab06-captures.txt' |
        diff "$expected/captures.expected" - || return
    hsh-run "${flags[@]}" -- shepkin-regex-replace '([a-z]+)-([0-9]+)' '\2:\1' pkg-42 |
        diff <(printf '42:pkg\n') -
}
check "07 export rules and spec" export_rules
if [[ -d "$build_root/repo" ]]; then
    check "07 RPM and debuginfo and exact bin contents" package_pair
else
    skipped "07 RPM and debuginfo and exact bin contents" "dedicated build environment unavailable"
fi
if [[ -d "$install_root/chroot" ]]; then
    check "07 installed search, captures and replacement" installed_programs
else
    skipped "07 installed search, captures and replacement" "dedicated installation environment unavailable"
fi
printf 'PASS=%d FAIL=%d SKIP=%d TOTAL=%d\n' "$pass" "$fail" "$skip" "$((pass+fail+skip))"
((fail == 0))
