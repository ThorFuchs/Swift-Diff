// SPDX-License-Identifier: Apache-2.0
public import Foundation
public import SwiftDiff
public import SwiftHighlight

/// How a diff is laid out in rows.
public enum DiffLayout: Sendable, Hashable, CaseIterable {
    /// One column: deleted lines above the inserted lines that replace them,
    /// like a unified diff.
    case unified
    /// Two columns: old lines on the left, new lines on the right, with
    /// replaced lines side by side.
    case sideBySide
}

/// A diff whose old and new texts are both syntax highlighted.
///
/// Each text is highlighted on its own, so the grammar sees whole, valid
/// files and never a mix of old and new lines. ``rows(layout:)`` then maps
/// the tokens and the changed words onto the rows of a unified or
/// side-by-side view.
///
/// ```swift
/// let diff = TextDiff(old: oldSource, new: newSource)
/// let highlighted = HighlightedDiff(diff: diff, language: "swift")
/// for row in highlighted.rows(layout: .sideBySide) {
///     print(row.kind, row.old?.index as Any, row.new?.index as Any)
/// }
/// ```
public struct HighlightedDiff: Sendable, Hashable {
    /// The diff.
    public let diff: TextDiff

    /// The syntax tokens of the old text, with ranges in its string.
    public let oldTokens: [HighlightToken]

    /// The syntax tokens of the new text, with ranges in its string.
    public let newTokens: [HighlightToken]

    /// The changed words or characters within replaced lines.
    public let inlineDiffs: [InlineDiff]

    /// The hunk headers, such as `@@ -12,7 +12,8 @@ func load()`, one for
    /// each hunk of the diff.
    public let hunkHeaders: [String]

    /// Highlights both texts of a diff.
    ///
    /// An unknown language, or `nil`, leaves the texts unhighlighted; the
    /// rows still carry line kinds and changed words.
    ///
    /// - Parameters:
    ///   - diff: The diff to show.
    ///   - language: A language name or alias known to `highlighter`, such
    ///     as `swift` or `py`, or `nil` for plain text.
    ///   - highlighter: The highlighter to use.
    ///   - inlineGranularity: Whether to mark changed words or characters
    ///     within replaced lines, or `nil` to mark none.
    public init(
        diff: TextDiff,
        language: String?,
        highlighter: Highlighter = .shared,
        inlineGranularity: InlineGranularity? = .words
    ) {
        let oldTokens: [HighlightToken]
        let newTokens: [HighlightToken]
        if let language, highlighter.hasLanguage(named: language) {
            oldTokens = highlighter.highlight(diff.old.string, as: language).tokens
            newTokens = highlighter.highlight(diff.new.string, as: language).tokens
        } else {
            oldTokens = []
            newTokens = []
        }
        self.init(diff: diff, oldTokens: oldTokens, newTokens: newTokens, inlineGranularity: inlineGranularity)
    }

    /// Uses highlight results that were made for the diff's texts.
    ///
    /// Use this when the texts are already highlighted, for example by an
    /// editor, or to highlight each side as a different language.
    ///
    /// - Parameters:
    ///   - diff: The diff to show.
    ///   - oldResult: The result of highlighting `diff.old.string`.
    ///   - newResult: The result of highlighting `diff.new.string`.
    ///   - inlineGranularity: Whether to mark changed words or characters
    ///     within replaced lines, or `nil` to mark none.
    /// - Throws: `TokenValidationError` when a result wasn't made for its
    ///   text.
    public init(
        diff: TextDiff,
        oldResult: HighlightResult,
        newResult: HighlightResult,
        inlineGranularity: InlineGranularity? = .words
    ) throws {
        try oldResult.validateSource(diff.old.string)
        try newResult.validateSource(diff.new.string)
        self.init(diff: diff, oldTokens: oldResult.tokens, newTokens: newResult.tokens, inlineGranularity: inlineGranularity)
    }

    private init(diff: TextDiff, oldTokens: [HighlightToken], newTokens: [HighlightToken], inlineGranularity: InlineGranularity?) {
        self.diff = diff
        self.oldTokens = oldTokens
        self.newTokens = newTokens
        self.inlineDiffs = inlineGranularity.map { diff.inlineDiffs(granularity: $0) } ?? []
        self.hunkHeaders = FilePatch(diff: diff, oldName: nil, newName: nil).hunks.map(\.header)
    }

    /// The rows of a unified or side-by-side view of the diff's hunks.
    ///
    /// Each hunk starts with a ``DiffRow/Kind/hunkHeader`` row. In the
    /// unified layout, every other row shows one line: a context line has
    /// both an old and a new line, a deleted line only an old one, and an
    /// inserted line only a new one. In the side-by-side layout, replaced
    /// lines pair up in ``DiffRow/Kind/modified`` rows, and the lines left
    /// over when one side has more get rows with an empty other side.
    ///
    /// - Parameter layout: The layout of the rows.
    /// - Returns: The rows in display order.
    public func rows(layout: DiffLayout = .unified) -> [DiffRow] {
        let oldLines = LineDecorations(text: diff.old, tokens: oldTokens, changes: inlineDiffs.flatMap(\.deletedRanges))
        let newLines = LineDecorations(text: diff.new, tokens: newTokens, changes: inlineDiffs.flatMap(\.insertedRanges))
        func old(_ index: Int, _ role: CodeRole?) -> DiffRowLine {
            oldLines.line(index, role: role)
        }
        func new(_ index: Int, _ role: CodeRole?) -> DiffRowLine {
            newLines.line(index, role: role)
        }
        var rows: [DiffRow] = []
        for (hunkIndex, hunk) in diff.hunks.enumerated() {
            rows.append(DiffRow(kind: .hunkHeader, hunkIndex: hunkIndex, old: nil, new: nil))
            var deleted: [Int] = []
            var inserted: [Int] = []
            func flush() {
                switch layout {
                case .unified:
                    for line in deleted {
                        rows.append(DiffRow(kind: .deleted, hunkIndex: hunkIndex, old: old(line, .deletion), new: nil))
                    }
                    for line in inserted {
                        rows.append(DiffRow(kind: .inserted, hunkIndex: hunkIndex, old: nil, new: new(line, .addition)))
                    }
                case .sideBySide:
                    for offset in 0..<max(deleted.count, inserted.count) {
                        let oldLine = offset < deleted.count ? old(deleted[offset], .deletion) : nil
                        let newLine = offset < inserted.count ? new(inserted[offset], .addition) : nil
                        let kind: DiffRow.Kind = oldLine == nil ? .inserted : newLine == nil ? .deleted : .modified
                        rows.append(DiffRow(kind: kind, hunkIndex: hunkIndex, old: oldLine, new: newLine))
                    }
                }
                deleted.removeAll()
                inserted.removeAll()
            }
            for change in hunk.changes {
                switch change.kind {
                case .context:
                    flush()
                    if let oldLine = change.oldLine, let newLine = change.newLine {
                        rows.append(DiffRow(kind: .context, hunkIndex: hunkIndex, old: old(oldLine, nil), new: new(newLine, nil)))
                    }
                case .deleted:
                    // A deletion after insertions starts a new change.
                    if !inserted.isEmpty { flush() }
                    if let oldLine = change.oldLine { deleted.append(oldLine) }
                case .inserted:
                    if let newLine = change.newLine { inserted.append(newLine) }
                }
            }
            flush()
        }
        return rows
    }
}

/// One row of a diff view.
public struct DiffRow: Sendable, Hashable {
    /// What a row shows.
    public enum Kind: Sendable, Hashable, CaseIterable {
        /// The start of a hunk; ``HighlightedDiff/hunkHeaders`` has its text.
        case hunkHeader
        /// An unchanged line, on both sides.
        case context
        /// A deleted line, with no new line beside it.
        case deleted
        /// An inserted line, with no old line beside it.
        case inserted
        /// A deleted line and the inserted line that replaces it, side by
        /// side.
        case modified
    }

    /// What the row shows.
    public var kind: Kind

    /// The index of the row's hunk in the diff's hunks.
    public var hunkIndex: Int

    /// The old text's line, or `nil` for a hunk header or an inserted line.
    public var old: DiffRowLine?

    /// The new text's line, or `nil` for a hunk header or a deleted line.
    public var new: DiffRowLine?

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - kind: What the row shows.
    ///   - hunkIndex: The index of the row's hunk.
    ///   - old: The old text's line, if any.
    ///   - new: The new text's line, if any.
    public init(kind: Kind, hunkIndex: Int, old: DiffRowLine?, new: DiffRowLine?) {
        self.kind = kind
        self.hunkIndex = hunkIndex
        self.old = old
        self.new = new
    }
}

/// One line of the old or new text in a ``DiffRow``.
///
/// Ranges of ``tokens`` and ``changedRanges`` are UTF-16 offsets from the
/// start of the line, so they apply directly to the line's text.
public struct DiffRowLine: Sendable, Hashable {
    /// The line's zero-based index in its text.
    public var index: Int

    /// The UTF-16 range of the line's content in its text, without the line
    /// break.
    public var range: NSRange

    /// The line's content, without the line break.
    public var text: String

    /// The syntax tokens on the line, clipped to it.
    public var tokens: [HighlightToken]

    /// The changed words or characters on the line.
    public var changedRanges: [NSRange]

    /// `deletion` for a deleted line, `addition` for an inserted one, and
    /// `nil` for a context line.
    public var role: CodeRole?

    /// Creates a row line.
    ///
    /// - Parameters:
    ///   - index: The line's index in its text.
    ///   - range: The range of the line's content in its text.
    ///   - text: The line's content.
    ///   - tokens: The syntax tokens, relative to the line.
    ///   - changedRanges: The changed parts, relative to the line.
    ///   - role: `deletion`, `addition` or `nil`.
    public init(index: Int, range: NSRange, text: String, tokens: [HighlightToken], changedRanges: [NSRange], role: CodeRole?) {
        self.index = index
        self.range = range
        self.text = text
        self.tokens = tokens
        self.changedRanges = changedRanges
        self.role = role
    }
}

/// Tokens and changed ranges of a text, split by line.
struct LineDecorations {
    let text: DiffText
    let tokens: [[HighlightToken]]
    let changes: [[NSRange]]

    init(text: DiffText, tokens: [HighlightToken], changes: [NSRange]) {
        self.text = text
        self.tokens = Self.split(tokens, lines: text.lines) { HighlightToken(range: $1, scopes: $0.scopes) }
        self.changes = Self.split(changes.sorted { $0.location < $1.location }, lines: text.lines) { $1 }
    }

    func line(_ index: Int, role: CodeRole?) -> DiffRowLine {
        let range = text.lines[index].contentRange
        return DiffRowLine(
            index: index,
            range: range,
            text: String(text.content(ofLine: index)),
            tokens: tokens[index],
            changedRanges: changes[index],
            role: role
        )
    }

    /// Clips ordered, non-overlapping ranged items to each line's content,
    /// relative to the line's start.
    static func split<Item: RangedItem, Output>(
        _ items: [Item],
        lines: [DiffLine],
        make: (Item, NSRange) -> Output
    ) -> [[Output]] {
        var output: [[Output]] = []
        output.reserveCapacity(lines.count)
        var first = 0
        for line in lines {
            let start = line.start
            let end = start + line.contentLength
            var clipped: [Output] = []
            while first < items.count, NSMaxRange(items[first].range) <= start {
                first += 1
            }
            var index = first
            while index < items.count, items[index].range.location < end {
                let range = items[index].range
                let lower = max(range.location, start)
                let upper = min(NSMaxRange(range), end)
                if upper > lower {
                    clipped.append(make(items[index], NSRange(location: lower - start, length: upper - lower)))
                }
                index += 1
            }
            output.append(clipped)
        }
        return output
    }
}

/// A value with a UTF-16 range.
protocol RangedItem {
    var range: NSRange { get }
}

extension HighlightToken: RangedItem {}

extension NSRange: RangedItem {
    var range: NSRange { self }
}
