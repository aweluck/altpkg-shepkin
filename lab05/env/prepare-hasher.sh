#!/bin/bash
set -euo pipefail

workdir="$HOME/.tmp/.private/shepkin-lab05"
apt_config=
mountpoints=
packages=(gcc glibc-devel make gdb gdb-common gdbserver binutils file)
shell_options=()
init_options=()
number=2

usage() {
    echo "Usage: $0 [-w directory] [-p 'packages'] [-r] [-m proc] [-a apt.conf] [-n 0|2] [-- command]"
}

options=$(getopt -o w:p:rm:a:n:h --long workdir:,packages:,rooter,mountpoints:,apt-config:,number:,help -- "$@")
eval set -- "$options"
while true; do
    case "$1" in
        -w|--workdir) workdir=$2; shift 2 ;;
        -p|--packages)
            read -r -a extra_packages <<< "$2"
            for package in "${extra_packages[@]}"; do
                [[ $package =~ ^[[:alnum:]][[:alnum:].+_-]*$ ]] || exit 2
            done
            packages+=("${extra_packages[@]}")
            shift 2
            ;;
        -r|--rooter) shell_options+=(--rooter); shift ;;
        -m|--mountpoints) mountpoints=$2; shift 2 ;;
        -a|--apt-config) apt_config=$2; shift 2 ;;
        -n|--number) number=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
    esac
done

case "$mountpoints" in
    "") ;;
    proc|/proc) shell_options+=(--mountpoints=/proc) ;;
    *) usage >&2; exit 2 ;;
esac
case "$number" in
    0|2) common_options=(--number="$number") ;;
    *) usage >&2; exit 2 ;;
esac

workdir=$(realpath -m -- "$workdir")
prefix=$(realpath -m -- "$HOME/.tmp/.private")
case "$workdir" in
    "$prefix"/shepkin-lab05*) ;;
    *) echo "Use a dedicated shepkin-lab05 directory under $prefix" >&2; exit 2 ;;
esac
if [[ -n $apt_config ]]; then
    init_options+=(--apt-config="$apt_config")
fi

if [[ ! -f $workdir/chroot/etc/os-release ]]; then
    mkdir -p -- "$workdir"
    hsh "${init_options[@]}" "${common_options[@]}" --init --workdir="$workdir"
else
    echo "Using existing Hasher: $workdir"
fi

# hsh-copy 1.7.7 resolves the service pair from the workdir.
hsh-copy --workdir="$workdir" --rooter /etc/resolv.conf /etc/resolv.conf
if ! hsh-run "${common_options[@]}" --workdir="$workdir" -- rpm -q "${packages[@]}"; then
    hsh-install "${common_options[@]}" --workdir="$workdir" "${packages[@]}"
    hsh-run "${common_options[@]}" --workdir="$workdir" -- rpm -q "${packages[@]}"
fi

if (($#)); then
    exec hsh-run "${common_options[@]}" "${shell_options[@]}" --workdir="$workdir" -- "$@"
fi
exec hsh-shell "${common_options[@]}" "${shell_options[@]}" --workdir="$workdir"
