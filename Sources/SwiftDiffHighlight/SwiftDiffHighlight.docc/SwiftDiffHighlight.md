# ``SwiftDiffHighlight``

Show diffs with syntax highlighting, as rows for a view or as HTML.

## Overview

SwiftDiffHighlight joins SwiftDiff's line diffs with Swift-Highlight's
tokens. ``HighlightedDiff`` highlights the old and the new text separately,
so the grammar always sees whole files and never a mix of old and new lines,
and keeps the words that changed within replaced lines.

``HighlightedDiff/rows(layout:)`` lays the hunks out as ``DiffRow`` values,
in one column like a unified diff or with old and new side by side. Each
``DiffRowLine`` has the line's text, its tokens and changed ranges relative
to the line, and a `CodeRole`, `deletion` or `addition`, for its background,
so a view can draw a row without looking at the diff again.

```swift
let diff = TextDiff(old: old, new: new)
let highlighted = HighlightedDiff(diff: diff, language: "swift")
for row in highlighted.rows(layout: .sideBySide) where row.kind == .modified {
    print(row.old?.text ?? "", "→", row.new?.text ?? "")
}
```

``HTMLDiffRenderer`` renders the rows as an HTML table, with code escaped and
highlighted like Swift-Highlight's `HTMLHighlightRenderer`, and writes CSS
that takes line and word backgrounds from a palette's `addition` and
`deletion` styles.

```swift
let renderer = HTMLDiffRenderer()
let table = try renderer.render(highlighted, layout: .unified)
let css = try HTMLDiffRenderer.stylesheet(palette: .githubLight)
```

## Topics

### Highlighting a diff

- ``HighlightedDiff``

### Rows

- ``DiffLayout``
- ``DiffRow``
- ``DiffRowLine``

### HTML

- ``HTMLDiffRenderer``
