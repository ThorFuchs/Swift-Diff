# Swift-Diff

Compare texts in Swift and show the differences. Built for
[CodeDocs](https://github.com/ThorFuchs/CodeDocs), usable by any app on
macOS, iOS and Linux.

> **Status:** early. Line diffs match `git diff --histogram`, patches in the
> unified format can be written, read and applied, three-way merges match
> `git merge-file`, and the `swift-diff` tool does all three.
> `SwiftDiffHighlight` shows diffs with syntax highlighting, as rows for a
> view or as HTML, and `SwiftDiffEditor` in code editors, with change bars
> for edited text. CodeDocs integration follows the
> [plan](https://github.com/ThorFuchs/Swift-Diff/issues/1).

Swift-Diff works in UTF-16 offsets and `NSRange`s, like
[Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) and
[Swift-LSP](https://github.com/ThorFuchs/Swift-LSP), so a diff lines up with
highlighted text and editor selections without conversion.

## Products

| Product | Contents | Platforms |
| --- | --- | --- |
| `SwiftDiff` | Line diffs (Histogram by default, Myers), hunks, word and character refinement, unified format, patches, three-way merge | macOS 15, iOS 18, Linux |
| `swift-diff` | Command-line tool: diff, apply, merge, HTML output | macOS, Linux |
| `SwiftDiffHighlight` | Diffs highlighted by Swift-Highlight, HTML output | macOS 15, iOS 18, Linux |
| `SwiftDiffEditor` | Side-by-side and inline diff views, change bars in the editor gutter | macOS 27, iOS 27 |

`SwiftDiff` has no dependencies; `SwiftDiffHighlight` and
`SwiftDiffEditor` use Swift-Highlight.

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-Diff.git", from: "0.3.0")
],
targets: [
    .target(name: "YourTarget", dependencies: [
        .product(name: "SwiftDiff", package: "Swift-Diff"),
        // For syntax-highlighted diffs and HTML:
        .product(name: "SwiftDiffHighlight", package: "Swift-Diff"),
        // For diff views and change bars in the editor (macOS 27, iOS 27):
        .product(name: "SwiftDiffEditor", package: "Swift-Diff"),
    ])
]
```

## Usage

```swift
import SwiftDiff

let diff = TextDiff(old: "a\nb\nc\n", new: "a\nB\nc\nd\n")
diff.changedOldLines        // [1]
diff.changedNewLines        // [1, 3]
for hunk in diff.hunks {
    for change in hunk.changes {
        switch change.kind {
        case .context:  print("  " + diff.old.content(ofLine: change.oldLine!))
        case .deleted:  print("- " + diff.old.content(ofLine: change.oldLine!))
        case .inserted: print("+ " + diff.new.content(ofLine: change.newLine!))
        }
    }
}
```

The default algorithm is Histogram, as in `git diff --histogram`: it anchors
on rare lines and gives diffs that are easier to read. `DiffOptions(algorithm:
.myers)` finds the fewest changed lines instead, as `git diff --minimal`
does. Lines compare by their exact bytes and line endings, like Git, and
changes are placed where Git places them, including Git's indentation
heuristic (`DiffOptions(indentHeuristic: false)` turns it off).
`DiffOptions(ignoredWhitespace:)` ignores white space like Git's `-w`, `-b`,
`--ignore-space-at-eol` and `--ignore-cr-at-eol`.

### Changed words

`inlineDiffs()` tells which words changed within replaced lines, as UTF-16
ranges for highlighting:

```swift
let diff = TextDiff(old: "let total = price * 2\n", new: "let total = price * count\n")
let inline = diff.inlineDiffs()[0]
inline.deletedRanges     // [{20, 1}]: "2"
inline.insertedRanges    // [{20, 5}]: "count"
```

`inlineDiffs(granularity: .characters)` compares characters instead.

## Patches

`unifiedDiff(oldName:newName:)` writes a diff in the unified format, as
`git diff` prints it, with the enclosing function in each hunk header:

```swift
let diff = TextDiff(old: "a\nb\n", new: "a\nc\n")
print(diff.unifiedDiff(oldName: "a/notes.txt", newName: "b/notes.txt"))
// --- a/notes.txt
// +++ b/notes.txt
// @@ -1,2 +1,2 @@
//  a
// -b
// +c
```

`Patch(parsing:)` reads the output of `git diff`, `git format-patch` and
`diff -u`, including renames, created and deleted files and quoted names.
Each `FilePatch` applies to its file's text:

```swift
let patch = try Patch(parsing: patchText)
let result = try patch.files[0].apply(to: oldText, options: PatchOptions(fuzz: 2))
result.text                       // the patched text
result.placements                 // where each hunk applied: offset and fuzz
```

A hunk applies where its old lines appear; when the text has moved, it
moves to the nearest match. `PatchOptions(fuzz:)` lets hunks ignore context
lines at their ends, as GNU `patch` does; the default, 0, is as strict as
`git apply`.

## Three-way merges

`TextMerge` combines two texts that both started from a common base, as
`git merge-file` does:

```swift
let merge = TextMerge(base: base, ours: mine, theirs: remote)
if merge.hasConflicts {
    print(merge.text)                     // with <<<<<<< ours / ======= / >>>>>>> theirs
    for conflict in merge.conflicts {
        conflict.ours                     // our lines in the conflict
        conflict.theirs                   // their lines
    }
}
let resolved = merge.text(resolving: .theirs)   // or .ours, .union, or a closure per conflict
```

Changes of one side, and the same change on both, merge cleanly; changes
that overlap become conflicts. Like Git, conflicts shrink to the lines
where the sides differ, and conflicts separated by a few lines, or by lines
of only punctuation, join. `MergeOptions(style: .diff3)` also shows the base
lines, `.zealousDiff3` without lines both sides share. The result is byte
for byte what `git merge-file --diff-algorithm=histogram` writes.

## Highlighted diffs

`SwiftDiffHighlight` highlights the old and the new text separately with
[Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight), so the
grammar always sees whole files, then maps tokens and changed words onto the
rows of a unified or side-by-side view.

```swift
import SwiftDiff
import SwiftDiffHighlight

let diff = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift")
for row in diff.rows(layout: .sideBySide) {
    // row.kind: .hunkHeader, .context, .deleted, .inserted or .modified
    // row.old / row.new: the line's text, tokens, changed words and
    // role (.deletion or .addition), with ranges relative to the line
}

let renderer = HTMLDiffRenderer()
let table = try renderer.render(diff, layout: .unified)   // a <table>
let css = try HTMLDiffRenderer.stylesheet(palette: .githubLight)
let page = try renderer.document(diff, layout: .sideBySide, title: "Sources/App.swift")
```

The HTML escapes code and uses the same `hljs-` scope classes and role
classes as Swift-Highlight's `HTMLHighlightRenderer`. Line numbers and `+`
and `-` markers are drawn by CSS, so copying a diff copies only the code.
Line and word backgrounds come from the palette's `addition` and `deletion`
styles, so every Swift-Highlight palette styles diffs too.

## Editor views and change bars

`SwiftDiffEditor` shows diffs in
[Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight)'s code
editor on macOS 27 and iOS 27. Each side keeps the tokens of its own file;
side by side, filler lines keep both sides level and the editors scroll
together.

```swift
import SwiftDiffEditor

// SwiftUI
DiffView(HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift"), layout: .sideBySide)

// AppKit or UIKit
let view = DiffEditorView(frame: frame)
view.diff = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift")
view.diffLayout = .unified

// Change bars in an editable editor, against the saved text
let bars = ChangeBarController(textView: editor.textView, baseText: savedText)
bars.selectNextChange()
if let change = bars.change(atLine: 12) { bars.revert(change) }   // undoable
```

`DiffPresentation` (in `SwiftDiffHighlight`) builds the panes these views
show, so other views can use them too.

## Command-line tool

```sh
swift run swift-diff old.txt new.txt          # unified diff; exit status 1 when the files differ
swift run swift-diff --myers -U 1 old.txt new.txt
swift run swift-diff apply changes.patch      # apply to the files it names, like git apply
swift run swift-diff apply --check --fuzz 2 -p 1 --directory repo < changes.patch
swift run swift-diff merge mine.txt base.txt theirs.txt   # like git merge-file; exit status = conflicts
swift run swift-diff merge -p --diff3 -L mine -L base -L theirs mine.txt base.txt theirs.txt
swift run swift-diff --html --side-by-side old.swift new.swift > diff.html   # highlighted page
```

`swift-diff apply` changes nothing unless every hunk of every file applies.
It creates, deletes and renames files; file modes and binary patches aren't
supported yet. `swift-diff --html` picks the language from the file extension;
`--language` sets it. `swift-diff --help` lists all options.

## Testing against Git

`Tests/SwiftDiffTests/Fixtures` holds pairs of texts with Git's output for
them. `Tools/generate-fixtures.py` regenerates that output; the tests check
that Histogram diffs mark exactly the lines Git marks, that Myers diffs are
as small as Git's minimal diffs, that unified diffs are byte for byte what
Git prints, and that Git's patches read back unchanged and apply.
`Tests/SwiftDiffTests/MergeFixtures` holds base, ours and theirs with
`git merge-file`'s results in each style, written by
`Tools/generate-merge-fixtures.py` (Git 2.44 or later). `Tools/check-tool.sh`
runs the same checks with the `swift-diff` tool, and checks that its HTML
has a row for every line Git marks.

## Requirements

Swift 6.4 tools and the Swift 6 language mode. macOS 15, iOS 18 or Linux.

## Development

```sh
swift build
swift test
sh Tools/check-tool.sh   # the swift-diff tool against Git's output
sh Tools/build-docc.sh   # documentation, fails on undocumented public API
```

See [RELEASING.md](RELEASING.md) for the release process.

## License

Apache License 2.0. See [LICENSE](LICENSE).
