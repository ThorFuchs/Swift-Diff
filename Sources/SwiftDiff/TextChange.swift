// SPDX-License-Identifier: Apache-2.0
public import Foundation

/// A changed region of a text compared with its base, as an editor's change
/// bars show it.
///
/// ``TextDiff/changes`` lists them with the diff's old text as the base and
/// its new text as the edited text.
public struct TextChange: Sendable, Hashable {
    /// How the region changed.
    public enum Kind: Sendable, Hashable, CaseIterable {
        /// Lines were inserted; the base has none here.
        case added
        /// Lines replaced other lines of the base.
        case modified
        /// Base lines were deleted; ``TextChange/lines`` is empty and marks
        /// where they were.
        case deleted
    }

    /// How the region changed.
    public var kind: Kind

    /// The zero-based lines of the edited text. Empty for a deletion: its
    /// lower bound is the line after the deleted lines.
    public var lines: Range<Int>

    /// The zero-based lines of the base text they replace. Empty for an
    /// addition: its lower bound is the base line after it.
    public var baseLines: Range<Int>

    /// Creates a change.
    ///
    /// - Parameters:
    ///   - kind: How the region changed.
    ///   - lines: The lines of the edited text.
    ///   - baseLines: The lines of the base text.
    public init(kind: Kind, lines: Range<Int>, baseLines: Range<Int>) {
        self.kind = kind
        self.lines = lines
        self.baseLines = baseLines
    }
}

extension TextDiff {
    /// The regions where the new text differs from the old one, in order.
    ///
    /// ```swift
    /// let diff = TextDiff(old: "a\nb\nc\n", new: "a\nB\nc\nd\n")
    /// diff.changes.map(\.kind)   // [.modified, .added]
    /// ```
    public var changes: [TextChange] {
        edits.map { edit in
            let kind: TextChange.Kind = edit.old.isEmpty ? .added : edit.new.isEmpty ? .deleted : .modified
            return TextChange(kind: kind, lines: edit.new, baseLines: edit.old)
        }
    }

    /// The change that covers a line of the new text, or the deletion just
    /// before it.
    ///
    /// - Parameter line: A zero-based line of the new text.
    /// - Returns: The change, or `nil` when the line is unchanged.
    public func change(atLine line: Int) -> TextChange? {
        changes.first { $0.lines.contains(line) || ($0.lines.isEmpty && $0.lines.lowerBound == line) }
    }

    /// The edit of the new text that undoes a change: the UTF-16 range to
    /// replace and the old text's lines to put there.
    ///
    /// Apply it through the text view, so the user can undo it.
    ///
    /// - Parameter change: One of ``changes``.
    /// - Returns: The range in the new text and its replacement.
    public func reverting(_ change: TextChange) -> (range: NSRange, replacement: String) {
        let range = Self.span(of: change.lines, in: new)
        let oldRange = Self.span(of: change.baseLines, in: old)
        let replacement = String(old.substring(oldRange))
        return (range, replacement)
    }

    /// The UTF-16 range of lines with their terminators, or the empty range
    /// where the first of them would start.
    static func span(of lines: Range<Int>, in text: DiffText) -> NSRange {
        let start = lines.lowerBound < text.lines.count ? text.lines[lines.lowerBound].start : text.utf16Count
        guard !lines.isEmpty else { return NSRange(location: start, length: 0) }
        return NSRange(location: start, length: NSMaxRange(text.lines[lines.upperBound - 1].range) - start)
    }
}
