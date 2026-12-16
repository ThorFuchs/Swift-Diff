// SPDX-License-Identifier: Apache-2.0
import SwiftDiff
import SwiftDiffHighlight
import SwiftHighlight
import Testing

@Suite("Change bars")
struct ChangeBarsTests {
    @Test("Changes become markers and deletions")
    func markers() {
        let diff = TextDiff(old: "a\nb\nc\nd\ne\n", new: "a\nB\nc\nx\nd\n")
        var decorations = CodeLineDecorations(highlightedLines: [1], diffMarkers: [9: .removed], deletions: [9])
        decorations.setChangeBars(diff.changes)
        #expect(decorations.diffMarkers == [2: .changed, 4: .added])
        // "e" was deleted after the last line, "d" (line 5).
        #expect(decorations.deletions == [6])
        #expect(decorations.highlightedLines == [1])
        decorations.setChangeBars([])
        #expect(decorations.diffMarkers.isEmpty && decorations.deletions.isEmpty)
        #expect(!decorations.isEmpty)
    }
}
