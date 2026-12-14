# Changelog

## Unreleased

- **Unified diffs.** `TextDiff.unifiedDiff(oldName:newName:)` and
  `FilePatch(diff:oldName:newName:)` write the unified format byte for byte
  as `git diff --histogram --no-indent-heuristic` does, with Git's default
  function names in hunk headers, `/dev/null` for created and deleted files,
  quoted names and `\ No newline at end of file`.
- **Patches.** `Patch(parsing:)` reads `git diff`, `git format-patch` and
  `diff -u` output into `FilePatch` values with `PatchHunk` and `PatchLine`
  values, including Git's extended headers (renames, copies, modes, binary
  files); `Patch.text` writes it back unchanged.
- **Applying patches.** `FilePatch.apply(to:options:)` applies the hunks
  where their old lines appear, moves them when the text has shifted, and
  with `PatchOptions.fuzz` ignores context lines at their ends. The result
  tells each hunk's offset and fuzz; `PatchError` names the hunk that
  doesn't apply.
- **`swift-diff` tool.** Compares two files and prints a unified diff
  (`--histogram`, `--myers`, `-U`), or applies a patch to the files it names
  (`apply` with `-p`, `--directory`, `--fuzz`, `--check`), all or nothing.
- **Line diffs.** `TextDiff` compares two texts line by line and lists the
  changed lines of each, plus `DiffHunk` values with context lines
  (`DiffOptions.contextLines`, 3 by default) made of `LineChange` values.
  Lines compare by their exact bytes, terminator included, like Git.
- **Histogram and Myers.** `DiffAlgorithm.histogram`, the default, follows
  Git's `--histogram`. `DiffAlgorithm.myers` is Myers' algorithm in linear
  space and finds the fewest changed lines, like `--minimal`. Histogram
  falls back to Myers when every common line occurs more than 64 times.
- **Git placement.** Changes slide to the places Git puts them
  (`--no-indent-heuristic`); 33 fixtures with Git 2.43's output check it.
- **Package skeleton.** The `SwiftDiff` library for macOS 15, iOS 18 and
  Linux, with CI on Linux (x86_64, arm64, Thread Sanitizer), macOS 27 and
  the iOS Simulator, and DocC that fails on undocumented public symbols.
- **Lines.** `DiffText` splits a text into `DiffLine` values with UTF-16
  ranges. Each line keeps its `LineTerminator` (LF, CRLF or CR), so the
  lines rebuild the exact text, including mixed line endings and a missing
  final newline. `lineIndex(containing:)` finds the line of a UTF-16 offset.
