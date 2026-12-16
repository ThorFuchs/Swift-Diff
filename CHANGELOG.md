# Changelog

## Unreleased

- **Panes for code views.** `DiffPresentation.sideBySide(_:)` and
  `unified(_:)` lay a `HighlightedDiff` out as `DiffPane` values: a plain
  text per pane with filler lines so both sides line up, gutter labels
  (old and new numbers in a unified pane), diff markers, and tokens and
  changed words as `SemanticHighlight`s. `DiffPaneLine` maps each pane
  line back to the old and new text; `changeStarts` and `hunkStarts`
  serve next and previous change commands.
- **Changes against a base.** `TextDiff.changes` lists the regions where
  the new text differs from the old one as `TextChange` values (`added`,
  `modified` or `deleted`, with lines on both sides), for change bars.
  `change(atLine:)` finds the change at a line, and `reverting(_:)` returns
  the range and text that undo one change.
- **Editor views.** The new `SwiftDiffEditor` product (macOS 27, iOS 27)
  shows diffs in Swift-Highlight's code editor (1.8.0 or later).
  `DiffEditorView` puts old and new side by side, scrolling together, or
  in one column, read-only, each side highlighted by its own file;
  `selectNextChange` and `selectPreviousChange` move between changes. On
  iOS, a compact width shows one column. `DiffView` wraps it for SwiftUI.
  `HighlightTheme.addingDiffStyles()` gives changed words their
  backgrounds.
- **Change bars.** `ChangeBarController` shows what an editable
  `CodeTextView` changed against a base text: green bars for added lines,
  amber for modified ones and a red wedge where lines were deleted,
  updated shortly after each edit. It selects the next or previous change
  and reverts a change through the text view, so Undo brings it back.
  `CodeLineDecorations.setChangeBars(_:)` maps `TextChange` values to
  decorations for other views.

## 0.3.0

- **Indentation heuristic.** Changes that could sit in several places now go
  where Git's default `--indent-heuristic` puts them, so `TextDiff` and
  `unifiedDiff` match plain `git diff --histogram`. `DiffOptions` gains
  `indentHeuristic` (default `true`); `false` gives the 0.2.0 placement,
  like `--no-indent-heuristic`. `TextMerge` keeps Git's merge-file
  placement, which doesn't use the heuristic. `swift-diff` gains
  `--no-indent-heuristic`.
- **Ignoring white space.** `DiffOptions.ignoredWhitespace` takes an
  `IgnoredWhitespace`: `.carriageReturnAtEndOfLine`, `.atEndOfLine`,
  `.changes` or `.all`, like Git's `--ignore-cr-at-eol`,
  `--ignore-space-at-eol`, `-b` and `-w`; 17 fixtures check the output
  against Git. `PatchOptions.ignoredWhitespace` lets patches apply to lines
  that differ in ignored white space, like `git apply --ignore-whitespace`,
  keeping the text's own context lines. `swift-diff` gains `-w`, `-b`,
  `--ignore-space-at-eol`, `--ignore-cr-at-eol` and, for `apply`,
  `--ignore-whitespace`.
- **Inline differences.** `TextDiff.inlineDiffs(granularity:)` finds the
  words (`.words`, the default) or characters (`.characters`) that changed
  within replaced lines and returns `InlineDiff` values with UTF-16
  `NSRange`s in the old and new text, ready for highlighting. Changed words
  separated only by spaces join into one range.
- **Highlighted diffs.** The new `SwiftDiffHighlight` product highlights
  both texts with Swift-Highlight (1.6.0 or later) and maps tokens and
  changed words onto rows: `HighlightedDiff.rows(layout:)` returns
  `DiffRow` values for a `.unified` or `.sideBySide` layout, each with
  `DiffRowLine` values that carry the line's text, tokens, changed ranges
  and `CodeRole` (`.deletion` or `.addition`).
- **HTML diffs.** `HTMLDiffRenderer` renders a highlighted diff as a
  unified or side-by-side `<table>`, or as a complete page, with the same
  escaping and classes as `HTMLHighlightRenderer`.
  `HTMLDiffRenderer.stylesheet(palette:)` writes matching CSS for a
  `CodePalette` or an `AdaptiveCodePalette`. `swift-diff` gains `--html`,
  `--side-by-side` and `--language`.
- **Context lines from the new text.** Unified diffs take context lines from
  the new text, as Git does. Without ignored white space nothing changes,
  since the lines are equal.

## 0.2.0

- **Three-way merges.** `TextMerge(base:ours:theirs:)` merges two sides of a
  common base. Changes of one side and identical changes merge cleanly;
  overlapping ones become `MergeConflict` values in `regions`, with base,
  ours and theirs line ranges. `text` writes conflict markers in the
  `ConflictStyle` `.merge`, `.diff3` or `.zealousDiff3`, and
  `text(resolving:)` resolves conflicts with `.ours`, `.theirs` or `.union`,
  or per conflict. `MergeOptions` sets the algorithm, marker size and
  labels. Results match `git merge-file --diff-algorithm=histogram` byte for
  byte on 39 fixtures from Git 2.47, including CRLF markers and missing
  final newlines.
- **`swift-diff merge`.** Works like `git merge-file`: `-p`, `--diff3`,
  `--zdiff3`, `--ours`, `--theirs`, `--union`, `-L`, `--marker-size`; exits
  with the number of conflicts.

## 0.1.0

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
