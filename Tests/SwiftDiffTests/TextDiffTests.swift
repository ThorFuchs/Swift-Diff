// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

/// Rebuilds the new text from the old text and the hunks, checking that
/// context lines are equal on both sides.
func rebuildNew(from diff: TextDiff) -> String {
    var result = ""
    var oldLine = 0
    for hunk in diff.hunks {
        while oldLine < hunk.oldLines.lowerBound {
            result += diff.old.fullLine(oldLine)
            oldLine += 1
        }
        for change in hunk.changes {
            switch change.kind {
            case .context:
                let line = diff.old.fullLine(change.oldLine!)
                #expect(line == diff.new.fullLine(change.newLine!))
                result += line
            case .deleted:
                break
            case .inserted:
                result += diff.new.fullLine(change.newLine!)
            }
        }
        oldLine = hunk.oldLines.upperBound
    }
    while oldLine < diff.old.lines.count {
        result += diff.old.fullLine(oldLine)
        oldLine += 1
    }
    return result
}

/// A small seeded generator, so random tests repeat exactly.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite("Text diffs")
struct TextDiffTests {
    @Test("Equal texts have no hunks", arguments: DiffAlgorithm.allCases)
    func equalTexts(algorithm: DiffAlgorithm) {
        let diff = TextDiff(old: "a\nb\n", new: "a\nb\n", options: DiffOptions(algorithm: algorithm))
        #expect(diff.isEmpty)
        #expect(diff.hunks.isEmpty)
    }

    @Test("A replaced line is deleted, then inserted, with context")
    func replacedLine() {
        let diff = TextDiff(old: "1\n2\n3\n4\n5\n6\n7\n", new: "1\n2\n3\nfour\n5\n6\n7\n")
        #expect(diff.changedOldLines == IndexSet(integer: 3))
        #expect(diff.changedNewLines == IndexSet(integer: 3))
        #expect(diff.hunks.count == 1)
        let hunk = diff.hunks[0]
        #expect(hunk.oldLines == 0..<7)
        #expect(hunk.newLines == 0..<7)
        #expect(hunk.changes.map(\.kind) == [.context, .context, .context, .deleted, .inserted, .context, .context, .context])
        #expect(hunk.changes[3] == LineChange(kind: .deleted, oldLine: 3, newLine: nil))
        #expect(hunk.changes[4] == LineChange(kind: .inserted, oldLine: nil, newLine: 3))
    }

    @Test("Changes close together share a hunk")
    func hunkMerging() {
        let old = (0..<20).map { "line \($0)\n" }.joined()
        var lines = (0..<20).map { "line \($0)\n" }
        lines[2] = "changed\n"
        lines[8] = "changed\n"    // 5 unchanged lines between: merged with 3 context lines
        lines[17] = "changed\n"   // 8 unchanged lines between: a new hunk
        let diff = TextDiff(old: old, new: lines.joined())
        #expect(diff.hunks.count == 2)
        #expect(diff.hunks[0].oldLines == 0..<12)
        #expect(diff.hunks[1].oldLines == 14..<20)
        let tight = TextDiff(old: old, new: lines.joined(), options: DiffOptions(contextLines: 0))
        #expect(tight.hunks.map(\.oldLines) == [2..<3, 8..<9, 17..<18])
    }

    @Test("A missing final newline is a change")
    func finalNewline() {
        let diff = TextDiff(old: "a\nb", new: "a\nb\n")
        #expect(diff.changedOldLines == IndexSet(integer: 1))
        #expect(diff.changedNewLines == IndexSet(integer: 1))
    }

    @Test("Canonically equivalent lines still differ")
    func exactComparison() {
        let diff = TextDiff(old: "caf\u{E9}\n", new: "cafe\u{301}\n")
        #expect(!diff.isEmpty)
    }

    @Test("Insertions into and deletions from an empty text")
    func emptyTexts() {
        let inserted = TextDiff(old: "", new: "a\nb\n")
        #expect(inserted.changedNewLines == IndexSet(integersIn: 0..<2))
        #expect(inserted.hunks.first?.oldLines == 0..<0)
        let deleted = TextDiff(old: "a\nb\n", new: "")
        #expect(deleted.changedOldLines == IndexSet(integersIn: 0..<2))
    }

    @Test("Negative context counts as none")
    func negativeContext() {
        #expect(DiffOptions(contextLines: -2).contextLines == 0)
    }

    @Test("Random edits rebuild the new text; Myers is never larger")
    func randomEdits() {
        var generator = SplitMix64(state: 2026)
        let vocabulary = ["{\n", "}\n", "\n", "a\n", "b\n", "return\n", "x = 1\r\n", "tail"]
        for _ in 0..<300 {
            let count = Int.random(in: 0...80, using: &generator)
            let old = (0..<count).map { _ in vocabulary.randomElement(using: &generator)! }
            var new = old
            for _ in 0..<Int.random(in: 1...8, using: &generator) {
                let choice = Int.random(in: 0..<3, using: &generator)
                if choice == 0, !new.isEmpty {
                    new.remove(at: Int.random(in: 0..<new.count, using: &generator))
                } else if choice == 1 {
                    new.insert(vocabulary.randomElement(using: &generator)!, at: Int.random(in: 0...new.count, using: &generator))
                } else if !new.isEmpty {
                    new[Int.random(in: 0..<new.count, using: &generator)] = vocabulary.randomElement(using: &generator)!
                }
            }
            let oldText = old.joined()
            let newText = new.joined()
            let histogram = TextDiff(old: oldText, new: newText)
            let myers = TextDiff(old: oldText, new: newText, options: DiffOptions(algorithm: .myers))
            #expect(rebuildNew(from: histogram) == newText)
            #expect(rebuildNew(from: myers) == newText)
            #expect(myers.changedOldLines.count + myers.changedNewLines.count
                <= histogram.changedOldLines.count + histogram.changedNewLines.count)
        }
    }

    @Test("Frequent lines fall back to Myers and stay correct")
    func frequentLines() {
        let old = String(repeating: "x\n", count: 200) + "a\n"
        let new = "b\n" + String(repeating: "x\n", count: 199) + "a\n"
        let diff = TextDiff(old: old, new: new)
        #expect(rebuildNew(from: diff) == new)
        #expect(diff.changedOldLines.count == 1)
        #expect(diff.changedNewLines.count == 1)
    }
}
