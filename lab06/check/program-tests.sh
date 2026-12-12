#!/bin/bash
set -euo pipefail
export LC_ALL=C
check_dir=$(cd "$(dirname "$0")" && pwd)
mode=$1
program_dir=$2
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

find_program="$program_dir/shepkin-regex-find"
replace_program="$program_dir/shepkin-regex-replace"

if [[ $mode == search ]]; then
    for pattern in 'a' '^ab' '[0-9]' '^[0-9]+$' '^(ab){2}$' '^[A-Za-z_][A-Za-z0-9_]*$'; do
        grep -E "$pattern" "$check_dir/data.txt" > "$temp/grep"
        "$find_program" "$pattern" < "$check_dir/data.txt" > "$temp/find"
        diff -u "$temp/grep" "$temp/find"
        "$find_program" --captures "$pattern" < "$check_dir/data.txt" > "$temp/captures"
        awk -F '\t' '$1 != "capture"' "$temp/captures" > "$temp/lines"
        diff -u "$temp/grep" "$temp/lines"
        printf 'grep -E / find / captures: %s OK\n' "$pattern"
    done
    "$find_program" --captures '^([a-z]+)([0-9]+)$' < "$check_dir/captures-input.txt" > "$temp/capture"
    diff -u "$check_dir/captures.expected" "$temp/capture"
    awk -F '\t' '
        $1 != "capture" { if (NR > 1 && count != 2) exit 1; line=$0; count=0; next }
        { count++; if ($2 != count || substr(line,$3+1,$4-$3) != $5) exit 1 }
        END { if (count != 2) exit 1 }
    ' "$temp/capture"
    echo 'Capture positions match byte substrings'
elif [[ $mode == replace ]]; then
    n=0
    while IFS=$'\t' read -r pattern replacement input; do
        n=$((n + 1))
        "$replace_program" "$pattern" "$replacement" "$input" > "$temp/actual"
        printf '%s\n' "$input" | sed -E "s~$pattern~$replacement~" > "$temp/sed"
        diff -u "$temp/sed" "$temp/actual"
        cat "$temp/actual" >> "$temp/all"
        printf 'sed -E / replace: case %d OK\n' "$n"
    done < "$check_dir/replacement-cases.tsv"
    [[ $n -ge 10 ]]
    diff -u "$check_dir/replacement.expected" "$temp/all"
else
    echo "Usage: $0 search|replace PROGRAM_DIR" >&2
    exit 2
fi
