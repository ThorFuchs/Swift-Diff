#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Checks the swift-diff tool against Git's output for every fixture: the
# diff it prints, its exit status, applying Git's patches, and merges.
# Usage: Tools/check-tool.sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
swift build --product swift-diff
tool="$(swift build --show-bin-path)/swift-diff"
work=$(mktemp -d "${TMPDIR:-/tmp}/swift-diff-tool.XXXXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
failures=0
fail() {
    printf 'FAIL %s\n' "$1" >&2
    failures=$((failures + 1))
}
count=0
for directory in Tests/SwiftDiffTests/Fixtures/*/; do
    name=$(basename "$directory")
    count=$((count + 1))
    for check in "unified.diff:3:--no-indent-heuristic" "histogram.diff:0:--no-indent-heuristic" "indent-heuristic.diff:0:--indent-heuristic"; do
        file=${check%%:*}
        rest=${check#*:}
        context=${rest%%:*}
        heuristic=${rest#*:}
        # Git's output from the --- line on, without diff --git and index.
        sed -n '/^--- /,$p' "$directory/$file" > "$work/expected"
        status=0
        (cd "$directory" && "$tool" "$heuristic" -U "$context" old new) > "$work/actual" || status=$?
        if [ -s "$directory/$file" ]; then expected_status=1; else expected_status=0; fi
        [ "$status" -eq "$expected_status" ] || fail "$name -U$context: exit status $status"
        cmp -s "$work/expected" "$work/actual" || fail "$name -U$context: output differs from Git"

        [ -s "$directory/$file" ] || continue
        rm -rf "$work/tree"
        mkdir "$work/tree"
        cp "$directory/old" "$work/tree/old"
        "$tool" apply --check --directory "$work/tree" "$directory/$file" > /dev/null \
            || fail "$name -U$context: --check"
        cmp -s "$work/tree/old" "$directory/old" || fail "$name -U$context: --check changed a file"
        "$tool" apply --directory "$work/tree" < "$directory/$file" > /dev/null \
            || fail "$name -U$context: apply"
        cmp -s "$work/tree/new" "$directory/new" || fail "$name -U$context: applied text differs"
        [ ! -e "$work/tree/old" ] || fail "$name -U$context: old file left after the rename"
    done
done
# HTML output: one row per deleted and inserted line of Git's diff.
for directory in Tests/SwiftDiffTests/Fixtures/*/; do
    name=$(basename "$directory")
    patch="$directory/unified.diff"
    if [ -s "$patch" ]; then expected_status=1; else expected_status=0; fi
    # Skip the --- and +++ lines, then count changed lines.
    deleted=$(sed -n '/^--- /,$p' "$patch" | tail -n +3 | grep -c '^-' || true)
    inserted=$(sed -n '/^--- /,$p' "$patch" | tail -n +3 | grep -c '^+' || true)
    status=0
    (cd "$directory" && "$tool" --html --no-indent-heuristic old new) > "$work/page.html" || status=$?
    [ "$status" -eq "$expected_status" ] || fail "$name --html: exit status $status"
    head -n 1 "$work/page.html" | grep -q '^<!DOCTYPE html>$' || fail "$name --html: no doctype"
    tail -n 1 "$work/page.html" | grep -q '^</html>$' || fail "$name --html: no end tag"
    rows=$(grep -o '<tr class="diff-deleted">' "$work/page.html" | wc -l)
    [ "$rows" -eq "$deleted" ] || fail "$name --html: $rows deleted rows, Git $deleted"
    rows=$(grep -o '<tr class="diff-inserted">' "$work/page.html" | wc -l)
    [ "$rows" -eq "$inserted" ] || fail "$name --html: $rows inserted rows, Git $inserted"
    status=0
    (cd "$directory" && "$tool" --html --side-by-side --no-indent-heuristic old new) > "$work/page.html" || status=$?
    [ "$status" -eq "$expected_status" ] || fail "$name --html --side-by-side: exit status $status"
    grep -q '<table class="diff-table diff-side-by-side">' "$work/page.html" || fail "$name --side-by-side: no table"
done
for directory in Tests/SwiftDiffTests/WhitespaceFixtures/*/; do
    name=$(basename "$directory")
    for check in "ignore-all-space.diff:-w" "ignore-space-change.diff:-b" "ignore-space-at-eol.diff:--ignore-space-at-eol" "ignore-cr-at-eol.diff:--ignore-cr-at-eol"; do
        file=${check%%:*}
        flag=${check#*:}
        sed -n '/^--- /,$p' "$directory/$file" > "$work/expected"
        (cd "$directory" && "$tool" "$flag" old new) > "$work/actual" || true
        cmp -s "$work/expected" "$work/actual" || fail "$name $flag: output differs from Git"
    done
done
merges=0
for directory in Tests/SwiftDiffTests/MergeFixtures/*/; do
    name=$(basename "$directory")
    merges=$((merges + 1))
    for style in merge diff3 zdiff3 union; do
        case $style in
            merge) flags= ;;
            *) flags=--$style ;;
        esac
        status=0
        (cd "$directory" && "$tool" merge -p $flags -L ours -L base -L theirs ours base theirs) > "$work/actual" || status=$?
        expected_status=$(sed -n "s/^$style //p" "$directory/conflicts")
        [ "$status" -eq "$expected_status" ] || fail "$name $style: exit status $status, Git $expected_status"
        cmp -s "$directory/$style.txt" "$work/actual" || fail "$name $style: result differs from Git"
    done
    # Without -p the result replaces ours.
    cp "$directory/ours" "$work/ours"
    "$tool" merge -L ours -L base -L theirs "$work/ours" "$directory/base" "$directory/theirs" || true
    cmp -s "$directory/merge.txt" "$work/ours" || fail "$name: merged file differs from Git"
done
if [ "$failures" -ne 0 ]; then
    printf '%s checks failed\n' "$failures" >&2
    exit 1
fi
printf 'swift-diff matches Git for %s diff and %s merge fixtures\n' "$count" "$merges"
