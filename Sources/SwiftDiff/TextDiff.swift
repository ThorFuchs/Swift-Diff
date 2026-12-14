// SPDX-License-Identifier: Apache-2.0
public import Foundation

/// The algorithm that finds which lines changed.
public enum DiffAlgorithm: Sendable, Hashable, CaseIterable {
    /// The Histogram diff, as in `git diff --histogram`. It anchors on rare
    /// lines and gives diffs that are easier to read for code and prose. The
    /// default.
    case histogram
    /// Myers' algorithm. It finds the fewest changed lines, as in
    /// `git diff --minimal`, but may pair unrelated lines such as braces and
    /// blank lines.
    case myers
}

/// Which white space differences lines may have and still count as equal.
///
/// Each case also ignores what the ones before it ignore. Lines that differ
/// only in a final newline count as equal with every case but ``none``, as
/// in Git.
public enum IgnoredWhitespace: Sendable, Hashable, CaseIterable {
    /// Lines must be equal byte for byte. The default.
    case none
    /// A carriage return before the line feed is ignored, as
    /// `git diff --ignore-cr-at-eol` does.
    case carriageReturnAtEndOfLine
    /// White space at the end of a line is ignored, as
    /// `git diff --ignore-space-at-eol` does.
    case atEndOfLine
    /// Changes in the amount of white space are ignored, as `git diff -b`
    /// does: a run of white space matches any other run, and white space at
    /// the end of a line is ignored.
    case changes
    /// All white space is ignored, as `git diff -w` does.
    case all
}

/// Options for comparing two texts.
public struct DiffOptions: Sendable, Hashable {
    /// The algorithm that finds the changed lines. The default is
    /// ``DiffAlgorithm/histogram``.
    public var algorithm: DiffAlgorithm

    /// The number of unchanged lines shown around each change in a hunk. The
    /// default is 3, like Git. Changes separated by at most twice this many
    /// unchanged lines share a hunk.
    public var contextLines: Int

    /// Whether changes that could sit in several places go where their
    /// edges best fit the indentation, as with Git's default
    /// `--indent-heuristic`. The default is `true`; `false` matches
    /// `--no-indent-heuristic`.
    ///
    /// A block of code added after a similar block, for example, then starts
    /// at its first line rather than inside the block before it.
    public var indentHeuristic: Bool

    /// Which white space differences lines may have and still count as
    /// equal. The default is ``IgnoredWhitespace/none``.
    ///
    /// Ignored differences don't make a line changed, but the lines keep
    /// their text: unified diffs show context lines as they are in the new
    /// text, as Git does.
    public var ignoredWhitespace: IgnoredWhitespace

    /// Creates options.
    ///
    /// - Parameters:
    ///   - algorithm: The algorithm that finds the changed lines.
    ///   - contextLines: The number of unchanged lines around each change;
    ///     negative values count as 0.
    ///   - indentHeuristic: Whether ambiguous changes are placed by
    ///     indentation, like Git's default.
    ///   - ignoredWhitespace: Which white space differences lines may have
    ///     and still count as equal.
    public init(
        algorithm: DiffAlgorithm = .histogram,
        contextLines: Int = 3,
        indentHeuristic: Bool = true,
        ignoredWhitespace: IgnoredWhitespace = .none
    ) {
        self.algorithm = algorithm
        self.contextLines = max(0, contextLines)
        self.indentHeuristic = indentHeuristic
        self.ignoredWhitespace = ignoredWhitespace
    }
}

/// The differences between two texts, line by line.
///
/// ```swift
/// let diff = TextDiff(old: "a\nb\nc\n", new: "a\nB\nc\n")
/// diff.hunks.count                // 1
/// diff.changedOldLines            // [1]
/// diff.changedNewLines            // [1]
/// ```
///
/// Lines compare by their exact text and terminator, like Git: a line that
/// gains or loses its final newline, or changes from LF to CRLF, is a
/// changed line. Changed lines are placed where Git places them, so the
/// result matches `git diff --histogram`, or with
/// ``DiffOptions/indentHeuristic`` off, `git diff --histogram
/// --no-indent-heuristic`.
public struct TextDiff: Sendable, Hashable {
    /// The old text.
    public let old: DiffText

    /// The new text.
    public let new: DiffText

    /// The options the texts were compared with.
    public let options: DiffOptions

    /// The indexes of the old text's lines that were deleted or replaced.
    public let changedOldLines: IndexSet

    /// The indexes of the new text's lines that were inserted or replace
    /// old ones.
    public let changedNewLines: IndexSet

    /// The changes with their context lines, in order.
    public let hunks: [DiffHunk]

    /// Compares two strings.
    ///
    /// - Parameters:
    ///   - old: The old text.
    ///   - new: The new text.
    ///   - options: How to compare them.
    public init(old: String, new: String, options: DiffOptions = DiffOptions()) {
        self.init(old: DiffText(old), new: DiffText(new), options: options)
    }

    /// Compares two texts that are already split into lines.
    ///
    /// - Parameters:
    ///   - old: The old text.
    ///   - new: The new text.
    ///   - options: How to compare them.
    public init(old: DiffText, new: DiffText, options: DiffOptions = DiffOptions()) {
        self.old = old
        self.new = new
        self.options = options
        let table = LineTable(old: old, new: new, ignoredWhitespace: options.ignoredWhitespace)
        var oldChanged = [Bool](repeating: false, count: table.old.count)
        var newChanged = [Bool](repeating: false, count: table.new.count)
        switch options.algorithm {
        case .histogram:
            HistogramDiff.run(table.old, table.new, 0, table.old.count, 0, table.new.count, &oldChanged, &newChanged)
        case .myers:
            MyersDiff.run(table.old, table.new, 0, table.old.count, 0, table.new.count, &oldChanged, &newChanged)
        }
        ChangeCompaction.compact(
            old: table.old, new: table.new, oldChanged: &oldChanged, newChanged: &newChanged,
            oldIndents: options.indentHeuristic ? old.lines.indices.map { ChangeCompaction.indent(of: old.fullLine($0)) } : nil,
            newIndents: options.indentHeuristic ? new.lines.indices.map { ChangeCompaction.indent(of: new.fullLine($0)) } : nil
        )
        changedOldLines = IndexSet(oldChanged.indices.filter { oldChanged[$0] })
        changedNewLines = IndexSet(newChanged.indices.filter { newChanged[$0] })
        hunks = DiffHunk.build(oldChanged: oldChanged, newChanged: newChanged, contextLines: options.contextLines)
    }

    /// Whether the texts are equal.
    public var isEmpty: Bool {
        changedOldLines.isEmpty && changedNewLines.isEmpty
    }
}

/// A run of changes with the unchanged lines around them.
public struct DiffHunk: Sendable, Hashable {
    /// The zero-based indexes of the old text's lines the hunk covers.
    public var oldLines: Range<Int>

    /// The zero-based indexes of the new text's lines the hunk covers.
    public var newLines: Range<Int>

    /// The hunk's lines in order: context, deleted and inserted lines. Within
    /// each change, deleted lines come before inserted ones, as in Git.
    public var changes: [LineChange]

    /// Creates a hunk.
    ///
    /// - Parameters:
    ///   - oldLines: The old text's lines the hunk covers.
    ///   - newLines: The new text's lines the hunk covers.
    ///   - changes: The hunk's lines in order.
    public init(oldLines: Range<Int>, newLines: Range<Int>, changes: [LineChange]) {
        self.oldLines = oldLines
        self.newLines = newLines
        self.changes = changes
    }

    /// One contiguous change: deleted old lines and the inserted new lines
    /// that replace them. Either side may be empty.
    struct Edit {
        var old: Range<Int>
        var new: Range<Int>
    }

    static func edits(oldChanged: [Bool], newChanged: [Bool]) -> [Edit] {
        var edits: [Edit] = []
        var oldIndex = 0
        var newIndex = 0
        while oldIndex < oldChanged.count || newIndex < newChanged.count {
            let oldIsChanged = oldIndex < oldChanged.count && oldChanged[oldIndex]
            let newIsChanged = newIndex < newChanged.count && newChanged[newIndex]
            if !oldIsChanged && !newIsChanged {
                oldIndex += 1
                newIndex += 1
                continue
            }
            let oldStart = oldIndex
            let newStart = newIndex
            while oldIndex < oldChanged.count && oldChanged[oldIndex] { oldIndex += 1 }
            while newIndex < newChanged.count && newChanged[newIndex] { newIndex += 1 }
            edits.append(Edit(old: oldStart..<oldIndex, new: newStart..<newIndex))
        }
        return edits
    }

    static func build(oldChanged: [Bool], newChanged: [Bool], contextLines: Int) -> [DiffHunk] {
        let edits = edits(oldChanged: oldChanged, newChanged: newChanged)
        var hunks: [DiffHunk] = []
        var first = 0
        while first < edits.count {
            // Extend the hunk while the gap to the next edit fits in the
            // context of both.
            var last = first
            while last + 1 < edits.count,
                  edits[last + 1].old.lowerBound - edits[last].old.upperBound <= 2 * contextLines {
                last += 1
            }
            let leading = min(contextLines, edits[first].old.lowerBound - (first > 0 ? edits[first - 1].old.upperBound : 0))
            let trailingLimit = (last + 1 < edits.count ? edits[last + 1].old.lowerBound : oldChanged.count) - edits[last].old.upperBound
            let trailing = min(contextLines, trailingLimit)
            var changes: [LineChange] = []
            var oldLine = edits[first].old.lowerBound - leading
            var newLine = edits[first].new.lowerBound - leading
            let oldStart = oldLine
            let newStart = newLine
            for index in first...last {
                let edit = edits[index]
                while oldLine < edit.old.lowerBound {
                    changes.append(LineChange(kind: .context, oldLine: oldLine, newLine: newLine))
                    oldLine += 1
                    newLine += 1
                }
                for line in edit.old {
                    changes.append(LineChange(kind: .deleted, oldLine: line, newLine: nil))
                }
                for line in edit.new {
                    changes.append(LineChange(kind: .inserted, oldLine: nil, newLine: line))
                }
                oldLine = edit.old.upperBound
                newLine = edit.new.upperBound
            }
            for _ in 0..<trailing {
                changes.append(LineChange(kind: .context, oldLine: oldLine, newLine: newLine))
                oldLine += 1
                newLine += 1
            }
            hunks.append(DiffHunk(oldLines: oldStart..<oldLine, newLines: newStart..<newLine, changes: changes))
            first = last + 1
        }
        return hunks
    }
}

/// One line of a ``DiffHunk``.
public struct LineChange: Sendable, Hashable {
    /// What happened to the line.
    public enum Kind: Sendable, Hashable {
        /// An unchanged line shown for context.
        case context
        /// A line of the old text that isn't in the new one.
        case deleted
        /// A line of the new text that isn't in the old one.
        case inserted
    }

    /// What happened to the line.
    public var kind: Kind

    /// The line's index in the old text; `nil` for an inserted line.
    public var oldLine: Int?

    /// The line's index in the new text; `nil` for a deleted line.
    public var newLine: Int?

    /// Creates a line change.
    ///
    /// - Parameters:
    ///   - kind: What happened to the line.
    ///   - oldLine: The index in the old text, or `nil`.
    ///   - newLine: The index in the new text, or `nil`.
    public init(kind: Kind, oldLine: Int?, newLine: Int?) {
        self.kind = kind
        self.oldLine = oldLine
        self.newLine = newLine
    }
}
