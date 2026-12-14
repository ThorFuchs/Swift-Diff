# Swift-Diff 0.1.0

The first release of Swift-Diff: line diffs that match Git, patches in the
unified format, and the `swift-diff` command-line tool, for macOS, iOS and
Linux.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Diff.git", from: "0.1.0")
```

## What's included

- **Line diffs.** `TextDiff` compares two texts line by line with the
  Histogram algorithm, as `git diff --histogram` does, or with Myers'
  algorithm for the fewest changed lines. Changes are placed where Git
  places them (`--no-indent-heuristic`), and `DiffHunk` values group them
  with context lines.
- **Lines.** `DiffText` splits a text into lines with UTF-16 ranges and
  keeps each line's terminator (LF, CRLF or CR), so diffs line up with
  Swift-Highlight and editor selections and rebuild the exact text.
- **Unified diffs.** `TextDiff.unifiedDiff(oldName:newName:)` writes the
  unified format byte for byte as Git does, with function names in hunk
  headers.
- **Patches.** `Patch(parsing:)` reads `git diff`, `git format-patch` and
  `diff -u` output, including renames, created and deleted files and quoted
  names. `FilePatch.apply(to:options:)` applies a patch, moves hunks when the
  text has shifted, and with `PatchOptions.fuzz` ignores context lines at
  their ends.
- **`swift-diff`.** Compares two files and prints a unified diff, or applies
  a patch to the files it names, all or nothing.

The tests compare all of this with Git 2.43's output for 33 fixtures.

## Requirements

Swift tools 6.4; macOS 15, iOS 18 and Linux. No dependencies.

Before 1.0.0, a minor version may change API.

## Limitations

- Git's indentation heuristic isn't applied yet, so a change may sit at a
  different but equivalent place than in plain `git diff`.
- A line ending in a lone carriage return is written with a line feed after
  it, so patches of texts with classic Mac line endings don't apply.
- File modes and binary patches are read and written, not applied.
- `swift-diff` compares files, not directories, and has no colored output.

Three-way merges, word-level refinement, highlighted diffs and editor views
follow in the next releases, as planned in
https://github.com/ThorFuchs/Swift-Diff/issues/1.
