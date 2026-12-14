// SPDX-License-Identifier: Apache-2.0

/// Moves groups of changed lines to the same places Git puts them.
///
/// A group of changes can often slide: deleting the second of two equal
/// lines is the same edit as deleting the first. This follows Git's
/// `xdl_change_compact`: each group slides up as far as it can, merging with
/// neighbours, then down as far as it can, and finally back up to line up
/// with a group of changes in the other text if one is in reach. Git's
/// indentation heuristic isn't applied; it matches `--no-indent-heuristic`.
struct ChangeCompaction {
    /// The line numbers of one text.
    let records: [Int]
    /// The changed flags with a sentinel `false` before and after.
    private(set) var flags: [Bool]

    init(records: [Int], changed: [Bool]) {
        self.records = records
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
                if group.end != earliestEnd && endMatchingOther != -1 {
                    while otherGroup.isEmpty {
                        let slid = slideUp(&group)
                        precondition(slid, "Match disappeared")
                        let moved = other.previous(&otherGroup)
                        precondition(moved, "Group sync broken sliding to match")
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
        old: [Int], new: [Int], oldChanged: inout [Bool], newChanged: inout [Bool]
    ) {
        var oldFile = ChangeCompaction(records: old, changed: oldChanged)
        var newFile = ChangeCompaction(records: new, changed: newChanged)
        oldFile.compact(against: newFile)
        newFile.compact(against: oldFile)
        oldChanged = oldFile.changed
        newChanged = newFile.changed
    }
}
