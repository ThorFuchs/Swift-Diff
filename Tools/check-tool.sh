#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Checks the swift-diff tool against Git's output for every fixture: the
# diff it prints, its exit status, and applying Git's patches.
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
    for pair in "unified.diff:3" "histogram.diff:0"; do
        file=${pair%%:*}
        context=${pair##*:}
        # Git's output from the --- line on, without diff --git and index.
        sed -n '/^--- /,$p' "$directory/$file" > "$work/expected"
        status=0
        (cd "$directory" && "$tool" -U "$context" old new) > "$work/actual" || status=$?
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
if [ "$failures" -ne 0 ]; then
    printf '%s checks failed\n' "$failures" >&2
    exit 1
fi
printf 'swift-diff matches Git for %s fixtures\n' "$count"
