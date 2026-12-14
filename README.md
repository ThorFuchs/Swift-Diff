# Swift-Diff

Compare texts in Swift and show the differences. Built for
[CodeDocs](https://github.com/ThorFuchs/CodeDocs), usable by any app on
macOS, iOS and Linux.

> **Status:** early. Line splitting works; line diffs, the unified format,
> patches, three-way merges, highlighted diffs and editor views follow the
> [plan](https://github.com/ThorFuchs/Swift-Diff/issues/1).

Swift-Diff works in UTF-16 offsets and `NSRange`s, like
[Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) and
[Swift-LSP](https://github.com/ThorFuchs/Swift-LSP), so a diff lines up with
highlighted text and editor selections without conversion.

## Planned products

| Product | Contents | Platforms |
| --- | --- | --- |
| `SwiftDiff` | Line diffs (Histogram by default, Myers), hunks, word and character refinement, unified format, patches, three-way merge | macOS 15, iOS 18, Linux |
| `swift-diff` | Command-line tool: diff, apply, merge, HTML output | macOS, Linux |
| `SwiftDiffHighlight` | Diffs highlighted by Swift-Highlight, HTML output | macOS 15, iOS 18, Linux |
| `SwiftDiffEditor` | Side-by-side and inline diff views, change bars in the editor gutter | macOS 27, iOS 27 |

Only `SwiftDiff` exists so far; each product arrives in the phase that fills
it.

## Usage

```swift
import SwiftDiff

let text = DiffText("first\r\nsecond\nthird")
text.lines.count               // 3
text.lines[0].terminator       // .crlf
text.content(ofLine: 1)        // "second"
text.endsWithTerminator        // false
```

## Requirements

Swift 6.4 tools and the Swift 6 language mode. macOS 15, iOS 18 or Linux.

## Development

```sh
swift build
swift test
sh Tools/build-docc.sh   # documentation, fails on undocumented public API
```

See [RELEASING.md](RELEASING.md) for the release process.

## License

Apache License 2.0. See [LICENSE](LICENSE).
