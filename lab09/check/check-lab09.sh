#!/bin/bash
set -uo pipefail
export LC_ALL=C
unset LANGUAGE
lab=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
pass=0
fail=0
skip=0
domain=shepkin-i18n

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
localized() {
    local language=$1
    shift
    env -u LANGUAGE LC_ALL="$language" "$@"
}
output_matches() {
    local language=$1 expected=$2
    shift 2
    localized "$language" "$@" > "$work/actual" || return 1
    diff -u "$lab/check/$expected.expected" "$work/actual"
}
extract() {
    local source=$1 template=$2
    xgettext --keyword=_ --keyword=ngettext:1,2 --add-comments=TRANSLATORS \
        --from-code=UTF-8 --package-name="$domain" --package-version=0.1 \
        --msgid-bugs-address=shepkin@altlinux.org -o "$template" "$source"
}
compile_i18n() {
    local source=$1 binary=$2 directory=$3
    cc -Wall -Wextra "-DDOMAIN=\"$domain\"" "-DLOCALEDIR=\"$directory\"" "$source" -o "$binary"
}
compile_po() {
    local po=$1 directory=$2
    mkdir -p "$directory/ru/LC_MESSAGES" || return 1
    msgfmt --check --statistics -o "$directory/ru/LC_MESSAGES/$domain.mo" "$po"
}
locales_available() {
    locale -a > "$work/locales" || return 1
    grep -qx C "$work/locales" && grep -qx ru_RU.utf8 "$work/locales" &&
        grep -qx de_DE.utf8 "$work/locales" &&
        rpm -qf /usr/lib/locale/ru_RU.utf8/LC_MESSAGES/SYS_LC_MESSAGES | grep -q '^glibc-locales-'
}
category_checks() {
    localized C sort "$lab/check/locale-strings.txt" > "$work/sort-c" || return 1
    localized ru_RU.utf8 sort "$lab/check/locale-strings.txt" > "$work/sort-ru" || return 1
    ! cmp -s "$work/sort-c" "$work/sort-ru" || return 1
    localized C date -d '2026-12-12 12:00:00' +%c > "$work/date-c" || return 1
    localized ru_RU.utf8 date -d '2026-12-12 12:00:00' +%c > "$work/date-ru" || return 1
    ! cmp -s "$work/date-c" "$work/date-ru" || return 1
    test "$(localized C /usr/bin/printf '%.2f\n' 12.5)" = '12.50' &&
        test "$(localized ru_RU.utf8 /usr/bin/printf '%.2f\n' 12,5)" = '12,50'
}
plain() {
    cc -Wall -Wextra "$lab/check/stages/plain.c" -o "$work/plain" || return 1
    output_matches C initial-c "$work/plain" &&
        output_matches ru_RU.utf8 initial-c "$work/plain" &&
        output_matches de_DE.utf8 initial-c "$work/plain"
}
empty_i18n() {
    compile_i18n "$lab/check/stages/i18n.c" "$work/i18n" "$work/locale" || return 1
    output_matches C initial-c "$work/i18n" &&
        output_matches ru_RU.utf8 initial-c "$work/i18n" &&
        output_matches de_DE.utf8 initial-c "$work/i18n"
}
trace_search() {
    compile_i18n "$lab/check/stages/i18n.c" "$work/i18n-alt" "$work/locale-alt" || return 1
    localized ru_RU.utf8 strace -e trace=openat -o "$work/first.trace" "$work/i18n" >/dev/null || return 1
    localized ru_RU.utf8 strace -e trace=openat -o "$work/second.trace" "$work/i18n-alt" >/dev/null || return 1
    local locale
    for locale in ru_RU.utf8 ru_RU ru.utf8 ru; do
        grep -F "$work/locale/$locale/LC_MESSAGES/$domain.mo" "$work/first.trace" | grep -q ENOENT || return 1
        grep -F "$work/locale-alt/$locale/LC_MESSAGES/$domain.mo" "$work/second.trace" | grep -q ENOENT || return 1
    done
}
pot_initial() {
    extract "$lab/check/stages/i18n.c" "$work/initial.pot" || return 1
    local count wrappers
    count=$(grep -c '^msgid "[^"]' "$work/initial.pot")
    wrappers=$(grep -o '_("' "$lab/check/stages/i18n.c" | wc -l)
    test "$count" -eq 4 && test "$count" -eq "$wrappers" && grep -q 'TRANSLATORS:' "$work/initial.pot"
}
po_initial() {
    msginit --no-translator --locale=ru_RU.utf8 -i "$work/initial.pot" -o "$work/initial-empty.po" || return 1
    grep -q 'Language: ru' "$work/initial-empty.po" &&
        grep -q 'Plural-Forms: nplurals=3' "$work/initial-empty.po" &&
        ! grep -q 'Plural-Forms:' "$work/initial.pot"
}
translation_initial() {
    compile_po "$lab/check/stages/initial.ru.po" "$work/locale" || return 1
    output_matches ru_RU.utf8 initial-ru "$work/i18n" &&
        output_matches C initial-c "$work/i18n"
}
merge_states() {
    extract "$lab/check/stages/updated.c" "$work/updated.pot" || return 1
    cp "$lab/check/stages/initial.ru.po" "$work/merged.po" || return 1
    msgmerge --update --backup=none "$work/merged.po" "$work/updated.pot" || return 1
    msgattrib --only-fuzzy "$work/merged.po" > "$work/fuzzy.po" || return 1
    msgattrib --untranslated --no-obsolete "$work/merged.po" > "$work/untranslated.po" || return 1
    msgattrib --only-obsolete "$work/merged.po" > "$work/obsolete.po" || return 1
    grep -q 'Welcome to the file counter tool.' "$work/fuzzy.po" &&
        grep -q 'Results are listed below.' "$work/untranslated.po" &&
        grep -q '#~ msgid "Ready."' "$work/obsolete.po"
}
fuzzy_behavior() {
    compile_i18n "$lab/check/stages/updated.c" "$work/updated" "$work/updated-locale" || return 1
    compile_po "$work/merged.po" "$work/updated-locale" || return 1
    output_matches ru_RU.utf8 fuzzy-ru "$work/updated" || return 1
    compile_po "$lab/check/stages/updated.ru.po" "$work/updated-locale" || return 1
    output_matches ru_RU.utf8 updated-ru "$work/updated"
}
manual_chain() (
    mkdir -p "$work/manual/src" "$work/manual/po" || return 1
    cp "$lab/check/stages/updated.c" "$work/manual/src/counter.c" || return 1
    cp "$lab/check/stages/updated.ru.po" "$work/manual/po/ru.po" || return 1
    cp "$lab/check/stages/Makefile.manual" "$work/manual/Makefile" || return 1
    cd "$work/manual" || return 1
    make > first.log 2>&1 || return 1
    sleep 1
    touch src/counter.c
    make > second.log 2>&1 || return 1
    grep -q '^xgettext' second.log && grep -q '^msgmerge' second.log && grep -q '^msgfmt' second.log
)
git_generated() {
    local files
    files=$(git -C "$lab" ls-files .) || return 1
    ! grep -Eq '\.(pot|gmo|mo)$|(^|/)(configure|aclocal\.m4|Makefile\.in|config\.h(\.in)?|config\.status)$' <<< "$files"
}
plural_check() {
    extract "$lab/check/stages/plural.c" "$work/plural.pot" || return 1
    grep -q '^msgid_plural' "$work/plural.pot" || return 1
    grep -q 'nplurals=3' "$lab/check/stages/plural.ru.po" || return 1
    test "$(grep -c '^msgstr\[[012]\]' "$lab/check/stages/plural.ru.po")" -eq 3 || return 1
    compile_i18n "$lab/check/stages/plural.c" "$work/plural" "$work/plural-locale" || return 1
    compile_po "$lab/check/stages/plural.ru.po" "$work/plural-locale" || return 1
    output_matches ru_RU.utf8 plural-ru "$work/plural" && output_matches C plural-c "$work/plural"
}
complete_translation() {
    msgfmt --check --statistics -o /dev/null "$lab/po/ru.po" || return 1
    msgattrib --only-fuzzy --no-obsolete "$lab/po/ru.po" > "$work/final-fuzzy.po" || return 1
    msgattrib --untranslated --no-obsolete "$lab/po/ru.po" > "$work/final-untranslated.po" || return 1
    ! grep -q '^msgid "[^"]' "$work/final-fuzzy.po" &&
        ! grep -q '^msgid "[^"]' "$work/final-untranslated.po"
}
bootstrap() (
    mkdir -p "$work/project/src" "$work/project/po" "$work/project/m4" || return 1
    cp "$lab/"{configure.ac,Makefile.am} "$work/project/" || return 1
    cp "$lab/src/"{counter.c,Makefile.am} "$work/project/src/" || return 1
    cp "$lab/po/"{ru.po,POTFILES.in,Makevars,LINGUAS} "$work/project/po/" || return 1
    cd "$work/project" || return 1
    autoreconf -fisv > "$work/autoreconf.log" 2>&1 || return 1
    test -f po/Makefile.in.in && grep -q 'autopoint' "$work/autoreconf.log"
)
native_build() (
    local mode=$1 switch=$2
    mkdir "$work/project/build-$mode" || return 1
    cd "$work/project/build-$mode" || return 1
    ../configure "--prefix=$work/install-$mode" "$switch" > configure.out 2>&1 || return 1
    make V=1 > build.out 2>&1 || return 1
    make install > install.out 2>&1 || return 1
    test -f "$work/install-$mode/share/locale/ru/LC_MESSAGES/$domain.mo" || return 1
    grep -q -- '-DLOCALEDIR=' build.out && grep -q '^#define PACKAGE "shepkin-i18n"' config.h
)
build_switch() {
    grep -q '^#define ENABLE_SUMMARY 1' "$work/project/build-on/config.h" &&
        grep -q '^/\* #undef ENABLE_SUMMARY \*/' "$work/project/build-off/config.h"
}
languages_match() {
    local declared files
    declared=$(tr -s '[:space:]' '\n' < "$lab/po/LINGUAS" | sed '/^$/d' | sort)
    files=$(find "$lab/po" -maxdepth 1 -name '*.po' -printf '%f\n' | sed 's/\.po$//' | sort)
    test "$declared" = "$files" && grep -q 'ALL_LINGUAS="ru"' "$lab/configure.ac"
}
native_output() {
    output_matches ru_RU.utf8 summary-ru "$work/install-on/bin/$domain" &&
        output_matches C summary-c "$work/install-on/bin/$domain" &&
        output_matches de_DE.utf8 summary-c "$work/install-on/bin/$domain" &&
        output_matches ru_RU.utf8 plural-ru "$work/install-off/bin/$domain" &&
        output_matches C plural-c "$work/install-off/bin/$domain" &&
        output_matches de_DE.utf8 plural-c "$work/install-off/bin/$domain"
}
message_priority() {
    local binary="$work/install-on/bin/$domain"
    env -u LC_ALL -u LANGUAGE LANG=C LC_MESSAGES=ru_RU.utf8 "$binary" > "$work/messages-ru" || return 1
    diff -u "$lab/check/summary-ru.expected" "$work/messages-ru" || return 1
    env LC_ALL=C LC_MESSAGES=ru_RU.utf8 LANGUAGE=ru "$binary" > "$work/messages-c" || return 1
    diff -u "$lab/check/summary-c.expected" "$work/messages-c" || return 1
    env LC_ALL=de_DE.utf8 LANGUAGE=ru "$binary" > "$work/language-ru" || return 1
    diff -u "$lab/check/summary-ru.expected" "$work/language-ru"
}
rpm_logs() {
    local log
    for log in "$lab/logs/07-on-build.log" "$lab/logs/07-off-build.log"; do
        grep -q 'autoreconf -fisv' "$log" || return 1
        grep -q 'msgmerge' "$log" || return 1
        grep -q 'msgfmt' "$log" || return 1
        grep -q 'LC_MESSAGES/shepkin-i18n.mo' "$log" || return 1
        grep -q 'Wrote:.*\.rpm' "$log" || return 1
    done
    grep -q -- '--enable-summary' "$lab/logs/07-on-build.log" &&
        grep -q -- '--disable-summary' "$lab/logs/07-off-build.log" &&
        grep -q 'OK' "$lab/logs/07-spec-verification.log"
}
gear_sources() {
    local path
    grep -q '%{subst_enable summary}' "$lab/specs/shepkin-i18n.spec" || return 1
    grep -q 'locale/\*/LC_MESSAGES/shepkin-i18n.mo' "$lab/specs/shepkin-i18n.spec" || return 1
    if test -n "${LAB09_GEAR_DIR:-}"; then
        for path in configure.ac Makefile.am src/counter.c src/Makefile.am po/ru.po po/POTFILES.in po/Makevars po/LINGUAS; do
            cmp "$lab/$path" "$LAB09_GEAR_DIR/$path" || return 1
        done
        cmp "$lab/specs/shepkin-i18n.spec" "$LAB09_GEAR_DIR/shepkin-i18n.spec" &&
            cmp "$lab/specs/.gear/rules" "$LAB09_GEAR_DIR/.gear/rules"
    fi
}
iso_available() {
    command -v hsh-run >/dev/null && test -n "$1" && test -d "$1/chroot"
}
installed_outputs() {
    local envdir=$1 mode=$2 c_expected=plural-c ru_expected=plural-ru language expected
    if test "$mode" = on; then
        c_expected=summary-c
        ru_expected=summary-ru
    fi
    for language in C ru_RU.utf8 de_DE.utf8; do
        expected=$c_expected
        test "$language" != ru_RU.utf8 || expected=$ru_expected
        hsh-run "$envdir" -- env -u LANGUAGE LC_ALL="$language" /usr/bin/shepkin-i18n > "$work/installed.actual" || return 1
        diff -u "$lab/check/$expected.expected" "$work/installed.actual" || return 1
    done
}
installed_files() {
    hsh-run "$1" -- rpm -ql shepkin-i18n > "$work/rpm-files" || return 1
    grep -qx /usr/bin/shepkin-i18n "$work/rpm-files" &&
        grep -qx /usr/share/locale/ru/LC_MESSAGES/shepkin-i18n.mo "$work/rpm-files" &&
        hsh-run "$1" -- rpm -qf /usr/share/locale/ru/LC_MESSAGES/shepkin-i18n.mo | grep -q '^shepkin-i18n-'
}

run '1 installed locale set and package' locales_available
run '1 collation, time and numeric categories' category_checks
run '1 untranslated baseline for three languages' plain
run '2 gettext without MO files' empty_i18n
run '2 trace missing MO files in both directories' trace_search
run '3 POT messages and translator comments' pot_initial
run '3 msginit language and plural rule' po_initial
run '3 translated and original reference output' translation_initial
run '4 fuzzy, untranslated, obsolete after msgmerge' merge_states
run '4 fuzzy skipped, restored translation applied' fuzzy_behavior
run '4 make regenerates POT, PO and MO after touch' manual_chain
run '4/8 generated files excluded from Git' git_generated
run '5 three Russian forms, two English and all ten counts' plural_check
run '6 final PO complete and valid' complete_translation
run '6 native Gettext and Autotools bootstrap' bootstrap
run '6 configure, build and install summary enabled' native_build on --enable-summary
run '6 configure, build and install summary disabled' native_build off --disable-summary
run '6 config.h switch and declared languages' build_switch
run '6 PO files match LINGUAS' languages_match
run '6 installed native builds and three languages' native_output
run '6 LC_MESSAGES, LC_ALL and LANGUAGE priority' message_priority
run '7 RPM processing and two opposite switches' rpm_logs
run '7 package sources, spec and export rules' gear_sources
if iso_available "${LAB09_RPM_ON_ENV:-}"; then
    run '7 installed RPM enabled, three languages' installed_outputs "$LAB09_RPM_ON_ENV" on
    run '7 enabled RPM file list and ownership' installed_files "$LAB09_RPM_ON_ENV"
else
    skipped '7 installed RPM enabled (set LAB09_RPM_ON_ENV)'
    skipped '7 enabled RPM file ownership (set LAB09_RPM_ON_ENV)'
fi
if iso_available "${LAB09_RPM_OFF_ENV:-}"; then
    run '7 installed RPM disabled, three languages' installed_outputs "$LAB09_RPM_OFF_ENV" off
    run '7 disabled RPM file list and ownership' installed_files "$LAB09_RPM_OFF_ENV"
else
    skipped '7 installed RPM disabled (set LAB09_RPM_OFF_ENV)'
    skipped '7 disabled RPM file ownership (set LAB09_RPM_OFF_ENV)'
fi
printf 'PASS=%d FAIL=%d SKIP=%d\n' "$pass" "$fail" "$skip"
test "$fail" -eq 0
