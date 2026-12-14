#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Builds the DocC archive with the installed toolchain, fails on warnings and
# on undocumented public symbols.
# Usage: Tools/build-docc.sh [output-directory]
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
output=${1:-"$root/.build/docc"}
cd "$root"
scratch="$root/.build/docc-work"
swift package --scratch-path "$scratch" dump-symbol-graph --skip-synthesized-members
graph=$(find "$scratch" -type f -name 'SwiftDiff.symbols.json' -print -quit)
if [ -z "$graph" ]; then
    printf '%s\n' 'Symbol graph for SwiftDiff not found' >&2
    exit 1
fi
if command -v docc >/dev/null 2>&1; then
    docc_command=docc
else
    docc_command=$(xcrun --find docc)
fi
graphs=$(mktemp -d "${TMPDIR:-/tmp}/swift-diff-docc.XXXXXXXX")
trap 'rm -rf "$graphs"' EXIT HUP INT TERM
cp "$graph" "$graphs/"
for extension in "$(dirname "$graph")"/SwiftDiff@*.symbols.json; do
    if [ -f "$extension" ]; then cp "$extension" "$graphs/"; fi
done
python3 Tools/check-symbol-documentation.py "$graphs/"*.symbols.json
mkdir -p "$output"
"$docc_command" convert Sources/SwiftDiff/SwiftDiff.docc --additional-symbol-graph-dir "$graphs" \
    --fallback-display-name SwiftDiff --fallback-bundle-identifier io.github.thorfuchs.SwiftDiff \
    --fallback-bundle-version 0.0.0 --output-path "$output/SwiftDiff.doccarchive" --warnings-as-errors
printf 'Documentation archive: %s/SwiftDiff.doccarchive\n' "$output"
