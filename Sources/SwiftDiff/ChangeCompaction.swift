// SPDX-License-Identifier: Apache-2.0

/// Moves groups of changed lines to the same places Git puts them.
///
/// A group of changes can often slide: deleting the second of two equal
/// lines is the same edit as deleting the first. This follows Git's
/// `xdl_change_compact`: each group slides up as far as it can, merging with
/// neighbours, then down as far as it can, and finally back up to line up
/// with a group of changes in the other text if one is in reach. Otherwise,
/// with indentation levels, Git's indentation heuristic picks the place
/// where the group's edges best fit the code's structure.
struct ChangeCompaction {
    /// The line numbers of one text.
    let records: [Int]
    /// Each line's indentation for the indentation heuristic, or `nil` to
    /// leave it out.
    let indents: [Int]?
    /// The changed flags with a sentinel `false` before and after.
    private(set) var flags: [Bool]

    init(records: [Int], changed: [Bool], indents: [Int]? = nil) {
        self.records = records
        self.indents = indents
        self.flags = [false] + changed + [false]
    }

    var changed: [Bool] {
        Array(flags[1..<(flags.count - 1)])
    }

    private var count: Int { records.count }

    private func isChanged(_ index: Int) -> Bool {
        flags[index + 1]
    }

    private mutating func setChanged(_ index: Int, _ value: Bool) {
        flags[index + 1] = value
    }

    /// A maximal run of changed lines, possibly empty, between unchanged ones.
    struct Group {
        var start: Int
        var end: Int
        var isEmpty: Bool { start == end }
    }

    func firstGroup() -> Group {
        var end = 0
        while isChanged(end) { end += 1 }
        return Group(start: 0, end: end)
    }

    func next(_ group: inout Group) -> Bool {
        if group.end == count { return false }
        group.start = group.end + 1
        group.end = group.start
        while isChanged(group.end) { group.end += 1 }
        return true
    }

    func previous(_ group: inout Group) -> Bool {
        if group.start == 0 { return false }
        group.end = group.start - 1
        group.start = group.end
        while isChanged(group.start - 1) { group.start -= 1 }
        return true
    }

    mutating func slideDown(_ group: inout Group) -> Bool {
        guard group.end < count, records[group.start] == records[group.end] else { return false }
        setChanged(group.start, false)
        group.start += 1
        setChanged(group.end, true)
        group.end += 1
        while isChanged(group.end) { group.end += 1 }
        return true
    }

    mutating func slideUp(_ group: inout Group) -> Bool {
        guard group.start > 0, records[group.start - 1] == records[group.end - 1] else { return false }
        group.start -= 1
        setChanged(group.start, true)
        group.end -= 1
        setChanged(group.end, false)
        while isChanged(group.start - 1) { group.start -= 1 }
        return true
    }

    /// Compacts the groups of this text, keeping `other` in step.
    mutating func compact(against other: ChangeCompaction) {
        var group = firstGroup()
        var otherGroup = other.firstGroup()
        while true {
            if !group.isEmpty {
                var earliestEnd = 0
                var endMatchingOther = -1
                var size: Int
                repeat {
                    size = group.end - group.start
                    endMatchingOther = -1
                    while slideUp(&group) {
                        let moved = other.previous(&otherGroup)
                        precondition(moved, "Group sync broken sliding up")
                    }
                    earliestEnd = group.end
                    if !otherGroup.isEmpty { endMatchingOther = group.end }
                    while slideDown(&group) {
                        let moved = other.next(&otherGroup)
                        precondition(moved, "Group sync broken sliding down")
                        if !otherGroup.isEmpty { endMatchingOther = group.end }
                    }
                } while size != group.end - group.start
                if group.end == earliestEnd {
                    // The group can't move.
                } else if endMatchingOther != -1 {
                    while otherGroup.isEmpty {
                        let slid = slideUp(&group)
                        precondition(slid, "Match disappeared")
                        let moved = other.previous(&otherGroup)
                        precondition(moved, "Group sync broken sliding to match")
                    }
                } else if let indents {
                    let best = Self.bestShift(for: group, size: size, earliestEnd: earliestEnd, indents: indents)
                    while group.end > best {
                        let slid = slideUp(&group)
                        precondition(slid, "Best shift unreached")
                        let moved = other.previous(&otherGroup)
                        precondition(moved, "Group sync broken sliding to the best shift")
                    }
                }
            }
            if !next(&group) { break }
            let moved = other.next(&otherGroup)
            precondition(moved, "Group sync broken moving to next group")
        }
    }

    /// Compacts both texts' changes, the old text first, as Git does.
    static func compact(
        old: [Int], new: [Int], oldChanged: inout [Bool], newChanged: inout [Bool],
        oldIndents: [Int]? = nil, newIndents: [Int]? = nil
    ) {
        var oldFile = ChangeCompaction(records: old, changed: oldChanged, indents: oldIndents)
        var newFile = ChangeCompaction(records: new, changed: newChanged, indents: newIndents)
        oldFile.compact(against: newFile)
        newFile.compact(against: oldFile)
        oldChanged = oldFile.changed
        newChanged = newFile.changed
    }

    // MARK: Indentation heuristic

    /// The end, between the group's highest place and its current, lowest
    /// one, where the group's two edges score best (Git's
    /// `XDF_INDENT_HEURISTIC`).
    static func bestShift(for group: Group, size: Int, earliestEnd: Int, indents: [Int]) -> Int {
        var shift = max(earliestEnd, group.end - size - 1, group.end - maximumSliding)
        var best = -1
        var bestScore = SplitScore()
        while shift <= group.end {
            var score = SplitScore()
            score.add(SplitMeasurement(at: shift, indents: indents))
            score.add(SplitMeasurement(at: shift - size, indents: indents))
            if best == -1 || score.compare(to: bestScore) <= 0 {
                bestScore = score
                best = shift
            }
            shift += 1
        }
        return best
    }

    /// How far the heuristic looks back from the lowest place.
    static let maximumSliding = 100

    /// The indentation of a line, with tabs to multiples of 8, at most 200;
    /// -1 for a blank line.
    static func indent(of line: Substring) -> Int {
        var indent = 0
        for byte in line.utf8 {
            switch byte {
            case 0x20: indent += 1
            case 0x09: indent += 8 - indent % 8
            case 0x0A, 0x0B, 0x0C, 0x0D: break
            default: return indent
            }
            if indent >= 200 { return 200 }
        }
        return -1
    }

    /// The surroundings of a split between two lines.
    struct SplitMeasurement {
        var endOfFile: Bool
        /// The indentation of the line after the split, -1 when blank.
        var indent: Int
        /// The blank lines just above the split.
        var preBlank = 0
        /// The indentation of the nearest non-blank line above, -1 if none.
        var preIndent = -1
        /// The blank lines after the line after the split.
        var postBlank = 0
        /// The indentation of the nearest non-blank line after that.
        var postIndent = -1

        init(at split: Int, indents: [Int]) {
            if split >= indents.count {
                endOfFile = true
                indent = -1
            } else {
                endOfFile = false
                indent = indents[split]
            }
            var index = split - 1
            while index >= 0 {
                preIndent = indents[index]
                if preIndent != -1 { break }
                preBlank += 1
                if preBlank == 20 {
                    preIndent = 0
                    break
                }
                index -= 1
            }
            index = split + 1
            while index < indents.count {
                postIndent = indents[index]
                if postIndent != -1 { break }
                postBlank += 1
                if postBlank == 20 {
                    postIndent = 0
                    break
                }
                index += 1
            }
        }
    }

    /// The badness of a split; lower is better.
    struct SplitScore {
        var effectiveIndent = 0
        var penalty = 0

        mutating func add(_ measurement: SplitMeasurement) {
            if measurement.preIndent == -1 && measurement.preBlank == 0 { penalty += 1 }
            if measurement.endOfFile { penalty += 21 }
            let postBlank = measurement.indent == -1 ? 1 + measurement.postBlank : 0
            let totalBlank = measurement.preBlank + postBlank
            penalty += -30 * totalBlank
            penalty += 6 * postBlank
            let indent = measurement.indent != -1 ? measurement.indent : measurement.postIndent
            let anyBlanks = totalBlank != 0
            effectiveIndent += indent
            if indent == -1 || measurement.preIndent == -1 {
                // Nothing to compare.
            } else if indent > measurement.preIndent {
                penalty += anyBlanks ? 10 : -4
            } else if indent == measurement.preIndent {
                // Same level.
            } else if measurement.postIndent != -1 && measurement.postIndent > indent {
                // Probably the start of a block.
                penalty += anyBlanks ? 17 : 24
            } else {
                // Probably the end of a block.
                penalty += anyBlanks ? 17 : 23
            }
        }

        func compare(to other: SplitScore) -> Int {
            let indents = (effectiveIndent > other.effectiveIndent ? 1 : 0) - (effectiveIndent < other.effectiveIndent ? 1 : 0)
            return 60 * indents + penalty - other.penalty
        }
    }
}
