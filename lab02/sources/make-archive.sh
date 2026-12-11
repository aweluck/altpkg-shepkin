#!/bin/bash
set -eu

source_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
destination=$(realpath "${1:-.}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
name=show-shepkin-1.0
mkdir "$work/$name"
cp "$source_dir/Show.c" "$source_dir/Makefile" "$work/$name/"
tar -czf "$destination/$name.tar.gz" -C "$work" "$name"
