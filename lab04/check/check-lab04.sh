#!/bin/bash

set -u
set -o pipefail
lab=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd) || exit 1
fixtures="$lab/check"
temp_demo="$lab/sources/temp-demo.sh"
todo="$lab/sources/shepkin-todo"
spec="$lab/specs/shepkin-todo.spec"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
pass=0 fail=0 skip=0

check() {
    local title=$1
    shift
    if "$@"; then
        printf 'PASS %s\n' "$title"
        ((pass += 1))
    else
        printf 'FAIL %s\n' "$title"
        ((fail += 1))
    fi
}

omit() {
    printf 'SKIP %s (%s)\n' "$1" "$2"
    ((skip += 1))
}

command_types() (
    shopt -s expand_aliases
    alias lab04_ll='ls -l'
    [[ $(type -t cd) == builtin && $(type -t read) == builtin &&
       $(type -t echo) == builtin && $(type -t lab04_ll) == alias ]] &&
    [[ $(type -P grep) && $(type -P ls) && $(type -P sort) ]] &&
    rpm -qf "$(type -P echo)" "$(type -P grep)" "$(type -P ls)" "$(type -P sort)" >/dev/null
)

# The child shell expands its own environment.
# shellcheck disable=SC2016
variables() (
    unset LAB04_VALUE
    LAB04_VALUE=parent
    bash -c '[[ -z ${LAB04_VALUE+x} ]]' || return 1
    export LAB04_VALUE
    bash -c '[[ $LAB04_VALUE == parent ]] && LAB04_VALUE=child' &&
    [[ $LAB04_VALUE == parent ]]
)

expansions() {
    local V=alpha/beta/gamma/delta
    printf '%s\n' "${V#*/}" "${V##*/}" "${V%/*}" "${V%%/*}" |
        diff -u "$fixtures/1-expansion.expected" -
}

# The different ordering of redirections is intentional.
# shellcheck disable=SC2069
redirections() (
    cd -- "$lab" || return 1
    LC_ALL=C ls -d sources no-such-path > "$tmp/first" 2>&1
    { LC_ALL=C ls -d sources no-such-path 2>&1 > "$tmp/second"; } > "$tmp/stderr"
    [[ $(cat "$tmp/second") == sources ]] &&
    grep -q no-such-path "$tmp/stderr" &&
    grep -q no-such-path "$tmp/first" &&
    ! cmp -s "$tmp/first" "$tmp/second"
)

pipeline() {
    ps -p 1 -o comm= | tr '[:lower:]' '[:upper:]' | sort |
        diff -u "$fixtures/1-pipeline.expected" -
}

temp_names() {
    local dir first second
    dir=$(mktemp -d "$tmp/names.XXX") || return 1
    first=$(TMPDIR="$dir" "$temp_demo") || return 1
    second=$(TMPDIR="$dir" "$temp_demo") || return 1
    first=${first%%$'\n'*}
    second=${second%%$'\n'*}
    [[ $first == "File: $dir/"* && $second == "File: $dir/"* &&
       $first != "$second" && ! -e ${first#File: } && ! -e ${second#File: } ]]
}

permissions() (
    umask 022
    local f d
    f=$(mktemp "$tmp/file.XXX") && d=$(mktemp -d "$tmp/dir.XXX") &&
    [[ $(stat -c %a "$f") == 600 && $(stat -c %a "$d") == 700 ]]
)

temp_exit() {
    local mode=$1 expected=$2 dir output file status
    dir=$(mktemp -d "$tmp/exit.XXX") || return 1
    output=$(TMPDIR="$dir" "$temp_demo" "$mode" 2>"$dir/stderr")
    status=$?
    file=${output%%$'\n'*}
    [[ $status == "$expected" && $file == "File: $dir/"* && ! -e ${file#File: } ]]
}

signal_exit() {
    local signal=$1 expected=$2 dir fifo fd pid line file status attempt
    dir=$(mktemp -d "$tmp/signal.XXX") || return 1
    fifo="$dir/input"
    mkfifo "$fifo" && exec {fd}<>"$fifo" || return 1
    TMPDIR="$dir" env --default-signal=INT,TERM "$temp_demo" normal wait <&"$fd" >"$dir/out" 2>&1 &
    pid=$!
    for ((attempt=0; attempt<50; attempt++)); do
        if grep -q '^File: ' "$dir/out"; then
            break
        fi
        sleep 0.1
    done
    line=$(head -n 1 "$dir/out")
    file=${line#File: }
    if [[ $file != "$dir/"* || ! -f $file ]]; then
        kill -TERM "$pid" 2>/dev/null
        exec {fd}>&-
        wait "$pid" 2>/dev/null
        return 1
    fi
    kill -s "$signal" "$pid" || return 1
    exec {fd}>&-
    wait "$pid" 2>/dev/null
    status=$?
    [[ $status == "$expected" && ! -e $file ]]
}

templates() {
    local dry f
    dry=$(mktemp -u "$tmp/dry.XXX") &&
    [[ ! -e $dry ]] &&
    f=$(mktemp "$tmp/valid.XXX") &&
    [[ -f $f ]] &&
    ! mktemp "$tmp/invalid.XX" 2>"$tmp/template.err" &&
    [[ -s $tmp/template.err ]]
}

join_locale_error() {
    local national=$1
    LC_ALL="$national" sort -k1,1 "$lab/logs/3-keys-a.txt" >"$tmp/national" &&
    LC_ALL=C sort -k1,1 "$lab/logs/3-keys-b.txt" >"$tmp/b" || return 1
    if LC_ALL=C join --check-order "$tmp/national" "$tmp/b" 2>"$tmp/join.err" >"$tmp/bad"; then
        return 1
    fi
    grep -qi 'not sorted' "$tmp/join.err"
}

join_correct() {
    LC_ALL=C sort -k1,1 "$lab/logs/3-keys-a.txt" >"$tmp/a" &&
    LC_ALL=C sort -k1,1 "$lab/logs/3-keys-b.txt" >"$tmp/b" &&
    LC_ALL=C join --check-order "$tmp/a" "$tmp/b" 2>"$tmp/join.fixed.err" >"$tmp/joined" &&
    [[ ! -s $tmp/join.fixed.err ]] &&
    diff -u "$fixtures/3-join.expected" "$tmp/joined"
}

join_counts() {
    LC_ALL=C sort -k1,1 "$lab/logs/3-user.txt" > "$tmp/user.sorted" &&
    LC_ALL=C sort -k1,1 "$lab/logs/3-command.txt" > "$tmp/command.sorted" &&
    LC_ALL=C join --check-order "$tmp/user.sorted" "$tmp/command.sorted" >"$tmp/processes" || return 1
    local keys rows
    keys=$(cut -d' ' -f1 "$tmp/processes" | LC_ALL=C sort -u | wc -l) || return 1
    rows=$(wc -l < "$tmp/processes") || return 1
    (( keys > 0 && rows == keys && rows == $(wc -l < "$tmp/user.sorted") ))
}

text_tools() {
    cut -d' ' -f1,3 "$fixtures/3-join.expected" |
        LC_ALL=C tr '[:lower:]' '[:upper:]' | tr -d '[:blank:]' >"$tmp/compact" &&
    diff -u "$fixtures/3-compact.expected" "$tmp/compact" &&
    head -n 2 "$tmp/compact" >"$tmp/head" &&
    tail -n 2 "$tmp/compact" >"$tmp/tail" &&
    cat "$tmp/head" "$tmp/tail" | diff -u "$fixtures/3-compact.expected" -
}

hex_values() {
    local fragment="$lab/sources/fragment.txt"
    hexdump -v -e '1/1 "%02x "' "$fragment" | tr -d '[:space:]' >"$tmp/hexdump" &&
    od -v -An -tx1 "$fragment" | tr -d '[:space:]' >"$tmp/od" &&
    xxd -p "$fragment" | tr -d '[:space:]' >"$tmp/xxd" &&
    [[ $(cat "$tmp/xxd") == 414c5420340a ]] &&
    diff -u "$tmp/hexdump" "$tmp/od" && diff -u "$tmp/od" "$tmp/xxd"
}

hex_owners() {
    local tool owner
    local -A packages=()
    for tool in hexdump od xxd; do
        owner=$(rpm -q --qf '%{NAME}' -f "$(type -P "$tool")") || return 1
        packages["$owner"]=1
    done
    (( ${#packages[@]} == 3 ))
}

redirection_loss() {
    cp "$lab/sources/sponge.txt" "$tmp/truncate" || return 1
    # shellcheck disable=SC2094
    sort <"$tmp/truncate" >"$tmp/truncate" &&
    [[ ! -s $tmp/truncate ]]
}

sponge_ok() {
    cp "$lab/sources/sponge.txt" "$tmp/sponge" &&
    LC_ALL=C sort "$tmp/sponge" | sponge "$tmp/sponge" &&
    diff -u "$fixtures/3-sponge.expected" "$tmp/sponge"
}

utf8_ok() {
    isutf8 "$lab/sources/fragment.txt" || return 1
    printf '\377\n' >"$tmp/invalid-utf8"
    ! isutf8 "$tmp/invalid-utf8" 2>/dev/null
}

todo_create() {
    local -x XDG_CONFIG_HOME="$tmp/create"
    [[ ! -e $XDG_CONFIG_HOME ]] &&
    "$todo" list >/dev/null &&
    [[ -d $XDG_CONFIG_HOME/shepkin-todo && -f $XDG_CONFIG_HOME/shepkin-todo/tasks.txt ]]
}

todo_sequence() {
    local -x XDG_CONFIG_HOME="$tmp/cli"
    "$todo" add 'Первая задача' &&
    "$todo" add 'Вторая задача с пробелами' &&
    "$todo" add 'Третья задача' &&
    "$todo" 'done' 2 &&
    "$todo" list >"$tmp/todo-result" &&
    diff -u "$fixtures/todo.expected" "$tmp/todo-result" &&
    grep -Fxq '2|done|Вторая задача с пробелами' "$XDG_CONFIG_HOME/shepkin-todo/tasks.txt" &&
    "$todo" list | diff -u "$fixtures/todo.expected" -
}

todo_errors() {
    local -x XDG_CONFIG_HOME="$tmp/errors"
    "$todo" add 'a b' >/dev/null &&
    "$todo" add 'a b' >/dev/null &&
    "$todo" 'done' 2 >/dev/null &&
    grep -Fxq '1|todo|a b' "$XDG_CONFIG_HOME/shepkin-todo/tasks.txt" &&
    grep -Fxq '2|done|a b' "$XDG_CONFIG_HOME/shepkin-todo/tasks.txt" &&
    ! "$todo" add ' ' >"$tmp/error-out" 2>"$tmp/error-err" &&
    [[ ! -s $tmp/error-out && -s $tmp/error-err ]] &&
    ! "$todo" add 'a|b' >/dev/null 2>&1 &&
    ! "$todo" add >/dev/null 2>&1 &&
    ! "$todo" 'done' 12 >/dev/null 2>&1 &&
    ! "$todo" unknown >/dev/null 2>&1
}

pty_menu() {
    local -x XDG_CONFIG_HOME="$tmp/ui" TMPDIR="$tmp/ui-tmp" TERM=xterm SHELL=/bin/bash
    local command
    printf -v command 'exec %q' "$todo"
    mkdir -- "$TMPDIR" || return 1
    { sleep 1; printf '\033'; } |
        timeout 10 script -qec "$command" "$tmp/ui.typescript" >/dev/null &&
    grep -aq 'Shepkin TODO' "$tmp/ui.typescript" &&
    [[ -f $XDG_CONFIG_HOME/shepkin-todo/tasks.txt ]] &&
    [[ -z $(find "$TMPDIR" -mindepth 1 -print -quit) ]]
}

spec_rules() {
    grep -Eq '^Source0:[[:space:]]+shepkin-todo$' "$spec" &&
    grep -Eq '^BuildArch:[[:space:]]+noarch$' "$spec" &&
    ! grep -Eiq '^[[:space:]]*(BuildRequires|Requires|AutoReq|AutoReqProv)(:|\()' "$spec" &&
    grep -Fq 'install -D -m755 %SOURCE0 %buildroot%_bindir/shepkin-todo' "$spec"
}

printf '\nЛокальные проверки\n'
check '1.2 Классы и владельцы команд' command_types
check '1.3 Наследование окружения' variables
check '1.4 Подстановки параметров' expansions
check '1.5 Порядок перенаправлений' redirections
check '1.6 Конвейер и эталон' pipeline
check '2.1 Уникальные имена' temp_names
check '2.4 Права временных объектов' permissions
check '2.3 Штатное завершение' temp_exit normal 0
check '2.3 Завершение с ошибкой' temp_exit error 7
check '2.3 Очистка после SIGINT' signal_exit INT 130
check '2.3 Очистка после SIGTERM' signal_exit TERM 143
check '2.5 Сухой прогон и шаблоны' templates
national=$(locale -a | grep -Exim1 'ru_RU\.utf-?8')
if [[ $national ]]; then
    check '3.2 Диагностика порядка сортировки' join_locale_error "$national"
else
    omit '3.2 Диагностика порядка сортировки' 'Локаль ru_RU.UTF-8 отсутствует'
fi
check '3.2 Объединение в C и эталон' join_correct
check '3.2 Количество совпавших процессов' join_counts
check '3.3 Текстовые преобразования' text_tools
check '3.4 Байты трёх представлений' hex_values
check '3.4 Пакеты-владельцы преобразователей' hex_owners
check '3.5 Потеря данных при записи через >' redirection_loss
check '4.3 Первое создание каталога и файла' todo_create
check '4.4 Список, пробелы, статус и повторный запуск' todo_sequence
check '4.4 Диагностика и различение одинакового текста' todo_errors

printf '\nДополнительные утилиты\n'
if command -v sponge >/dev/null; then
    check '3.5 Восстановление потока через sponge' sponge_ok
else
    omit '3.5 sponge' 'Утилита sponge отсутствует'
fi
if command -v isutf8 >/dev/null; then
    check '3.5 Корректный и некорректный UTF-8' utf8_ok
else
    omit '3.5 isutf8' 'Утилита isutf8 отсутствует'
fi

printf '\nПсевдотерминал\n'
if command -v script >/dev/null && command -v dialog >/dev/null && [[ -c /dev/ptmx ]]; then
    check '4.5 Меню, протокол и удаление временного файла' pty_menu
else
    omit '4.5 Диалог в PTY' 'Требуются script, dialog и /dev/ptmx'
fi

printf '\nHasher и RPM\n'
check '5.2 Источник и отсутствие явных зависимостей' spec_rules

gear_repo=${LAB04_GEAR_REPO:-}
gear_url=${LAB04_GEAR_URL:-}
hasher_root=${LAB04_HASHER_ROOT:-}
hasher_args=(--packager='Shepkin V.A. <shepkin@altlinux.org>')
if [[ -n ${LAB04_HASHER_CACHE:-} ]]; then
    hasher_args+=(--cache-dir="$LAB04_HASHER_CACHE")
fi
if [[ -n ${LAB04_APT_CONFIG:-} ]]; then
    hasher_args+=(--apt-config="$LAB04_APT_CONFIG")
fi
if [[ ${LAB04_NO_SISYPHUS_CHECK:-0} == 1 ]]; then
    hasher_args+=(--no-sisyphus-check)
fi

workspace() {
    local prefix resolved
    prefix=$(realpath -m "$HOME/.tmp/.private") || return 1
    resolved=$(realpath -m "$hasher_root") || return 1
    [[ $resolved == "$prefix/"* ]] || return 1
    mkdir -p -- "$resolved" || return 1
    auto=$(mktemp -d "$resolved/check.XXX") &&
    mkdir -- "$auto"/{direct,install,old,new,remote}
}

find_rpm() {
    find "$1/repo" -type f -name "shepkin-todo-$2.noarch.rpm" -print -quit
}

build_direct() {
    local top="$tmp/RPM"
    mkdir -p "$top"/{SOURCES,SPECS,BUILD,SRPMS,RPMS} &&
    install -m755 "$todo" "$top/SOURCES/shepkin-todo" &&
    rpmbuild -bs --define "_topdir $top" "$spec" &&
    hsh --lazy "${hasher_args[@]}" --workdir="$auto/direct" "$top/SRPMS/shepkin-todo-1.0-alt1.src.rpm" || return 1
    original=$(find_rpm "$auto/direct" 1.0-alt1)
    [[ -f $original ]] &&
    ! hsh-run --workdir="$auto/direct" -- rpm -q dialog
}

automatic_requires() {
    local deps
    deps=$(rpm -qp --requires "$original") || return 1
    grep -Fxq /bin/bash <<< "$deps" &&
    grep -Eq '^coreutils([[:space:]]|$)' <<< "$deps" &&
    grep -Eq '^sed([[:space:]]|$)' <<< "$deps" &&
    grep -Eq '^dialog([[:space:]]|$)' <<< "$deps"
}

copy_rpm() {
    mkdir -p -- "$1/chroot/.in" &&
    cp -- "$2" "$1/chroot/.in/"
}

rpm_install() {
    hsh-run --rooter --workdir="$1" -- rpm -i "/.in/${2##*/}"
}

prepare_install() {
    hsh "${hasher_args[@]}" --initroot-only --workdir="$1" &&
    hsh-install --workdir="$1" coreutils sed grep util-linux
}

negative_install() {
    local chroot="$auto/install"
    prepare_install "$chroot" &&
    copy_rpm "$chroot" "$original" || return 1
    if hsh-run --workdir="$chroot" -- rpm -q dialog; then
        return 1
    fi
    if rpm_install "$chroot" "$original" >"$tmp/refused" 2>&1; then
        return 1
    fi
    cat "$tmp/refused"
    grep -Eqi 'dialog.*(needed|требуется)' "$tmp/refused"
}

operations_installed() {
    local chroot=$1 variant=$2 result
    local -a installed=(hsh-run "--workdir=$chroot" -- env XDG_CONFIG_HOME="/tmp/lab04-$variant" shepkin-todo)
    if [[ $variant == new ]]; then
        result=$("${installed[@]}" count) && [[ $result == 0 ]] || return 1
    fi
    "${installed[@]}" add 'Первая задача' &&
    "${installed[@]}" add 'Вторая задача с пробелами' &&
    "${installed[@]}" add 'Третья задача' &&
    "${installed[@]}" 'done' 2 &&
    "${installed[@]}" list | diff -u "$fixtures/todo.expected" - || return 1
    if [[ $variant == new ]]; then
        result=$("${installed[@]}" count) && [[ $result == 2 ]] &&
        "${installed[@]}" 'done' 1 &&
        "${installed[@]}" 'done' 3 &&
        result=$("${installed[@]}" count) && [[ $result == 0 ]]
    else
        if "${installed[@]}" count >"$tmp/count-output" 2>"$tmp/count-error"; then
            return 1
        fi
        [[ ! -s $tmp/count-output ]] && grep -q count "$tmp/count-error"
    fi
}

positive_install() {
    local chroot="$auto/install"
    hsh-install --workdir="$chroot" dialog &&
    copy_rpm "$chroot" "$original" &&
    rpm_install "$chroot" "$original" &&
    hsh-run --workdir="$chroot" -- test -x /usr/bin/shepkin-todo &&
    operations_installed "$chroot" old
}

gear_refs() {
    git -C "$gear_repo" rev-parse --verify 'refs/tags/1.0-alt1^{commit}' &&
    git -C "$gear_repo" rev-parse --verify 'refs/tags/1.1-alt2^{commit}' &&
    [[ $(git -C "$gear_repo" cat-file -t refs/tags/1.1-alt2) == tag ]] &&
    { git -C "$gear_repo" show-ref --verify --quiet refs/heads/srpms ||
        git -C "$gear_repo" show-ref --verify --quiet refs/remotes/origin/srpms; } &&
    git -C "$gear_repo" symbolic-ref --quiet HEAD >/dev/null
}

gear_rules() {
    git -C "$gear_repo" show '1.0-alt1:.gear/rules' | grep -Eq '^copy:[[:space:]]+shepkin-todo' &&
    git -C "$gear_repo" show '1.0-alt1:shepkin-todo' | diff -u "$todo" - &&
    git -C "$gear_repo" show '1.0-alt1:shepkin-todo.spec' | grep -Fx 'Version: 1.0'
}

gear_message() {
    local change
    change=$(git -C "$gear_repo" show '1.1-alt2:shepkin-todo.spec' |
        awk '/^%changelog/ {getline; getline; sub(/^- /,""); print; exit}') || return 1
    [[ -n $change ]] &&
    git -C "$gear_repo" log -1 --format=%B '1.1-alt2^{commit}' | grep -Fq -- "$change"
}

gear_build() (
    local repo=$1 prefix=$2 version=$3
    cd -- "$repo" || return 1
    gear-hsh --lazy "${hasher_args[@]}" --workdir="$prefix" || return 1
    local binary
    binary=$(find_rpm "$prefix" "$version") || return 1
    [[ -f $binary && $(rpm -qp --qf '%{NAME} %{VERSION}-%{RELEASE} %{ARCH}' "$binary") == "shepkin-todo $version noarch" ]]
)

build_tag() {
    local version=$1 prefix=$2 clone="$tmp/gear-$1"
    git clone --quiet --branch "$version" -- "$gear_repo" "$clone" &&
    gear_build "$clone" "$prefix" "$version"
}

compare_rpms() {
    local gear_rpm
    gear_rpm=$(find_rpm "$auto/old" 1.0-alt1) || return 1
    local fmt='%{NAME} %{VERSION} %{RELEASE} %{ARCH}\n'
    rpm -qp --qf "$fmt" "$original" >"$tmp/direct-meta" &&
    rpm -qp --qf "$fmt" "$gear_rpm" >"$tmp/gear-meta" &&
    diff -u "$tmp/direct-meta" "$tmp/gear-meta" &&
    rpm -qpl "$original" | LC_ALL=C sort >"$tmp/direct-files" &&
    rpm -qpl "$gear_rpm" | LC_ALL=C sort >"$tmp/gear-files" &&
    diff -u "$tmp/direct-files" "$tmp/gear-files" &&
    rpm -qp --requires "$original" | LC_ALL=C sort >"$tmp/direct-req" &&
    rpm -qp --requires "$gear_rpm" | LC_ALL=C sort >"$tmp/gear-req" &&
    diff -u "$tmp/direct-req" "$tmp/gear-req"
}

test_version() {
    local version=$1 chroot=$2 variant=$3 binary
    binary=$(find_rpm "$chroot" "$version") || return 1
    [[ -f $binary ]] &&
    hsh-install --workdir="$chroot" coreutils sed grep util-linux dialog &&
    copy_rpm "$chroot" "$binary" &&
    rpm_install "$chroot" "$binary" &&
    operations_installed "$chroot" "$variant"
}

network_tags() {
    git ls-remote --exit-code --tags "$gear_url" 'refs/tags/1.0-alt1' &&
    git ls-remote --exit-code --tags "$gear_url" 'refs/tags/1.1-alt2'
}

remote_build() {
    git clone --quiet -- "$gear_url" "$tmp/remote" &&
    gear_build "$tmp/remote" "$auto/remote" 1.1-alt2
}

auto='' original=''
available=
if [[ -z $hasher_root ]]; then
    omit '5.1–5.5 Сборка и установка RPM' 'Не задан LAB04_HASHER_ROOT'
elif ! command -v hsh >/dev/null || ! systemctl is-active --quiet hasher-privd; then
    omit '5.1–5.5 Сборка и установка RPM' 'Hasher или его служба недоступны'
else
    check '5.1 Выделенное окружение Hasher' workspace
    if [[ $auto ]]; then
        available=yes
        check '5.3 Сборка SRPM и RPM, отсутствие dialog' build_direct
        check '5.4 Автоматические зависимости' automatic_requires
        check '5.5 Отказ RPM без dialog' negative_install
        check '5.5 Установка dialog и запуск пакета' positive_install
    fi
fi

printf '\nGEAR\n'
if [[ -z $gear_repo ]]; then
    omit '6–7 Проверка GEAR' 'Не задан LAB04_GEAR_REPO'
else
    check '6.3, 7.3 Ветви и оба тега' gear_refs
    check '6.4 Правила, сценарий и spec-файл' gear_rules
    check '7.3 Сообщение коммита из changelog' gear_message
    if [[ $available ]] && command -v gear-hsh >/dev/null; then
        check '6.5 Сборка первоначального тега' build_tag 1.0-alt1 "$auto/old"
        check '6.6 Метаданные, файлы и зависимости' compare_rpms
        check '7.4 Сборка и метаданные новой версии' build_tag 1.1-alt2 "$auto/new"
        check '7.4 Установленная новая версия и count' test_version 1.1-alt2 "$auto/new" new
        check '7.5 Установленная старая версия без count' test_version 1.0-alt1 "$auto/old" old
    else
        omit '6.5–7.5 Сборка и установка версий GEAR' 'Недоступны gear-hsh или выделенное окружение Hasher'
    fi
fi

printf '\nСетевые проверки\n'
if [[ -z $gear_url ]]; then
    omit '7.6 Сетевой GEAR' 'Не задан LAB04_GEAR_URL'
elif ! curl -fsS --max-time 10 -o /dev/null https://github.com; then
    omit '7.6 Сетевой GEAR' 'GitHub недоступен по HTTPS'
else
    check '7.6 Оба опубликованных тега' network_tags
    if [[ $available ]] && command -v gear-hsh >/dev/null; then
        check '7.6 Сборка из свежего клона' remote_build
    else
        omit '7.6 Сборка из свежего клона' 'Недоступны gear-hsh или выделенное окружение Hasher'
    fi
fi

printf '\nPASS=%d FAIL=%d SKIP=%d TOTAL=%d\n' "$pass" "$fail" "$skip" "$((pass + fail + skip))"
(( fail == 0 ))
