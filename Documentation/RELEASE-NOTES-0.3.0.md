# Swift-Diff 0.3.0

Diffs that place changes like `git diff`, ignore white space, mark changed
words, and show it all with syntax highlighting, as rows for a view or as
HTML.

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Diff.git", from: "0.3.0")
```

## What's new

- **Indentation heuristic.** Changes that could sit in several places go
  where Git's default `--indent-heuristic` puts them, so `TextDiff` and
  `unifiedDiff` match plain `git diff --histogram`. It is on by default;
  `DiffOptions(indentHeuristic: false)` and `swift-diff
  --no-indent-heuristic` give the 0.2.0 placement.
- **Ignoring white space.** `DiffOptions.ignoredWhitespace` works like
  Git's `--ignore-cr-at-eol`, `--ignore-space-at-eol`, `-b` and `-w`, and
  `PatchOptions.ignoredWhitespace` like `git apply --ignore-whitespace`.
  The tool has the same options.
- **Changed words.** `TextDiff.inlineDiffs(granularity:)` finds the words or
  characters that changed within replaced lines, as UTF-16 `NSRange`s.
- **Highlighted diffs.** The new `SwiftDiffHighlight` product highlights the
  old and new text separately with Swift-Highlight, so the grammar always
  sees whole files, and lays the diff out in `DiffRow` values, unified or
  side by side. Each line carries its text, tokens, changed words and a
  `CodeRole` for its background.
- **HTML diffs.** `HTMLDiffRenderer` renders those rows as a `<table>` or a
  complete page, with the same escaping and classes as Swift-Highlight's
  HTML, and writes CSS whose line and word colors come from any
  `CodePalette`. `swift-diff --html` writes such a page, with
  `--side-by-side` and `--language`.

## Behavior changes

- Diffs now use the indentation heuristic by default, so some changes sit a
  few lines away from where 0.2.0 put them. The changed lines are the same
  in number; turn the heuristic off to get the old placement.
  `TextMerge` is unchanged, since `git merge-file` doesn't use the
  heuristic.
- Unified diffs take context lines from the new text, as Git does. This
  only shows when white space is ignored.

## Requirements

Swift tools 6.4; macOS 15, iOS 18 and Linux. `SwiftDiff` has no
dependencies; the package now depends on
[Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) 1.6.0 or
later, used by `SwiftDiffHighlight` and the tool.

Before 1.0.0, a minor version may change API. This release only adds API.

## Limitations

- Merges with `.myers` may place conflicts differently from Git's default
  Myers, which uses heuristics; Histogram, the default, matches.
- Lone carriage returns in patches, binary patches, file modes and
  directory comparison in the tool aren't supported yet.

Editor views and change bars for CodeDocs follow, as planned in
https://github.com/ThorFuchs/Swift-Diff/issues/1.
