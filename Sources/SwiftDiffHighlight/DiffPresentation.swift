// SPDX-License-Identifier: Apache-2.0
public import Foundation
public import SwiftHighlight

/// The text, line labels and decorations of one pane of a diff view.
///
/// A pane is a plain text that a code view can show as it is: tokens and
/// changed words are semantic highlights, deleted and inserted lines carry
/// diff markers, and the gutter shows ``lineNumberLabels`` instead of
/// numbers. Each line of the text is one line of ``lines``.
///
/// A side-by-side view has two panes with the same number of lines, so
/// line `i` of one pane sits next to line `i` of the other; a filler line
/// stands where the other side has a line and this one hasn't. A unified
/// view has one pane with old and new line numbers in its labels.
public struct DiffPane: Sendable, Hashable {
    /// The pane's text: one line per entry of ``lines``, joined by line
    /// feeds, without a final line feed.
    public var text: String

    /// What each line of the pane shows.
    public var lines: [DiffPaneLine]

    /// The gutter label of each line: its line number, old and new numbers
    /// in a unified pane, or an empty string for a filler or hunk header
    /// line.
    public var lineNumberLabels: [String]

    /// The syntax tokens, by their innermost scope, and the changed words,
    /// with ``DiffPresentation/deletedChangeScope`` or
    /// ``DiffPresentation/insertedChangeScope``. Ranges are UTF-16 offsets in
    /// ``text``.
    public var semanticHighlights: [SemanticHighlight]

    /// Diff markers for deleted lines (`removed`) and inserted lines
    /// (`added`), and hunk header lines as highlighted lines. Keys are
    /// 1-based lines of the pane.
    public var decorations: CodeLineDecorations

    /// Creates a pane.
    ///
    /// - Parameters:
    ///   - text: The pane's text.
    ///   - lines: What each line shows.
    ///   - lineNumberLabels: The gutter label of each line.
    ///   - semanticHighlights: Tokens and changed words.
    ///   - decorations: Diff markers and highlighted lines.
    public init(
        text: String,
        lines: [DiffPaneLine],
        lineNumberLabels: [String],
        semanticHighlights: [SemanticHighlight],
        decorations: CodeLineDecorations
    ) {
        self.text = text
        self.lines = lines
        self.lineNumberLabels = lineNumberLabels
        self.semanticHighlights = semanticHighlights
        self.decorations = decorations
    }

    /// The pane line that shows a line of the old text, if the pane shows it.
    ///
    /// - Parameter index: A zero-based line of the old text.
    /// - Returns: The zero-based pane line, or `nil`.
    public func paneLine(forOldLine index: Int) -> Int? {
        lines.firstIndex { $0.oldLine == index }
    }

    /// The pane line that shows a line of the new text, if the pane shows it.
    ///
    /// - Parameter index: A zero-based line of the new text.
    /// - Returns: The zero-based pane line, or `nil`.
    public func paneLine(forNewLine index: Int) -> Int? {
        lines.firstIndex { $0.newLine == index }
    }

    /// The first pane line of each hunk, in order, for next and previous
    /// change commands.
    public var hunkStarts: [Int] {
        var starts: [Int] = []
        var previous: Int?
        for (index, line) in lines.enumerated() where line.hunkIndex != previous {
            starts.append(index)
            previous = line.hunkIndex
        }
        return starts
    }

    /// The first pane line of each change: a run of deleted, inserted or
    /// filler lines.
    public var changeStarts: [Int] {
        var starts: [Int] = []
        var inChange = false
        for (index, line) in lines.enumerated() {
            let isChange = line.kind == .deleted || line.kind == .inserted || line.kind == .filler
            if isChange && !inChange { starts.append(index) }
            inChange = isChange
        }
        return starts
    }
}

/// One line of a ``DiffPane``.
public struct DiffPaneLine: Sendable, Hashable {
    /// What a pane line shows.
    public enum Kind: Sendable, Hashable, CaseIterable {
        /// A hunk header, such as `@@ -12,7 +12,8 @@ func load()`.
        case hunkHeader
        /// An unchanged line.
        case context
        /// A line of the old text that isn't in the new one.
        case deleted
        /// A line of the new text that isn't in the old one.
        case inserted
        /// An empty line beside a line the other pane has.
        case filler
    }

    /// What the line shows.
    public var kind: Kind

    /// The zero-based line of the old text it shows, if any.
    public var oldLine: Int?

    /// The zero-based line of the new text it shows, if any.
    public var newLine: Int?

    /// The index of the line's hunk in the diff.
    public var hunkIndex: Int

    /// Creates a pane line.
    ///
    /// - Parameters:
    ///   - kind: What the line shows.
    ///   - oldLine: The old text's line, if any.
    ///   - newLine: The new text's line, if any.
    ///   - hunkIndex: The index of the line's hunk.
    public init(kind: Kind, oldLine: Int?, newLine: Int?, hunkIndex: Int) {
        self.kind = kind
        self.oldLine = oldLine
        self.newLine = newLine
        self.hunkIndex = hunkIndex
    }
}

/// Lays a highlighted diff out as panes for code views.
///
/// ```swift
/// let diff = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift")
/// let (left, right) = DiffPresentation.sideBySide(diff)
/// leftEditor.textView.string = left.text
/// leftEditor.textView.semanticHighlights = left.semanticHighlights
/// leftEditor.textView.lineDecorations = left.decorations
/// leftEditor.lineNumberLabels = left.lineNumberLabels
/// ```
///
/// To show whole files rather than hunks with a few context lines, diff
/// with at least as many context lines as the longer text has lines. Equal
/// texts have no hunks, so their panes are empty.
public enum DiffPresentation {
    /// The scope of changed words in deleted lines. Give it a background
    /// color in the theme to show them.
    public static let deletedChangeScope = "swiftdiff.change.deleted"

    /// The scope of changed words in inserted lines. Give it a background
    /// color in the theme to show them.
    public static let insertedChangeScope = "swiftdiff.change.inserted"

    /// The scope of hunk header text, styled like other `meta` text.
    public static let hunkHeaderScope = "meta"

    /// Two panes, old on the left and new on the right, with filler lines
    /// so that unchanged and replaced lines sit side by side.
    ///
    /// - Parameters:
    ///   - diff: The highlighted diff.
    ///   - showsHunkHeaders: Whether each hunk starts with a header line.
    /// - Returns: The old and the new pane, with the same number of lines.
    public static func sideBySide(_ diff: HighlightedDiff, showsHunkHeaders: Bool = true) -> (old: DiffPane, new: DiffPane) {
        var old = PaneBuilder()
        var new = PaneBuilder()
        for row in diff.rows(layout: .sideBySide) {
            switch row.kind {
            case .hunkHeader:
                guard showsHunkHeaders else { continue }
                let header = diff.hunkHeaders[row.hunkIndex]
                old.appendHeader(header, hunkIndex: row.hunkIndex)
                new.appendHeader(header, hunkIndex: row.hunkIndex)
            case .context, .deleted, .inserted, .modified:
                let isChange = row.kind != .context
                if let line = row.old {
                    old.append(
                        line,
                        kind: isChange ? .deleted : .context,
                        oldLine: line.index,
                        newLine: isChange ? nil : row.new?.index,
                        label: String(line.index + 1),
                        hunkIndex: row.hunkIndex
                    )
                } else {
                    old.appendFiller(hunkIndex: row.hunkIndex)
                }
                if let line = row.new {
                    new.append(
                        line,
                        kind: isChange ? .inserted : .context,
                        oldLine: isChange ? nil : row.old?.index,
                        newLine: line.index,
                        label: String(line.index + 1),
                        hunkIndex: row.hunkIndex
                    )
                } else {
                    new.appendFiller(hunkIndex: row.hunkIndex)
                }
            }
        }
        return (old.pane, new.pane)
    }

    /// One pane with deleted lines above the inserted lines that replace
    /// them, and old and new line numbers in each label.
    ///
    /// Labels pad numbers with figure spaces (U+2007), which are as wide as
    /// digits in a font with tabular digits, so the numbers line up.
    ///
    /// - Parameters:
    ///   - diff: The highlighted diff.
    ///   - showsHunkHeaders: Whether each hunk starts with a header line.
    /// - Returns: The pane.
    public static func unified(_ diff: HighlightedDiff, showsHunkHeaders: Bool = true) -> DiffPane {
        let width = String(max(diff.diff.old.lines.count, diff.diff.new.lines.count, 1)).count
        func number(_ index: Int?) -> String {
            let text = index.map { String($0 + 1) } ?? ""
            return String(repeating: "\u{2007}", count: width - text.count) + text
        }
        var pane = PaneBuilder()
        for row in diff.rows(layout: .unified) {
            switch row.kind {
            case .hunkHeader:
                if showsHunkHeaders {
                    pane.appendHeader(diff.hunkHeaders[row.hunkIndex], hunkIndex: row.hunkIndex)
                }
            case .context, .modified:
                guard let line = row.new ?? row.old else { continue }
                pane.append(
                    line,
                    kind: .context,
                    oldLine: row.old?.index,
                    newLine: row.new?.index,
                    label: number(row.old?.index) + " " + number(row.new?.index),
                    hunkIndex: row.hunkIndex
                )
            case .deleted:
                guard let line = row.old else { continue }
                pane.append(line, kind: .deleted, oldLine: line.index, newLine: nil,
                            label: number(line.index) + " " + number(nil), hunkIndex: row.hunkIndex)
            case .inserted:
                guard let line = row.new else { continue }
                pane.append(line, kind: .inserted, oldLine: nil, newLine: line.index,
                            label: number(nil) + " " + number(line.index), hunkIndex: row.hunkIndex)
            }
        }
        return pane.pane
    }
}

/// Collects a pane line by line.
struct PaneBuilder {
    private var texts: [String] = []
    private var lines: [DiffPaneLine] = []
    private var labels: [String] = []
    private var highlights: [SemanticHighlight] = []
    private var decorations = CodeLineDecorations()
    /// The UTF-16 offset where the next line starts.
    private var offset = 0

    var pane: DiffPane {
        DiffPane(
            text: texts.joined(separator: "\n"),
            lines: lines,
            lineNumberLabels: labels,
            semanticHighlights: highlights,
            decorations: decorations
        )
    }

    mutating func append(_ line: DiffRowLine, kind: DiffPaneLine.Kind, oldLine: Int?, newLine: Int?, label: String, hunkIndex: Int) {
        let start = offset
        for token in line.tokens {
            highlights.append(SemanticHighlight(range: shifted(token.range, by: start), scope: token.scope))
        }
        let changeScope: String? = switch kind {
        case .deleted: DiffPresentation.deletedChangeScope
        case .inserted: DiffPresentation.insertedChangeScope
        default: nil
        }
        if let changeScope {
            for range in line.changedRanges {
                highlights.append(SemanticHighlight(range: shifted(range, by: start), scope: changeScope))
            }
        }
        switch kind {
        case .deleted: decorations.diffMarkers[lines.count + 1] = .removed
        case .inserted: decorations.diffMarkers[lines.count + 1] = .added
        default: break
        }
        add(line.text, DiffPaneLine(kind: kind, oldLine: oldLine, newLine: newLine, hunkIndex: hunkIndex), label: label)
    }

    mutating func appendFiller(hunkIndex: Int) {
        add("", DiffPaneLine(kind: .filler, oldLine: nil, newLine: nil, hunkIndex: hunkIndex), label: "")
    }

    mutating func appendHeader(_ header: String, hunkIndex: Int) {
        let length = header.utf16.count
        if length > 0 {
            highlights.append(SemanticHighlight(range: NSRange(location: offset, length: length), scope: DiffPresentation.hunkHeaderScope))
        }
        decorations.highlightedLines.insert(lines.count + 1)
        add(header, DiffPaneLine(kind: .hunkHeader, oldLine: nil, newLine: nil, hunkIndex: hunkIndex), label: "")
    }

    private mutating func add(_ text: String, _ line: DiffPaneLine, label: String) {
        texts.append(text)
        lines.append(line)
        labels.append(label)
        // The line and its line feed.
        offset += text.utf16.count + 1
    }

    private func shifted(_ range: NSRange, by start: Int) -> NSRange {
        NSRange(location: range.location + start, length: range.length)
    }
}
