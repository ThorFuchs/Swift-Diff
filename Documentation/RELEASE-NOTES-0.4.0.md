# Swift-Diff 0.4.0

Diffs in the code editor: old and new side by side or in one column, and
change bars in the gutter that follow your typing.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Diff.git", from: "0.4.0")
```

## What's new

- **Panes for code views.** `DiffPresentation.sideBySide(_:)` and
  `unified(_:)` lay a `HighlightedDiff` out as `DiffPane` values: one plain
  text per pane, with filler lines so both sides line up, gutter labels
  (old and new numbers in a unified pane), diff markers, and tokens and
  changed words as semantic highlights. `DiffPaneLine` maps each pane line
  back to the old and new text, and `changeStarts` and `hunkStarts` serve
  next and previous change commands.
- **Changes against a base.** `TextDiff.changes` lists where the new text
  differs from the old one as `TextChange` values (`added`, `modified` or
  `deleted`, with the lines on both sides). `change(atLine:)` finds the
  change at a line, and `reverting(_:)` returns the range and text that
  undo one change.
- **Editor views.** The new `SwiftDiffEditor` product (macOS 27, iOS 27,
  iPadOS 27) shows diffs in Swift-Highlight's code editor. `DiffEditorView`
  puts old and new side by side, scrolling together, or in one column,
  read-only, each side highlighted as its own file; `selectNextChange` and
  `selectPreviousChange` move between changes. On iPhone and in compact
  iPad windows it shows one column. `DiffView` wraps it for SwiftUI, and
  `HighlightTheme.addingDiffStyles()` gives changed words their
  backgrounds.
- **Change bars.** `ChangeBarController` shows what an editable
  `CodeTextView` changed against a base text: bars for added and modified
  lines and a red wedge where lines were deleted, updated shortly after
  each edit. It selects the next or previous change and reverts a change
  through the text view, so Undo brings it back.
  `CodeLineDecorations.setChangeBars(_:)` maps `TextChange` values to
  decorations for other views.

## Requirements

Swift tools 6.4; macOS 15, iOS 18 and Linux, and macOS 27, iOS 27 or
iPadOS 27 for `SwiftDiffEditor`. `SwiftDiff` has no dependencies; the
package now requires
[Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) 1.8.0 or
later, for gutter labels and deletion marks.

Before 1.0.0, a minor version may change API. This release only adds API.

## Limitations

- Merges with `.myers` may place conflicts differently from Git's default
  Myers, which uses heuristics; Histogram, the default, matches.
- Lone carriage returns in patches, binary patches, file modes and
  directory comparison in the tool aren't supported yet.
- The editor views are tested on macOS; on iOS and iPadOS, CI builds them
  for the Simulator but doesn't run them.

Next, CodeDocs uses these views for its publish review, change bars and
external changes, as planned in
https://github.com/ThorFuchs/Swift-Diff/issues/1.
