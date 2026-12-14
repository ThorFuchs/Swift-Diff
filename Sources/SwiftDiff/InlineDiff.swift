// SPDX-License-Identifier: Apache-2.0
public import Foundation

/// The pieces that inline differences compare.
public enum InlineGranularity: Sendable, Hashable, CaseIterable {
    /// Words: runs of letters, digits and underscores, runs of white space,
    /// and every other character on its own. The default.
    case words
    /// Characters, as Swift counts them: a letter with its accents or an
    /// emoji is one character.
    case characters
}

/// The parts of replaced lines that actually changed.
///
/// A ``TextDiff`` says which lines changed; an inline difference says which
/// words or characters within them did, for highlighting them more strongly
/// than the rest of the line.
public struct InlineDiff: Sendable, Hashable {
    /// The old text's lines that were replaced.
    public var oldLines: Range<Int>

    /// The new text's lines that replace them.
    public var newLines: Range<Int>

    /// The changed parts of the old lines, as UTF-16 ranges in the old
    /// text, in order.
    public var deletedRanges: [NSRange]

    /// The changed parts of the new lines, as UTF-16 ranges in the new
    /// text, in order.
    public var insertedRanges: [NSRange]

    /// Creates an inline difference.
    ///
    /// - Parameters:
    ///   - oldLines: The old text's replaced lines.
    ///   - newLines: The new text's lines that replace them.
    ///   - deletedRanges: The changed parts of the old lines.
    ///   - insertedRanges: The changed parts of the new lines.
    public init(oldLines: Range<Int>, newLines: Range<Int>, deletedRanges: [NSRange], insertedRanges: [NSRange]) {
        self.oldLines = oldLines
        self.newLines = newLines
        self.deletedRanges = deletedRanges
        self.insertedRanges = insertedRanges
    }
}

extension TextDiff {
    /// The words or characters that changed within replaced lines.
    ///
    /// Each change that replaces old lines with new ones gets an
    /// ``InlineDiff``; changes that only delete or only insert lines have
    /// none. The pieces of the old and new lines are compared with the
    /// diff's algorithm. Ranges next to each other join; with words, so do
    /// ranges separated only by white space within a line, so a changed
    /// phrase is one range.
    ///
    /// ```swift
    /// let diff = TextDiff(old: "let total = price * 2\n", new: "let total = price * count\n")
    /// let inline = diff.inlineDiffs()[0]
    /// inline.deletedRanges     // [{20, 1}]: "2"
    /// inline.insertedRanges    // [{20, 5}]: "count"
    /// ```
    ///
    /// - Parameter granularity: Whether to compare words or characters.
    /// - Returns: An inline difference for each replacement, in order.
    public func inlineDiffs(granularity: InlineGranularity = .words) -> [InlineDiff] {
        edits.compactMap { edit -> InlineDiff? in
            guard !edit.old.isEmpty && !edit.new.isEmpty else { return nil }
            let oldBlock = InlineTokens(text: old, lines: edit.old, granularity: granularity)
            let newBlock = InlineTokens(text: new, lines: edit.new, granularity: granularity)
            var table: [[UInt8]: Int] = [:]
            func numbers(_ block: InlineTokens) -> [Int] {
                block.tokens.map { token in
                    let key = Array(token.text.utf8)
                    if let number = table[key] { return number }
                    table[key] = table.count
                    return table.count - 1
                }
            }
            let oldNumbers = numbers(oldBlock)
            let newNumbers = numbers(newBlock)
            var oldChanged = [Bool](repeating: false, count: oldNumbers.count)
            var newChanged = [Bool](repeating: false, count: newNumbers.count)
            switch options.algorithm {
            case .histogram:
                HistogramDiff.run(oldNumbers, newNumbers, 0, oldNumbers.count, 0, newNumbers.count, &oldChanged, &newChanged)
            case .myers:
                MyersDiff.run(oldNumbers, newNumbers, 0, oldNumbers.count, 0, newNumbers.count, &oldChanged, &newChanged)
            }
            ChangeCompaction.compact(old: oldNumbers, new: newNumbers, oldChanged: &oldChanged, newChanged: &newChanged)
            return InlineDiff(
                oldLines: edit.old,
                newLines: edit.new,
                deletedRanges: oldBlock.ranges(changed: oldChanged),
                insertedRanges: newBlock.ranges(changed: newChanged)
            )
        }
    }
}

/// The pieces of a run of lines, with their UTF-16 ranges in the text.
struct InlineTokens {
    struct Token {
        var text: Substring
        var range: NSRange
        var isWhitespace: Bool
        var containsLineBreak: Bool
    }

    var tokens: [Token] = []
    let granularity: InlineGranularity

    init(text: DiffText, lines: Range<Int>, granularity: InlineGranularity) {
        self.granularity = granularity
        let start = text.lines[lines.lowerBound].start
        let end = NSMaxRange(text.lines[lines.upperBound - 1].range)
        let block = text.substring(NSRange(location: start, length: end - start))
        var offset = start
        var current: (start: String.Index, offset: Int, kind: Kind)?
        var collected: [Token] = []

        func finish(at index: String.Index, offset end: Int) {
            guard let run = current else { return }
            let piece = block[run.start..<index]
            collected.append(Token(
                text: piece,
                range: NSRange(location: run.offset, length: end - run.offset),
                isWhitespace: run.kind == .whitespace,
                containsLineBreak: piece.contains { $0.isNewline }
            ))
            current = nil
        }

        var index = block.startIndex
        while index < block.endIndex {
            let character = block[index]
            let kind: Kind
            switch granularity {
            case .characters:
                kind = character.isWhitespace ? .whitespace : .other
            case .words:
                if character.isLetter || character.isNumber || character == "_" {
                    kind = .word
                } else if character.isWhitespace {
                    kind = .whitespace
                } else {
                    kind = .other
                }
            }
            // Words and white space run on; other characters stand alone,
            // and with character granularity everything does.
            let continues = granularity == .words && kind != .other && current?.kind == kind
            if !continues {
                finish(at: index, offset: offset)
                current = (index, offset, kind)
            }
            offset += character.utf16.count
            index = block.index(after: index)
        }
        finish(at: block.endIndex, offset: offset)
        tokens = collected
    }

    enum Kind {
        case word
        case whitespace
        case other
    }

    /// The ranges of the changed tokens, joined where they touch or, for
    /// words, where only white space without a line break separates them.
    func ranges(changed: [Bool]) -> [NSRange] {
        var ranges: [NSRange] = []
        var pendingGap: NSRange?
        for (token, isChanged) in zip(tokens, changed) {
            if isChanged {
                if let last = ranges.last, NSMaxRange(last) == token.range.location || pendingGap != nil {
                    ranges[ranges.count - 1] = NSRange(location: last.location, length: NSMaxRange(token.range) - last.location)
                } else {
                    ranges.append(token.range)
                }
                pendingGap = nil
            } else if granularity == .words && !ranges.isEmpty && token.isWhitespace && !token.containsLineBreak && pendingGap == nil
                        && NSMaxRange(ranges[ranges.count - 1]) == token.range.location {
                pendingGap = token.range
            } else {
                pendingGap = nil
            }
        }
        return ranges
    }
}
