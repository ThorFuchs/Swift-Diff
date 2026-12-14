// SPDX-License-Identifier: Apache-2.0
public import Foundation

/// A text split into lines, the input to every diff.
///
/// Lines keep their terminators, so a diff can rebuild the exact text,
/// including mixed line endings and a missing final newline. Positions are
/// UTF-16 offsets, the same unit as `NSRange` in Swift-Highlight and
/// Swift-LSP, so ranges need no conversion.
///
/// A line feed (LF), a carriage return followed by a line feed (CRLF) and a
/// lone carriage return (CR) each end a line, as in Apple's text system.
/// Other Unicode line separators don't. Git ends lines only at LF, so for
/// texts with lone CRs, line numbers differ from Git's.
public struct DiffText: Sendable, Hashable {
    /// The full text.
    public let string: String

    /// The lines in order. An empty text has no lines; a text that ends with a
    /// terminator has no empty line after it.
    public let lines: [DiffLine]

    /// Splits `string` into lines.
    ///
    /// - Parameter string: The text to split.
    public init(_ string: String) {
        self.string = string
        var lines: [DiffLine] = []
        var lineStart = 0
        var offset = 0
        var previousWasCarriageReturn = false
        for unit in string.utf16 {
            if previousWasCarriageReturn {
                previousWasCarriageReturn = false
                if unit == 0x0A {
                    lines.append(DiffLine(start: lineStart, contentLength: offset - 1 - lineStart, terminator: .crlf))
                    offset += 1
                    lineStart = offset
                    continue
                }
                lines.append(DiffLine(start: lineStart, contentLength: offset - 1 - lineStart, terminator: .cr))
                lineStart = offset
            }
            if unit == 0x0A {
                lines.append(DiffLine(start: lineStart, contentLength: offset - lineStart, terminator: .lf))
                lineStart = offset + 1
            } else if unit == 0x0D {
                previousWasCarriageReturn = true
            }
            offset += 1
        }
        if previousWasCarriageReturn {
            lines.append(DiffLine(start: lineStart, contentLength: offset - 1 - lineStart, terminator: .cr))
            lineStart = offset
        }
        if lineStart < offset {
            lines.append(DiffLine(start: lineStart, contentLength: offset - lineStart, terminator: nil))
        }
        self.lines = lines
    }

    /// The length of the text in UTF-16 code units.
    public var utf16Count: Int {
        string.utf16.count
    }

    /// Whether the last line ends with a terminator. An empty text counts as
    /// ending with one, because it has no unterminated line.
    public var endsWithTerminator: Bool {
        lines.last.map { $0.terminator != nil } ?? true
    }

    /// The text of a line without its terminator.
    ///
    /// - Parameter index: A valid index into ``lines``.
    /// - Returns: The line's content.
    public func content(ofLine index: Int) -> Substring {
        substring(lines[index].contentRange)
    }

    /// The text of a line including its terminator.
    ///
    /// - Parameter index: A valid index into ``lines``.
    /// - Returns: The line's content and terminator.
    public func fullLine(_ index: Int) -> Substring {
        substring(lines[index].range)
    }

    /// The index of the line that contains a UTF-16 offset.
    ///
    /// An offset inside a terminator belongs to that terminator's line. The
    /// offset at the very end of the text belongs to the last line, unless the
    /// text ends with a terminator, where it belongs to the empty line that
    /// would follow: the result is then `lines.count`.
    ///
    /// - Parameter offset: A UTF-16 offset from `0` through ``utf16Count``.
    /// - Returns: A line index from `0` through `lines.count`.
    public func lineIndex(containing offset: Int) -> Int {
        precondition(offset >= 0 && offset <= utf16Count, "Offset \(offset) is outside the text")
        var low = 0
        var high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if NSMaxRange(lines[middle].range) <= offset {
                low = middle + 1
            } else {
                high = middle
            }
        }
        if low == lines.count, let last = lines.last, last.terminator == nil {
            return lines.count - 1
        }
        return low
    }

    private func substring(_ range: NSRange) -> Substring {
        let utf16 = string.utf16
        let start = utf16.index(utf16.startIndex, offsetBy: range.location)
        let end = utf16.index(start, offsetBy: range.length)
        return string[start..<end]
    }
}

/// One line of a ``DiffText``.
public struct DiffLine: Sendable, Hashable {
    /// The UTF-16 offset where the line starts.
    public let start: Int

    /// The length of the line's content in UTF-16 code units, without its
    /// terminator.
    public let contentLength: Int

    /// The line's terminator, or `nil` for a last line without one.
    public let terminator: LineTerminator?

    /// Creates a line.
    ///
    /// - Parameters:
    ///   - start: The UTF-16 offset where the line starts.
    ///   - contentLength: The content's length in UTF-16 code units.
    ///   - terminator: The terminator, or `nil` for none.
    public init(start: Int, contentLength: Int, terminator: LineTerminator?) {
        self.start = start
        self.contentLength = contentLength
        self.terminator = terminator
    }

    /// The UTF-16 range of the content, without the terminator.
    public var contentRange: NSRange {
        NSRange(location: start, length: contentLength)
    }

    /// The UTF-16 range of the content and the terminator.
    public var range: NSRange {
        NSRange(location: start, length: contentLength + (terminator?.utf16Count ?? 0))
    }
}

/// The character sequence that ends a line.
public enum LineTerminator: String, Sendable, Hashable, CaseIterable {
    /// A line feed, `\n`.
    case lf = "\n"
    /// A carriage return followed by a line feed, `\r\n`.
    case crlf = "\r\n"
    /// A carriage return, `\r`.
    case cr = "\r"

    /// The terminator's length in UTF-16 code units.
    public var utf16Count: Int {
        self == .crlf ? 2 : 1
    }
}
