// SPDX-License-Identifier: Apache-2.0

/// How conflicts appear in a merged text.
public enum ConflictStyle: Sendable, Hashable, CaseIterable {
    /// Both sides between `<<<<<<<`, `=======` and `>>>>>>>` markers, as Git
    /// writes them by default. Conflicts shrink to the lines where the sides
    /// differ.
    case merge
    /// Both sides and, after `|||||||`, the base lines they replaced, as
    /// `diff3 -m` and Git's `diff3` style write them. Conflicts aren't
    /// shrunk, so the base lines match.
    case diff3
    /// Like ``diff3``, but lines both sides share at the start and end of a
    /// conflict move out of it, as in Git's `zdiff3` style.
    case zealousDiff3
}

/// How a merged text shows a conflict.
public enum ConflictResolution: Sendable, Hashable, CaseIterable {
    /// Both sides between conflict markers, in the ``MergeOptions/style``.
    case markers
    /// Our side only, as `git merge-file --ours`.
    case ours
    /// Their side only, as `git merge-file --theirs`.
    case theirs
    /// Our lines followed by theirs, without markers, as
    /// `git merge-file --union`.
    case union
}

/// Options for merging texts.
public struct MergeOptions: Sendable, Hashable {
    /// The algorithm that compares each side with the base. The default is
    /// ``DiffAlgorithm/histogram``.
    public var algorithm: DiffAlgorithm

    /// How conflicts appear. The default is ``ConflictStyle/merge``.
    public var style: ConflictStyle

    /// The number of characters in each conflict marker; 7 by default, as in
    /// Git.
    public var markerSize: Int

    /// The label after `<<<<<<<`, or `nil` for none. The default is
    /// `"ours"`.
    public var oursLabel: String?

    /// The label after `|||||||` in the diff3 styles, or `nil` for none. The
    /// default is `"base"`.
    public var baseLabel: String?

    /// The label after `>>>>>>>`, or `nil` for none. The default is
    /// `"theirs"`.
    public var theirsLabel: String?

    /// Creates options.
    ///
    /// - Parameters:
    ///   - algorithm: The algorithm that compares each side with the base.
    ///   - style: How conflicts appear.
    ///   - markerSize: The number of characters in each conflict marker;
    ///     values below 1 count as 7.
    ///   - oursLabel: The label after `<<<<<<<`.
    ///   - baseLabel: The label after `|||||||`.
    ///   - theirsLabel: The label after `>>>>>>>`.
    public init(
        algorithm: DiffAlgorithm = .histogram,
        style: ConflictStyle = .merge,
        markerSize: Int = 7,
        oursLabel: String? = "ours",
        baseLabel: String? = "base",
        theirsLabel: String? = "theirs"
    ) {
        self.algorithm = algorithm
        self.style = style
        self.markerSize = markerSize < 1 ? 7 : markerSize
        self.oursLabel = oursLabel
        self.baseLabel = baseLabel
        self.theirsLabel = theirsLabel
    }
}

/// A three-way merge: two texts that both started from a common base,
/// combined into one.
///
/// ```swift
/// let merge = TextMerge(base: "a\nb\nc\n", ours: "A\nb\nc\n", theirs: "a\nb\nC\n")
/// merge.hasConflicts   // false
/// merge.text           // "A\nb\nC\n"
/// ```
///
/// Changes that only one side made, or that both made the same way, merge
/// cleanly. Changes of both sides that overlap or touch become
/// ``MergeConflict`` values, shown with conflict markers in ``text`` or
/// resolved by `text(resolving:)`. The result is byte for byte what
/// `git merge-file --diff-algorithm=histogram` writes, in each
/// ``ConflictStyle``; the package's tests compare it with Git's output.
public struct TextMerge: Sendable, Hashable {
    /// The common base.
    public let base: DiffText

    /// Our side.
    public let ours: DiffText

    /// Their side.
    public let theirs: DiffText

    /// The options the texts were merged with.
    public let options: MergeOptions

    /// The merged text as a sequence of regions, in order.
    public let regions: [MergeRegion]

    /// Merges two texts that both started from `base`.
    ///
    /// - Parameters:
    ///   - base: The common base.
    ///   - ours: Our side.
    ///   - theirs: Their side.
    ///   - options: How to compare and how to show conflicts.
    public init(base: String, ours: String, theirs: String, options: MergeOptions = MergeOptions()) {
        self.init(base: DiffText(base), ours: DiffText(ours), theirs: DiffText(theirs), options: options)
    }

    /// Merges two texts, already split into lines, that both started from
    /// `base`.
    ///
    /// - Parameters:
    ///   - base: The common base.
    ///   - ours: Our side.
    ///   - theirs: Their side.
    ///   - options: How to compare and how to show conflicts.
    public init(base: DiffText, ours: DiffText, theirs: DiffText, options: MergeOptions = MergeOptions()) {
        self.base = base
        self.ours = ours
        self.theirs = theirs
        self.options = options
        regions = ThreeWayMerge(base: base, ours: ours, theirs: theirs, options: options).regions()
    }

    /// The conflicts, in order.
    public var conflicts: [MergeConflict] {
        regions.compactMap { region -> MergeConflict? in
            guard case .conflict(let conflict) = region else { return nil }
            return conflict
        }
    }

    /// Whether any changes conflict.
    public var hasConflicts: Bool {
        regions.contains { region -> Bool in
            guard case .conflict = region else { return false }
            return true
        }
    }

    /// The merged text, with conflict markers around each conflict.
    public var text: String {
        text(resolving: .markers)
    }

    /// The merged text, with every conflict shown or resolved one way.
    ///
    /// - Parameter resolution: How to show each conflict.
    /// - Returns: The merged text.
    public func text(resolving resolution: ConflictResolution) -> String {
        text { _ in resolution }
    }

    /// The merged text, with each conflict shown or resolved as `resolve`
    /// decides.
    ///
    /// ```swift
    /// let text = merge.text { conflict in
    ///     conflict.theirs.isEmpty ? .ours : .markers
    /// }
    /// ```
    ///
    /// - Parameter resolve: Decides how to show a conflict.
    /// - Returns: The merged text.
    public func text(resolving resolve: (MergeConflict) -> ConflictResolution) -> String {
        var text = ""
        for region in regions {
            switch region {
            case .ours(let lines):
                append(ours, lines, to: &text)
            case .theirs(let lines):
                append(theirs, lines, to: &text)
            case .conflict(let conflict):
                let carriageReturn = needsCarriageReturn(conflict) ? "\r" : ""
                switch resolve(conflict) {
                case .ours:
                    append(ours, conflict.ours, to: &text)
                case .theirs:
                    append(theirs, conflict.theirs, to: &text)
                case .union:
                    append(ours, conflict.ours, endingLine: carriageReturn, to: &text)
                    append(theirs, conflict.theirs, to: &text)
                case .markers:
                    text += marker("<", options.oursLabel) + carriageReturn + "\n"
                    append(ours, conflict.ours, endingLine: carriageReturn, to: &text)
                    if options.style != .merge {
                        text += marker("|", options.baseLabel) + carriageReturn + "\n"
                        append(base, conflict.base, endingLine: carriageReturn, to: &text)
                    }
                    text += marker("=", nil) + carriageReturn + "\n"
                    append(theirs, conflict.theirs, endingLine: carriageReturn, to: &text)
                    text += marker(">", options.theirsLabel) + carriageReturn + "\n"
                }
            }
        }
        return text
    }

    private func marker(_ character: String, _ label: String?) -> String {
        String(repeating: character, count: options.markerSize) + (label.map { " " + $0 } ?? "")
    }

    /// Appends lines; with `endingLine`, ends a last line that has no
    /// terminator, so a marker can follow.
    private func append(_ source: DiffText, _ lines: Range<Int>, endingLine carriageReturn: String? = nil, to text: inout String) {
        guard !lines.isEmpty else { return }
        for index in lines {
            text += source.fullLine(index)
        }
        if let carriageReturn, source.lines[lines.upperBound - 1].terminator == nil {
            text += carriageReturn + "\n"
        }
    }

    /// Whether conflict markers end in CRLF: when the lines before the
    /// conflict on both sides and the base's first line do, as in Git.
    private func needsCarriageReturn(_ conflict: MergeConflict) -> Bool {
        var result: Bool? = Self.endsInCRLF(ours, conflict.ours.lowerBound > 0 ? conflict.ours.lowerBound - 1 : 0)
        if result != false {
            result = Self.endsInCRLF(theirs, conflict.theirs.lowerBound > 0 ? conflict.theirs.lowerBound - 1 : 0)
        }
        if result != false {
            result = Self.endsInCRLF(base, 0)
        }
        return result ?? false
    }

    /// Whether a line ends in CRLF; for a last line without terminator, the
    /// line before it. `nil` when it can't be told.
    private static func endsInCRLF(_ text: DiffText, _ index: Int) -> Bool? {
        let lines = text.lines
        if index < lines.count - 1 { return lines[index].terminator == .crlf }
        guard !lines.isEmpty else { return nil }
        if let terminator = lines[index].terminator, terminator != .cr { return terminator == .crlf }
        guard index > 0 else { return nil }
        return lines[index - 1].terminator == .crlf
    }
}

/// A part of a ``TextMerge``.
public enum MergeRegion: Sendable, Hashable {
    /// Lines of our side, by index, that are in the result: lines neither
    /// side changed, our changes, and changes both sides made the same way.
    case ours(Range<Int>)
    /// Lines of their side, by index, that replace base lines only they
    /// changed.
    case theirs(Range<Int>)
    /// Changes of both sides that overlap.
    case conflict(MergeConflict)
}

/// Overlapping changes of both sides of a ``TextMerge``.
public struct MergeConflict: Sendable, Hashable {
    /// The indexes of the base lines the changes replace. In the
    /// ``ConflictStyle/merge`` style, where conflicts shrink to the lines
    /// that differ, they can cover more than this conflict.
    public var base: Range<Int>

    /// The indexes of our lines in the conflict.
    public var ours: Range<Int>

    /// The indexes of their lines in the conflict.
    public var theirs: Range<Int>

    /// Creates a conflict.
    ///
    /// - Parameters:
    ///   - base: The base lines the changes replace.
    ///   - ours: Our lines in the conflict.
    ///   - theirs: Their lines in the conflict.
    public init(base: Range<Int>, ours: Range<Int>, theirs: Range<Int>) {
        self.base = base
        self.ours = ours
        self.theirs = theirs
    }
}

/// Git's three-way merge (`xdiff/xmerge.c`), on lines.
struct ThreeWayMerge {
    let base: DiffText
    let ours: DiffText
    let theirs: DiffText
    let options: MergeOptions

    /// One change of the merge, as in Git: `mode` 0 is a conflict, 1 takes
    /// ours, 2 takes theirs, 4 is a conflict whose sides turned out equal.
    struct Change {
        var mode: Int
        var base: Range<Int>
        var ours: Range<Int>
        var theirs: Range<Int>
    }

    func regions() -> [MergeRegion] {
        // git merge-file doesn't use the indentation heuristic.
        let diffOptions = DiffOptions(algorithm: options.algorithm, contextLines: 0, indentHeuristic: false)
        let oursEdits = TextDiff(old: base, new: ours, options: diffOptions).edits
        let theirsEdits = TextDiff(old: base, new: theirs, options: diffOptions).edits
        if oursEdits.isEmpty {
            return theirs.lines.isEmpty ? [] : [.theirs(0..<theirs.lines.count)]
        }
        if theirsEdits.isEmpty {
            return ours.lines.isEmpty ? [] : [.ours(0..<ours.lines.count)]
        }
        var changes = collect(oursEdits, theirsEdits)
        switch options.style {
        case .zealousDiff3:
            trimConflicts(&changes)
        case .diff3:
            break
        case .merge:
            changes = refineConflicts(changes)
            simplifyConflicts(&changes)
        }
        return Self.regions(of: changes, oursCount: ours.lines.count)
    }

    /// Walks both sides' edits and records each change, combining the ones
    /// that overlap or touch into conflicts.
    private func collect(_ oursEdits: [DiffHunk.Edit], _ theirsEdits: [DiffHunk.Edit]) -> [Change] {
        var changes: [Change] = []
        func append(_ mode: Int, _ base: Range<Int>, _ ours: Range<Int>, _ theirs: Range<Int>) {
            if var last = changes.last,
               ours.lowerBound <= last.ours.upperBound || theirs.lowerBound <= last.theirs.upperBound {
                if mode != last.mode { last.mode = 0 }
                last.base = last.base.lowerBound..<base.upperBound
                last.ours = last.ours.lowerBound..<ours.upperBound
                last.theirs = last.theirs.lowerBound..<theirs.upperBound
                changes[changes.count - 1] = last
            } else {
                changes.append(Change(mode: mode, base: base, ours: ours, theirs: theirs))
            }
        }
        // A side's position for a base position outside that side's edits.
        func shifted(_ position: Int, by edit: DiffHunk.Edit) -> Int {
            position - edit.old.lowerBound + edit.new.lowerBound
        }
        var oursIndex = 0
        var theirsIndex = 0
        while oursIndex < oursEdits.count && theirsIndex < theirsEdits.count {
            let mine = oursEdits[oursIndex]
            let other = theirsEdits[theirsIndex]
            if mine.old.upperBound < other.old.lowerBound {
                let start = shifted(mine.old.lowerBound, by: other)
                append(1, mine.old, mine.new, start..<(start + mine.old.count))
                oursIndex += 1
                continue
            }
            if other.old.upperBound < mine.old.lowerBound {
                let start = shifted(other.old.lowerBound, by: mine)
                append(2, other.old, start..<(start + other.old.count), other.new)
                theirsIndex += 1
                continue
            }
            if mine.old != other.old || !sameLines(mine.new, other.new) {
                // Widen both sides to the union of the base lines.
                let lower = min(mine.old.lowerBound, other.old.lowerBound)
                let upper = max(mine.old.upperBound, other.old.upperBound)
                append(
                    0,
                    lower..<upper,
                    (mine.new.lowerBound - (mine.old.lowerBound - lower))..<(mine.new.upperBound + (upper - mine.old.upperBound)),
                    (other.new.lowerBound - (other.old.lowerBound - lower))..<(other.new.upperBound + (upper - other.old.upperBound))
                )
            }
            let mineEnd = mine.old.upperBound
            let otherEnd = other.old.upperBound
            if mineEnd >= otherEnd { theirsIndex += 1 }
            if otherEnd >= mineEnd { oursIndex += 1 }
        }
        let theirsShift = theirs.lines.count - base.lines.count
        let oursShift = ours.lines.count - base.lines.count
        for mine in oursEdits[oursIndex...] {
            let start = mine.old.lowerBound + theirsShift
            append(1, mine.old, mine.new, start..<(start + mine.old.count))
        }
        for other in theirsEdits[theirsIndex...] {
            let start = other.old.lowerBound + oursShift
            append(2, other.old, start..<(start + other.old.count), other.new)
        }
        return changes
    }

    /// Whether our and their lines are the same, byte for byte.
    private func sameLines(_ oursLines: Range<Int>, _ theirsLines: Range<Int>) -> Bool {
        guard oursLines.count == theirsLines.count else { return false }
        return zip(oursLines, theirsLines).allSatisfy { ours.fullLine($0).utf8.elementsEqual(theirs.fullLine($1).utf8) }
    }

    /// Diffs the sides of each conflict and keeps only the lines that
    /// differ, splitting a conflict where its sides agree.
    private func refineConflicts(_ changes: [Change]) -> [Change] {
        var refined: [Change] = []
        for change in changes {
            guard change.mode == 0, !change.ours.isEmpty, !change.theirs.isEmpty else {
                refined.append(change)
                continue
            }
            let oursText = DiffText(change.ours.map { ours.fullLine($0) }.joined())
            let theirsText = DiffText(change.theirs.map { theirs.fullLine($0) }.joined())
            let edits = TextDiff(old: oursText, new: theirsText, options: DiffOptions(algorithm: options.algorithm, contextLines: 0, indentHeuristic: false)).edits
            guard !edits.isEmpty else {
                var equal = change
                equal.mode = 4
                refined.append(equal)
                continue
            }
            for edit in edits {
                refined.append(Change(
                    mode: 0,
                    base: change.base,
                    ours: (change.ours.lowerBound + edit.old.lowerBound)..<(change.ours.lowerBound + edit.old.upperBound),
                    theirs: (change.theirs.lowerBound + edit.new.lowerBound)..<(change.theirs.lowerBound + edit.new.upperBound)
                ))
            }
        }
        return refined
    }

    /// Joins conflicts separated by at most three lines, or by lines without
    /// letters or digits, so the result has fewer, clearer conflicts.
    private func simplifyConflicts(_ changes: inout [Change]) {
        var index = 0
        while index + 1 < changes.count {
            let first = changes[index]
            let second = changes[index + 1]
            let gap = first.ours.upperBound..<second.ours.lowerBound
            if first.mode != 0 || second.mode != 0 || (gap.count > 3 && gap.contains { Self.containsLetterOrDigit(ours.fullLine($0)) }) {
                index += 1
            } else {
                changes[index].base = min(first.base.lowerBound, second.base.lowerBound)..<max(first.base.upperBound, second.base.upperBound)
                changes[index].ours = first.ours.lowerBound..<second.ours.upperBound
                changes[index].theirs = first.theirs.lowerBound..<second.theirs.upperBound
                changes.remove(at: index + 1)
            }
        }
    }

    /// Moves lines both sides share at the start and end out of each
    /// conflict.
    private func trimConflicts(_ changes: inout [Change]) {
        for index in changes.indices where changes[index].mode == 0 {
            var oursLines = changes[index].ours
            var theirsLines = changes[index].theirs
            while !oursLines.isEmpty && !theirsLines.isEmpty && sameLines(oursLines.prefix(1), theirsLines.prefix(1)) {
                oursLines = oursLines.dropFirst()
                theirsLines = theirsLines.dropFirst()
            }
            while !oursLines.isEmpty && !theirsLines.isEmpty && sameLines(oursLines.suffix(1), theirsLines.suffix(1)) {
                oursLines = oursLines.dropLast()
                theirsLines = theirsLines.dropLast()
            }
            changes[index].ours = oursLines
            changes[index].theirs = theirsLines
        }
    }

    private static func containsLetterOrDigit(_ line: Substring) -> Bool {
        line.utf8.contains { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) }
    }

    /// The regions the changes produce: our lines up to each change, then
    /// the change.
    private static func regions(of changes: [Change], oursCount: Int) -> [MergeRegion] {
        var regions: [MergeRegion] = []
        func appendOurs(_ lines: Range<Int>) {
            guard !lines.isEmpty else { return }
            if case .ours(let previous) = regions.last, previous.upperBound == lines.lowerBound {
                regions[regions.count - 1] = .ours(previous.lowerBound..<lines.upperBound)
            } else {
                regions.append(.ours(lines))
            }
        }
        var position = 0
        for change in changes {
            switch change.mode {
            case 0:
                appendOurs(position..<change.ours.lowerBound)
                regions.append(.conflict(MergeConflict(base: change.base, ours: change.ours, theirs: change.theirs)))
            case 1:
                appendOurs(position..<change.ours.upperBound)
            case 2:
                appendOurs(position..<change.ours.lowerBound)
                if !change.theirs.isEmpty { regions.append(.theirs(change.theirs)) }
            default:
                continue
            }
            position = change.ours.upperBound
        }
        appendOurs(position..<oursCount)
        return regions
    }
}

extension TextDiff {
    /// The changes as runs of deleted and inserted lines.
    var edits: [DiffHunk.Edit] {
        var oldChanged = [Bool](repeating: false, count: old.lines.count)
        var newChanged = [Bool](repeating: false, count: new.lines.count)
        for index in changedOldLines { oldChanged[index] = true }
        for index in changedNewLines { newChanged[index] = true }
        return DiffHunk.edits(oldChanged: oldChanged, newChanged: newChanged)
    }
}
