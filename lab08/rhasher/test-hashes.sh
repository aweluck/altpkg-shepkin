#!/bin/bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT HUP INT TERM
printf 'abc' > "$tmp/input"
{
    printf 'md5 "%s"\n' abc
    printf 'sha1 %s\n' "$tmp/input"
    printf 'sha256 "%s"\n' abc
    printf 'Md5 "%s"\n' abc
    printf 'Sha1 %s\n' "$tmp/input"
    printf 'Sha256 "%s"\n' abc
    printf 'unknown abc\nmd5 /file-absent-lab08\nmd5 "abc"\n'
} > "$tmp/commands"
./rhasher < "$tmp/commands" > "$tmp/actual" 2> "$tmp/errors"
checksum_base64() {
    local hex escapes
    hex=$("$1" "$tmp/input" | cut -d ' ' -f1)
    escapes=$(printf '%s' "$hex" | sed 's/../\\x&/g')
    printf '%b' "$escapes" | base64
}
{
    md5sum "$tmp/input" | cut -d ' ' -f1
    sha1sum "$tmp/input" | cut -d ' ' -f1
    sha256sum "$tmp/input" | cut -d ' ' -f1
    checksum_base64 md5sum
    checksum_base64 sha1sum
    checksum_base64 sha256sum
    md5sum "$tmp/input" | cut -d ' ' -f1
} > "$tmp/expected"
diff -u "$tmp/expected" "$tmp/actual"
grep -F 'unknown algorithm' "$tmp/errors"
grep -F '/file-absent-lab08' "$tmp/errors"
cat "$tmp/actual"
