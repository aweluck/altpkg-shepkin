#!/bin/bash
set -eu
export LC_ALL=C TZ=UTC
data=$(cd "$(dirname "$0")" && pwd)
program=$(command -v "${1:-sfeed}")
program=$(realpath "$program")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for format in rss atom; do
    "$program" < "$data/$format.xml" > "$tmp/$format.out"
    cmp "$tmp/$format.out" "$data/$format.expected"
    (cd / && "$program" < "$data/$format.xml") > "$tmp/$format.from-root.out"
    cmp "$tmp/$format.from-root.out" "$data/$format.expected"
    printf 'PASS %s (two working directories)\n' "$format"
done
