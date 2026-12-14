#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Builds the DocC archives with the installed toolchain, fails on warnings and
# on undocumented public symbols.
# Usage: Tools/build-docc.sh [output-directory]
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
output=${1:-"$root/.build/docc"}
cd "$root"
scratch="$root/.build/docc-work"
swift package --scratch-path "$scratch" dump-symbol-graph --skip-synthesized-members
if command -v docc >/dev/null 2>&1; then
    docc_command=docc
else
    docc_command=$(xcrun --find docc)
fi
graphs=$(mktemp -d "${TMPDIR:-/tmp}/swift-diff-docc.XXXXXXXX")
trap 'rm -rf "$graphs"' EXIT HUP INT TERM
mkdir -p "$output"
for module in SwiftDiff SwiftDiffHighlight; do
    graph=$(find "$scratch" -type f -name "$module.symbols.json" -print -quit)
    if [ -z "$graph" ]; then
        printf 'Symbol graph for %s not found\n' "$module" >&2
        exit 1
    fi
    mkdir "$graphs/$module"
    cp "$graph" "$graphs/$module/"
    for extension in "$(dirname "$graph")/$module"@*.symbols.json; do
        if [ -f "$extension" ]; then cp "$extension" "$graphs/$module/"; fi
    done
    python3 Tools/check-symbol-documentation.py "$graphs/$module/"*.symbols.json
    "$docc_command" convert "Sources/$module/$module.docc" --additional-symbol-graph-dir "$graphs/$module" \
        --fallback-display-name "$module" --fallback-bundle-identifier "io.github.thorfuchs.$module" \
        --fallback-bundle-version 0.0.0 --output-path "$output/$module.doccarchive" --warnings-as-errors
    printf 'Documentation archive: %s/%s.doccarchive\n' "$output" "$module"
done
