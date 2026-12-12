#!/bin/bash
set -eu
export LC_ALL=C
lab=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
gear=${LAB10_GEAR_DIR:-}
if [[ -z $gear ]]; then
    url=https://github.com/aweluck/shepkin-sfeed.git
    if ! timeout 30 git ls-remote "$url" HEAD > "$tmp/remote"; then
        echo 'GitHub is unavailable'
        exit 77
    fi
    timeout 120 git clone --branch dev "$url" "$tmp/gear"
    gear=$tmp/gear
fi
gear=$(realpath "$gear")
test "$(cat "$lab/logs/06-apt-search.rc")" = 0
test ! -s "$lab/logs/06-apt-search.log"
test "$(cat "$lab/logs/06-apt-show.rc")" = 100
grep -q 'Unable to locate package' "$lab/logs/06-apt-show.log"
grep -q '^ISC License' "$gear/upstream/LICENSE"
(cd "$gear/upstream" && sha256sum -c "$lab/project/author.sha256")
git -C "$gear" diff --exit-code upstream-2.4 HEAD -- upstream
cp -R "$gear/upstream" "$tmp/source"
for patch in 0001-use-gcc.patch 0002-install-paths.patch; do
    cmp "$gear/$patch" "$lab/project/patches/$patch"
    patch --batch -p2 -d "$tmp/source" < "$gear/$patch"
done
make -C "$tmp/source"
bash "$gear/tests/check-sfeed.sh" "$tmp/source/sfeed"
