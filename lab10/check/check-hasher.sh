#!/bin/bash
set -eu
export LC_ALL=C
lab=$(cd "$(dirname "$0")/.." && pwd)
if ! command -v hsh-run >/dev/null || ! command -v gear-hsh >/dev/null; then
    echo 'Hasher/GEAR unavailable'
    exit 77
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mode=$1
case "$mode" in
    teaching)
        work=${LAB10_TEACHING_INSTALL:-}
        expected="$lab/patchlab/task5/patched.expected"
        package=shepkin-patchdemo
        nvr=shepkin-patchdemo-1.0-alt2
        ;;
    project)
        work=${LAB10_PROJECT_INSTALL:-}
        package=sfeed
        nvr=sfeed-2.4-alt1
        ;;
    *) exit 2 ;;
esac

# A prepared Hasher can be supplied for repeated acceptance tests.
# Otherwise build the package in fresh Hasher environments.
if [[ -z $work ]]; then
    root=${LAB10_HASHER_ROOT:-$HOME/.tmp/.private}
    if [[ ! -d $root || ! -w $root ]]; then
        echo 'Hasher work directory unavailable'
        exit 77
    fi
    build=$(mktemp -d "$root/lab10-build.XXXXXX")
    work=$(mktemp -d "$root/lab10-install.XXXXXX")
    cleanup() {
        hsh --cleanup-only "$build" >/dev/null 2>&1 || true
        hsh --cleanup-only "$work" >/dev/null 2>&1 || true
        rmdir "$build" "$work" 2>/dev/null || true
        rm -rf "$tmp"
    }
    trap cleanup EXIT
    config=()
    if [[ -n ${LAB10_HASHER_APT_CONFIG:-} ]]; then
        config+=(--apt-config="$LAB10_HASHER_APT_CONFIG")
    fi
    if [[ $mode == teaching ]]; then
        git clone --branch dev "$lab/patchlab/task5/teaching.bundle" "$tmp/gear"
    elif [[ -n ${LAB10_GEAR_DIR:-} ]]; then
        git clone "$LAB10_GEAR_DIR" "$tmp/gear"
    else
        if ! timeout 30 git ls-remote https://github.com/aweluck/shepkin-sfeed.git HEAD >/dev/null; then
            echo 'GitHub is unavailable'
            exit 77
        fi
        timeout 120 git clone --branch dev https://github.com/aweluck/shepkin-sfeed.git "$tmp/gear"
    fi
    if ! timeout 600 hsh --initroot-only "${config[@]}" "$work"; then
        echo 'Hasher initialization resource unavailable'
        exit 77
    fi
    (cd "$tmp/gear" && timeout 600 gear-hsh -v "${config[@]}" --packager='Shepkin V.A. <shepkin@altlinux.org>' "$build")
    rpmfile=$(find "$build/repo" -path '*/RPMS.hasher/*' -name "$nvr.*.rpm" -print -quit)
    test -f "$rpmfile"
    if [[ $mode == project ]]; then
        hsh-install "$work" curl iconv coreutils gawk findutils grep sed libtinfo6
    fi
    hsh-copy --workdir="$work" "$rpmfile" /usr/src/
    hsh-run --rooter "$work" -- rpm -ivh "/usr/src/$(basename "$rpmfile")"
fi

test "$(hsh-run "$work" -- rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}' "$package")" = "$nvr"
# Hasher maps root ownership to its allocated host users and groups.
hsh-run "$work" -- rpm -V --nouser --nogroup "$package"
if [[ $mode == teaching ]]; then
    hsh-run "$work" -- /usr/bin/shepkin-patchdemo > "$tmp/actual"
    cmp "$tmp/actual" "$expected"
else
    name="lab10-check-$$"
    mkdir "$tmp/$name"
    cp "$lab/check/project-data/"* "$tmp/$name/"
    tar -C "$tmp" -czf "$tmp/$name.tar.gz" "$name"
    hsh-copy --workdir="$work" "$tmp/$name.tar.gz" /usr/src/
    hsh-run "$work" -- tar -C /tmp -xzf "/usr/src/$name.tar.gz"
    hsh-run "$work" -- bash "/tmp/$name/check-sfeed.sh" /usr/bin/sfeed
fi
