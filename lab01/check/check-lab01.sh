#!/usr/bin/env bash
set -u
set -o pipefail
export LC_ALL=C

lab=$(cd -- "$(dirname -- "$0")/.." && pwd) || exit 1
# shellcheck source=/dev/null
source "$lab/env/hasher.conf" || exit 1
artifacts=/home/user/work/shepkin/artifacts
minimal="$artifacts/hello-shepkin-1.0-alt1.noarch.rpm"
manual="$artifacts/hello-shepkin-1.0-alt2.noarch.rpm"
automatic=$(find "$HSH_AUTO/repo" -name hello-shepkin-1.0-alt2.noarch.rpm -print -quit 2>/dev/null)
temp=$(mktemp -d) || exit 1
trap 'rm -rf -- "$temp"' EXIT
passes=0
failures=0

check() {
    local name=$1
    shift
    if "$@"; then
        printf 'PASS %s\n' "$name"
        ((passes += 1))
    else
        printf 'FAIL %s\n' "$name"
        ((failures += 1))
    fi
}

packages() {
    local missing=0 package
    for package in rpm apt apt-repo rpm-build rpmdevtools rpm-build-file \
        rpm-build-perl rpm-build-python3 hasher hasher-priv git-core \
        openssh-clients gcc make tree diffutils coreutils nano; do
        rpm -q "$package" >/dev/null || missing=1
    done
    return "$missing"
}

inventory() {
    test -s "$lab/env/repos.txt" &&
        test -s "$lab/env/host-packages.txt" &&
        test "$(wc -l < "$lab/env/host-packages.txt")" -eq "$(rpm -qa | wc -l)"
}

library() {
    local header link
    header=$(rpm -ql liblz4-devel | grep '/lz4\.h$' | head -1) || return 1
    link=$(rpm -ql liblz4-devel | grep '/liblz4\.so$' | head -1) || return 1
    test -f "$header" && test -L "$link" &&
        test "$(rpm -qf --qf '%{NAME}' "$header")" = liblz4-devel &&
        test "$(rpm -q --whatprovides --qf '%{NAME}' liblz4)" = liblz4
}

roles() {
    local builder rooter
    builder=$(hsh-run "$HSH_MANUAL" -- id -un) || return 1
    rooter=$(hsh-run --rooter "$HSH_MANUAL" -- id -un) || return 1
    test -n "$builder" && test "$builder" != "$rooter" && test "$rooter" = root
}

rpm_tree() {
    # shellcheck disable=SC2016
    hsh-run "$HSH_MANUAL" -- sh -ec '
        top=$(rpm --eval "%_topdir")
        for dir in BUILD SOURCES SPECS RPMS SRPMS; do
            test -d "$top/$dir"
        done
    '
}

minimal_metadata() {
    local files
    files=$(rpm -qp --qf '[%{FILENAMES}\n]' "$minimal") || return 1
    test -z "$files" &&
        test "$(rpm -qp --qf '%{NAME} %{VERSION} %{RELEASE} %{LICENSE}' "$minimal")" \
            = 'hello-shepkin 1.0 alt1 MIT'
}

computed_requirements() {
    local requirements
    requirements=$(rpm -qp --requires "$manual") || return 1
    test -n "$requirements" && ! grep -qiE '^[[:space:]]*Requires[[:space:]]*:' \
        "$lab/specs/hello-shepkin.spec"
}

exercise_package() {
    # shellcheck disable=SC2016
    hsh-run --rooter "$HSH_MANUAL" -- sh -ec '
        release=$1
        package=hello-shepkin
        if rpm -q "$package" >/dev/null; then
            echo "Package is already installed in the laboratory Hasher." >&2
            exit 1
        fi
        rpm -i "/usr/src/RPM/RPMS/noarch/$package-1.0-$release.noarch.rpm"
        trap '\''rpm -e "$package"'\'' EXIT
        rpm -q "$package" >&2
        if test "$release" = alt1; then
            if which "$package" >/dev/null 2>&1; then exit 1; fi
        else
            test "$(which "$package")" = /usr/bin/hello-shepkin
            "$package"
            rpm -e "$package"
            trap - EXIT
            if which "$package" >/dev/null 2>&1; then exit 1; fi
            ! "$package" >/dev/null 2>&1
        fi
    ' sh "$1"
}

program_output() {
    exercise_package alt2 > "$temp/actual.txt" &&
        diff -u "$lab/check/expected.txt" "$temp/actual.txt"
}

compare_rpm() {
    local file kind
    test -s "$automatic" || return 1
    for kind in manual automatic; do
        file=$manual
        if test "$kind" = automatic; then file=$automatic; fi
        rpm -qp --qf '%{NAME} %{VERSION} %{RELEASE}\n' "$file" > "$temp/$kind.nvr" || return 1
        rpm -qpl "$file" | sort > "$temp/$kind.files" || return 1
        rpm -qp --requires "$file" | sort > "$temp/$kind.requires" || return 1
    done
    diff -u "$temp/manual.nvr" "$temp/automatic.nvr" &&
        diff -u "$temp/manual.files" "$temp/automatic.files" &&
        diff -u "$temp/manual.requires" "$temp/automatic.requires"
}

compare_payload() {
    local kind file
    for kind in manual automatic; do
        file=$manual
        if test "$kind" = automatic; then file=$automatic; fi
        mkdir "$temp/$kind" || return 1
        (cd "$temp/$kind" && rpm2cpio "$file" | cpio -id --quiet) || return 1
    done
    (cd "$temp/manual" && sha256sum usr/bin/hello-shepkin) > "$temp/manual.sha" || return 1
    (cd "$temp/automatic" && sha256sum usr/bin/hello-shepkin) > "$temp/auto.sha" || return 1
    diff -u "$temp/manual.sha" "$temp/auto.sha"
}

compare_systems() {
    rpm -qa | sort > "$temp/host" || return 1
    hsh-run "$HSH_MANUAL" -- rpm -qa | sort > "$temp/hasher" || return 1
    comm -23 "$temp/host" "$temp/hasher" > "$temp/host-only" || return 1
    test "$(wc -l < "$temp/hasher")" -lt "$(wc -l < "$temp/host")" &&
        grep -Eq '^(hasher|git-core|openssh-clients)-' "$temp/host-only"
}

check '2: p11 repositories' bash -o pipefail -c 'apt-repo | grep p11/branch >/dev/null'
check '2: required packages' packages
check '2: hasher-privd enabled' systemctl is-enabled --quiet hasher-privd
check '2: hasher-privd active' systemctl is-active --quiet hasher-privd
check '2: host inventory' inventory
check '3: library, symlink, header and provider' library
# shellcheck disable=SC2016
check '4: service groups' bash -c 'g=" $(id -nG) "; [[ $g == *" hashman "* && $g == *" user_a "* && $g == *" user_b "* ]]'
check '4: Hasher users' roles
check '4: RPM tree' rpm_tree
check '4: init log' test -s "$lab/logs/04-initroot.log"
check '4: tree utility' hsh-run "$HSH_MANUAL" -- which tree
check '5: minimal RPM' test -s "$minimal"
check '5: minimal SRPM' test -s "$artifacts/hello-shepkin-1.0-alt1.src.rpm"
check '5: metadata and empty payload' minimal_metadata
check '5: installation without executable' exercise_package alt1
check '6: one executable in /usr/bin' test "$(rpm -qpl "$manual")" = /usr/bin/hello-shepkin
check '6: computed requirements' computed_requirements
check '6: output, installation and removal' program_output
check '7: manual SRPM' test -s "$artifacts/hello-shepkin-1.0-alt2.src.rpm"
check '7: NVR, file list and runtime requirements' compare_rpm
check '7: SHA-256 of extracted payload' compare_payload
check '7: host and isolated installed packages' compare_systems

printf 'Total %d, PASS %d, FAIL %d\n' "$((passes + failures))" "$passes" "$failures"
test "$failures" -eq 0
