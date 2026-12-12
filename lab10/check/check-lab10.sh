#!/bin/bash
set -u
export LC_ALL=C

lab=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
fail=0
skip=0

check() {
    local name=$1
    shift
    "$@" > "$tmp/check.log" 2>&1
    local rc=$?
    if ((rc == 0)); then
        printf 'PASS %s\n' "$name"
        ((pass+=1))
    elif ((rc == 77)); then
        printf 'SKIP %s\n' "$name"
        cat "$tmp/check.log"
        ((skip+=1))
    else
        printf 'FAIL %s\n' "$name"
        cat "$tmp/check.log"
        ((fail+=1))
    fi
}

formats() {
    local d="$lab/patchlab/task1" mode rc
    for mode in normal ed context unified; do
        case "$mode" in
            normal) diff "$d/original.txt" "$d/changed1.txt" > "$tmp/$mode.diff"; rc=$? ;;
            ed) diff -e "$d/original.txt" "$d/changed1.txt" > "$tmp/$mode.diff"; rc=$? ;;
            context) diff -c "$d/original.txt" "$d/changed1.txt" > "$tmp/$mode.diff"; rc=$? ;;
            unified) diff -u "$d/original.txt" "$d/changed1.txt" > "$tmp/$mode.diff"; rc=$? ;;
        esac
        [ "$rc" -eq 1 ] || return 1
        if [[ $mode == context || $mode == unified ]]; then
            tail -n +3 "$tmp/$mode.diff" > "$tmp/actual"
            tail -n +3 "$d/$mode.diff" > "$tmp/reference"
            cmp "$tmp/actual" "$tmp/reference" || return 1
        else
            cmp "$tmp/$mode.diff" "$d/$mode.diff" || return 1
        fi
    done
}

patch_forward_reverse() {
    local d="$lab/patchlab/task1"
    [ "$(grep -c '^@@' "$d/two.patch")" = 2 ] || return 1
    cp "$d/original.txt" "$tmp/target.txt"
    patch --batch "$tmp/target.txt" < "$d/two.patch" || return 1
    cmp "$tmp/target.txt" "$d/changed2.txt" || return 1
    patch --batch -R "$tmp/target.txt" < "$d/two.patch" || return 1
    cmp "$tmp/target.txt" "$d/original.txt"
}

context_exact() {
    local d="$lab/patchlab/task2"
    mkdir "$tmp/exact"
    cp "$d/original.txt" "$tmp/exact/target.txt"
    patch --batch --verbose -p0 -d "$tmp/exact" < "$d/combined.patch" > "$tmp/exact.log" || return 1
    ! grep -E 'fuzz|offset' "$tmp/exact.log" || return 1
    cmp "$tmp/exact/target.txt" "$d/final.txt"
}

context_fuzzy() {
    local d="$lab/patchlab/task2"
    mkdir "$tmp/fuzzy"
    cp "$d/fuzzy-input.txt" "$tmp/fuzzy/target.txt"
    patch --batch --verbose -p0 -d "$tmp/fuzzy" < "$d/combined.patch" > "$tmp/fuzzy.log" || return 1
    grep -q 'fuzz 1' "$tmp/fuzzy.log" || return 1
    grep -q 'offset 1 line' "$tmp/fuzzy.log" || return 1
    cmp "$tmp/fuzzy/target.txt" "$d/fuzzy-expected.txt"
}

context_rejected() {
    local d="$lab/patchlab/task2"
    mkdir "$tmp/broken"
    cp "$d/broken-input.txt" "$tmp/broken/target.txt"
    if patch --batch --verbose -p0 -d "$tmp/broken" < "$d/combined.patch"; then return 1; fi
    test -s "$tmp/broken/target.txt.rej" || return 1
    sed -i '5s/original/modified/' "$tmp/broken/target.txt"
    cmp "$tmp/broken/target.txt" "$d/broken-expected.txt"
}

dry_backup() {
    local d="$lab/patchlab/task2"
    mkdir "$tmp/dry"
    cp "$d/original.txt" "$tmp/dry/target.txt"
    sha256sum "$tmp/dry/target.txt" > "$tmp/before"
    patch --batch --dry-run -d "$tmp/dry" -p0 < "$d/combined.patch" || return 1
    sha256sum "$tmp/dry/target.txt" > "$tmp/after"
    cmp "$tmp/before" "$tmp/after" || return 1
    patch --batch -b -d "$tmp/dry" -p0 < "$d/combined.patch" || return 1
    cmp "$tmp/dry/target.txt.orig" "$d/original.txt" || return 1
    cmp "$tmp/dry/target.txt" "$d/final.txt"
}

combine_patches() {
    local d="$lab/patchlab/task3"
    mkdir "$tmp/seq" "$tmp/merged"
    cp "$d/state0.txt" "$tmp/seq/target.txt"
    cp "$d/state0.txt" "$tmp/merged/target.txt"
    patch --batch -p0 -d "$tmp/seq" < "$d/p1.patch" || return 1
    patch --batch -p0 -d "$tmp/seq" < "$d/p2.patch" || return 1
    combinediff "$d/p1.patch" "$d/p2.patch" > "$tmp/p12.patch" || return 1
    cmp "$tmp/p12.patch" "$d/p12.patch" || return 1
    patch --batch -p0 -d "$tmp/merged" < "$tmp/p12.patch" || return 1
    cmp "$tmp/seq/target.txt" "$tmp/merged/target.txt" || return 1
    combinediff "$tmp/p12.patch" "$d/p3.patch" > "$tmp/p123.patch" || return 1
    ! grep -q temporary "$tmp/p123.patch" || return 1
    cp "$d/state0.txt" "$tmp/merged/target.txt"
    patch --batch -p0 -d "$tmp/merged" < "$tmp/p123.patch" || return 1
    cmp "$tmp/merged/target.txt" "$d/state3.txt"
}

interdiff_check() {
    local d="$lab/patchlab/task3"
    mkdir "$tmp/inter"
    cp "$d/state1.txt" "$tmp/inter/target.txt"
    interdiff "$d/p1.patch" "$d/second-only.patch" > "$tmp/inter.patch" || return 1
    patch --batch -p0 -d "$tmp/inter" < "$tmp/inter.patch" || return 1
    cmp "$tmp/inter/target.txt" "$d/state3.txt"
}

rediff_check() {
    local d="$lab/patchlab/task3"
    mkdir "$tmp/rediff"
    cp "$d/state0.txt" "$tmp/rediff/target.txt"
    sed '/^+Line 05/a +Added line' "$d/p1.patch" > "$tmp/damaged.patch"
    if patch --batch -p0 -d "$tmp/rediff" < "$tmp/damaged.patch"; then return 1; fi
    rediff "$d/p1.patch" "$tmp/damaged.patch" > "$tmp/repaired.patch" || return 1
    cp "$d/state0.txt" "$tmp/rediff/target.txt"
    patch --batch -p0 -d "$tmp/rediff" < "$tmp/repaired.patch" || return 1
    cmp "$tmp/rediff/target.txt" "$d/repair-expected.txt"
}

filter_check() {
    local d="$lab/patchlab/task3"
    mkdir "$tmp/filter" "$tmp/split"
    cp "$d/state0.txt" "$tmp/filter/target.txt"
    cp "$d/aux0.txt" "$tmp/filter/aux.txt"
    lsdiff "$d/multi.patch" > "$tmp/files" || return 1
    printf 'target.txt\naux.txt\n' > "$tmp/expected-files"
    cmp "$tmp/files" "$tmp/expected-files" || return 1
    filterdiff -i target.txt "$d/multi.patch" > "$tmp/filter.patch" || return 1
    patch --batch -p0 -d "$tmp/filter" < "$tmp/filter.patch" || return 1
    cmp "$tmp/filter/target.txt" "$d/state3.txt" || return 1
    cmp "$tmp/filter/aux.txt" "$d/aux0.txt" || return 1
    cp "$d/multi.patch" "$tmp/split/multi.patch" || return 1
    (cd "$tmp/split" && splitdiff -a multi.patch) || return 1
    cmp "$tmp/split/multi.patch.part001.patch" "$d/multi.patch.part001.patch" || return 1
    cmp "$tmp/split/multi.patch.part002.patch" "$d/multi.patch.part002.patch"
}

git_check() {
    local d="$lab/patchlab/task4"
    mkdir "$tmp/git"
    (
        cd "$tmp/git" || exit 1
        git init -q -b main || exit 1
        git config user.name Shepkin
        git config user.email lilykropaga1@gmail.com
        cp "$lab/patchlab/task1/original.txt" target.txt
        git add target.txt
        git commit -qm 'Initial project' || exit 1
        git apply --check "$d/git.patch" || exit 1
        git apply "$d/git.patch" || exit 1
        cmp target.txt "$lab/patchlab/task1/changed1.txt" || exit 1
        test -s resource.txt || exit 1
        git add target.txt resource.txt
        git reset --hard HEAD >/dev/null || exit 1
        sed -i -e '1i Extra header' -e '2s/original/foreign/' target.txt
        if git apply --check "$d/git.patch"; then exit 1; fi
        patch --batch -p1 < "$d/git.patch" || exit 1
        cmp target.txt "$d/fuzzy-expected.txt" || exit 1
        git add target.txt resource.txt
        git reset --hard HEAD >/dev/null || exit 1
        git am "$d"/series/*.patch || exit 1
        git log --format='%an <%ae> %s' HEAD~3..HEAD > "$tmp/replayed"
        cmp "$tmp/replayed" "$d/original-authors.txt" || exit 1
        cmp target.txt "$d/final-target.txt" || exit 1
        cmp resource.txt "$d/final-resource.txt"
    )
}

teaching_check() {
    local d="$lab/patchlab/task5"
    cp -R "$d/upstream" "$tmp/teaching" || return 1
    make -C "$tmp/teaching" || return 1
    "$tmp/teaching/shepkin-patchdemo" > "$tmp/teaching-original"
    cmp "$tmp/teaching-original" "$d/original.expected" || return 1
    if patch --batch --dry-run -d "$tmp/teaching" -p1 < "$d/change.patch"; then return 1; fi
    patch --batch -d "$tmp/teaching" -p2 < "$d/change.patch" || return 1
    make -C "$tmp/teaching" clean all || return 1
    "$tmp/teaching/shepkin-patchdemo" > "$tmp/teaching-patched"
    cmp "$tmp/teaching-patched" "$d/patched.expected"
}

check '1: four diff formats' formats
check '1: two hunks, forward and reverse' patch_forward_reverse
check '2: exact context' context_exact
check '2: fuzz and offset' context_fuzzy
check '2: rejected hunk and manual resolution' context_rejected
check '2: dry run and backup' dry_backup
check '3: combined patches and cancelled change' combine_patches
check '3: interdiff transition' interdiff_check
check '3: repair with rediff' rediff_check
check '3: lsdiff, filterdiff, splitdiff' filter_check
check '4: git apply, patch, format-patch and git am' git_check
check '5: teaching project and patch' teaching_check

check '6-7: pristine source, patches, build and parser' "$lab/check/check-project.sh"
check '5: installed teaching RPM' "$lab/check/check-hasher.sh" teaching
check '7: installed sfeed RPM' "$lab/check/check-hasher.sh" project

printf 'PASS=%d FAIL=%d SKIP=%d\n' "$pass" "$fail" "$skip"
((fail == 0))
