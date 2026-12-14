# Swift-Diff 0.2.0

Three-way merges that match `git merge-file`, in the library and in the
`swift-diff` tool.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Diff.git", from: "0.2.0")
```

## What's new

- **Three-way merges.** `TextMerge(base:ours:theirs:)` merges two texts that
  both started from a common base. Changes of one side, and the same change
  on both sides, merge cleanly. Overlapping changes become `MergeConflict`
  values with the base, ours and theirs lines; like Git, conflicts shrink
  to the lines where the sides differ, and conflicts separated by only a few
  lines join.
- **Conflict styles and resolutions.** `text` writes conflict markers in the
  `merge`, `diff3` or `zealousDiff3` style, with Git's labels, marker size
  and line endings. `text(resolving:)` resolves conflicts with `.ours`,
  `.theirs` or `.union`, or decides per conflict.
- **`swift-diff merge`.** Works like `git merge-file`, including `-p`,
  `--diff3`, `--zdiff3`, `--ours`, `--theirs`, `--union` and `-L`, and exits
  with the number of conflicts.

The results are byte for byte what `git merge-file --diff-algorithm=histogram`
writes for 39 fixtures, made with Git 2.47.

## Requirements

Swift tools 6.4; macOS 15, iOS 18 and Linux. No dependencies.

Before 1.0.0, a minor version may change API. This release only adds API.

## Limitations

- Merges match Git with the Histogram algorithm, the default. With
  `.myers`, which finds minimal diffs, conflicts may sit where Git's
  default Myers, which uses heuristics, wouldn't put them.
- The limitations of 0.1.0 still apply: no indentation heuristic yet, lone
  carriage returns in patches, no binary patches or file modes, and no
  directory comparison in the tool.

Word-level refinement, whitespace options, highlighted diffs and editor
views follow, as planned in https://github.com/ThorFuchs/Swift-Diff/issues/1.
