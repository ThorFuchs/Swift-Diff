#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Writes Git's three-way merge of every merge fixture.

Each directory in Tests/SwiftDiffTests/MergeFixtures holds `base`, `ours`
and `theirs`. This script runs `git merge-file -p --diff-algorithm=histogram
-L ours -L base -L theirs ours base theirs` in each directory and writes:

- `merge.txt`, `diff3.txt`, `zdiff3.txt`: the result in each conflict style
- `union.txt`: the result with `--union`
- `conflicts`: the number of conflicts (Git's exit status) per style

Run it from the package root after adding or changing a fixture, and commit
the output. `--diff-algorithm` needs Git 2.44 or later; set GIT to use a Git
other than the one on the path. The fixtures were last generated with the
Git version in `Tests/SwiftDiffTests/MergeFixtures/GIT_VERSION`.
"""
import os
import pathlib
import subprocess

git = os.environ.get("GIT", "git")
root = pathlib.Path(__file__).resolve().parent.parent
fixtures = root / "Tests" / "SwiftDiffTests" / "MergeFixtures"
outputs = {
    "merge.txt": [],
    "diff3.txt": ["--diff3"],
    "zdiff3.txt": ["--zdiff3"],
    "union.txt": ["--union"],
}

for directory in sorted(p for p in fixtures.iterdir() if p.is_dir()):
    counts = []
    for name, flags in outputs.items():
        result = subprocess.run(
            [git, "merge-file", "-p", "--diff-algorithm=histogram",
             "-L", "ours", "-L", "base", "-L", "theirs", *flags,
             "ours", "base", "theirs"],
            cwd=directory, capture_output=True,
        )
        if result.returncode < 0 or result.returncode > 127:
            raise SystemExit(result.stderr.decode())
        (directory / name).write_bytes(result.stdout)
        counts.append(f"{name.removesuffix('.txt')} {result.returncode}")
    (directory / "conflicts").write_text("\n".join(counts) + "\n")
version = subprocess.run([git, "--version"], capture_output=True, text=True).stdout.strip()
(fixtures / "GIT_VERSION").write_text(version + "\n")
print(f"Generated {sum(1 for p in fixtures.iterdir() if p.is_dir())} merge fixtures with {version}")
