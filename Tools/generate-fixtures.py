#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Writes the expected Git output for every fixture.

Each directory in Tests/SwiftDiffTests/Fixtures holds an `old` and a `new`
file. This script runs Git on them and writes:

- `histogram.diff`: `git diff --histogram --no-indent-heuristic -U0`
- `minimal.diff`: `git diff --minimal --no-indent-heuristic -U0`
- `unified.diff`: `git diff --histogram --no-indent-heuristic -U3`
- `indent-heuristic.diff`: `git diff --histogram --indent-heuristic -U0`

Each directory in Tests/SwiftDiffTests/WhitespaceFixtures holds an `old`
and a `new` file too; for those it writes `git diff --histogram -U3` with
each whitespace option: `ignore-all-space.diff` (`-w`),
`ignore-space-change.diff` (`-b`), `ignore-space-at-eol.diff` and
`ignore-cr-at-eol.diff`.

Run it from the package root after adding or changing a fixture, and commit
the output. The line diff tests read the hunk headers; the patch tests
compare the whole output and apply it. The fixtures were last
generated with the Git version in `Tests/SwiftDiffTests/Fixtures/GIT_VERSION`.
"""
import pathlib
import subprocess

root = pathlib.Path(__file__).resolve().parent.parent
fixtures = root / "Tests" / "SwiftDiffTests" / "Fixtures"
flags = {
    "histogram.diff": ("--histogram", "--no-indent-heuristic", "-U0"),
    "minimal.diff": ("--minimal", "--no-indent-heuristic", "-U0"),
    "unified.diff": ("--histogram", "--no-indent-heuristic", "-U3"),
    "indent-heuristic.diff": ("--histogram", "--indent-heuristic", "-U0"),
}

for directory in sorted(p for p in fixtures.iterdir() if p.is_dir()):
    for name, options in flags.items():
        result = subprocess.run(
            ["git", "-c", "core.autocrlf=false", "-c", "core.quotepath=false",
             "diff", "--no-index", "--no-color", "--no-ext-diff", *options,
             "old", "new"],
            cwd=directory, capture_output=True,
        )
        if result.returncode not in (0, 1):
            raise SystemExit(result.stderr.decode())
        (directory / name).write_bytes(result.stdout)
whitespace = root / "Tests" / "SwiftDiffTests" / "WhitespaceFixtures"
whitespace_flags = {
    "ignore-all-space.diff": "-w",
    "ignore-space-change.diff": "-b",
    "ignore-space-at-eol.diff": "--ignore-space-at-eol",
    "ignore-cr-at-eol.diff": "--ignore-cr-at-eol",
}
for directory in sorted(p for p in whitespace.iterdir() if p.is_dir()):
    for name, flag in whitespace_flags.items():
        result = subprocess.run(
            ["git", "-c", "core.autocrlf=false", "-c", "core.quotepath=false",
             "diff", "--no-index", "--no-color", "--no-ext-diff", "--histogram",
             "--indent-heuristic", flag, "-U3", "old", "new"],
            cwd=directory, capture_output=True,
        )
        if result.returncode not in (0, 1):
            raise SystemExit(result.stderr.decode())
        (directory / name).write_bytes(result.stdout)
version = subprocess.run(["git", "--version"], capture_output=True, text=True).stdout.strip()
(fixtures / "GIT_VERSION").write_text(version + "\n")
print(f"Generated {len(list(fixtures.iterdir())) - 1} fixtures with {version}")
