// SPDX-License-Identifier: Apache-2.0
import Foundation
import SwiftDiff
import SwiftDiffHighlight
import SwiftHighlight
import Testing

@Suite("Diff presentation")
struct DiffPresentationTests {
    @Test("Side-by-side panes line up with filler lines")
    func sideBySide() {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\nb\nc\nd\n", new: "a\nB\nd\ne\n"), language: nil)
        let (old, new) = DiffPresentation.sideBySide(diff)
        #expect(old.text == "@@ -1,4 +1,4 @@\na\nb\nc\nd\n")
        #expect(new.text == "@@ -1,4 +1,4 @@\na\nB\n\nd\ne")
        #expect(old.lines.map(\.kind) == [.hunkHeader, .context, .deleted, .deleted, .context, .filler])
        #expect(new.lines.map(\.kind) == [.hunkHeader, .context, .inserted, .filler, .context, .inserted])
        #expect(old.lineNumberLabels == ["", "1", "2", "3", "4", ""])
        #expect(new.lineNumberLabels == ["", "1", "2", "", "3", "4"])
        #expect(old.decorations.diffMarkers == [3: .removed, 4: .removed])
        #expect(new.decorations.diffMarkers == [3: .added, 6: .added])
        #expect(old.decorations.highlightedLines == [1])
        #expect(old.lines[1].oldLine == 0 && old.lines[1].newLine == 0)
        #expect(new.lines[4].oldLine == 3 && new.lines[4].newLine == 2)
        #expect(old.lines[2].newLine == nil)
        #expect(old.paneLine(forOldLine: 2) == 3)
        #expect(new.paneLine(forNewLine: 3) == 5)
        #expect(new.paneLine(forOldLine: 1) == nil)
        #expect(old.changeStarts == [2, 5])
        #expect(new.changeStarts == [2, 5])
        #expect(old.hunkStarts == [0])
    }

    @Test("Changed words and tokens become semantic highlights")
    func highlights() {
        let diff = HighlightedDiff(diff: TextDiff(old: "let a = 1\n", new: "let a = 22\n"), language: "swift")
        let (old, new) = DiffPresentation.sideBySide(diff, showsHunkHeaders: false)
        #expect(old.text == "let a = 1")
        #expect(new.text == "let a = 22")
        #expect(new.semanticHighlights.contains(SemanticHighlight(range: NSRange(location: 0, length: 3), scope: "keyword")))
        #expect(new.semanticHighlights.contains(SemanticHighlight(range: NSRange(location: 8, length: 2), scope: DiffPresentation.insertedChangeScope)))
        #expect(old.semanticHighlights.contains(SemanticHighlight(range: NSRange(location: 8, length: 1), scope: DiffPresentation.deletedChangeScope)))
        #expect(old.decorations.highlightedLines.isEmpty)
    }

    @Test("Highlights move with the lines before them")
    func offsets() {
        let old = "let a = 1\nlet 👍🏽 = 2\n"
        let new = "let a = 1\nlet 👍🏽 = 3\n"
        let diff = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift")
        let (_, pane) = DiffPresentation.sideBySide(diff)
        let header = "@@ -1,2 +1,2 @@"
        #expect(pane.semanticHighlights.first == SemanticHighlight(range: NSRange(location: 0, length: header.utf16.count), scope: "meta"))
        // The header, "let a = 1", then "let 👍🏽 = 3": the 3 is 11 UTF-16
        // units into its line.
        let lineStart = header.utf16.count + 1 + 10
        #expect(pane.semanticHighlights.contains(SemanticHighlight(range: NSRange(location: lineStart + 11, length: 1), scope: DiffPresentation.insertedChangeScope)))
        for highlight in pane.semanticHighlights {
            #expect(NSMaxRange(highlight.range) <= pane.text.utf16.count)
        }
    }

    @Test("A unified pane labels lines with old and new numbers")
    func unified() {
        let diff = HighlightedDiff(diff: TextDiff(old: (1...9).map { "\($0)\n" }.joined() + "x\n", new: (1...9).map { "\($0)\n" }.joined() + "y\nz\n"), language: nil)
        let pane = DiffPresentation.unified(diff, showsHunkHeaders: false)
        #expect(pane.text == "7\n8\n9\nx\ny\nz")
        #expect(pane.lines.map(\.kind) == [.context, .context, .context, .deleted, .inserted, .inserted])
        let space = "\u{2007}"
        #expect(pane.lineNumberLabels == [
            "\(space)7 \(space)7", "\(space)8 \(space)8", "\(space)9 \(space)9",
            "10 \(space)\(space)", "\(space)\(space) 10", "\(space)\(space) 11",
        ])
        #expect(pane.decorations.diffMarkers == [4: .removed, 5: .added, 6: .added])
        #expect(pane.lines[0].oldLine == 6 && pane.lines[0].newLine == 6)
        #expect(pane.changeStarts == [3])
    }

    @Test("Every line of every pane matches its text", arguments: 0..<20)
    func randomDiffs(seed: UInt64) {
        var generator = SeededGenerator(seed: seed)
        let words = ["let", "a", "b", "{", "}", "\"s\"", "1", "é", "👍🏽"]
        func text() -> String {
            (0..<Int.random(in: 0...20, using: &generator)).map { _ in
                (0..<Int.random(in: 0...4, using: &generator)).map { _ in words.randomElement(using: &generator)! }.joined(separator: " ") + "\n"
            }.joined()
        }
        let old = text()
        let new = text()
        let diff = HighlightedDiff(diff: TextDiff(old: old, new: new, options: DiffOptions(contextLines: 1)), language: "swift")
        let (left, right) = DiffPresentation.sideBySide(diff)
        #expect(left.lines.count == right.lines.count)
        let unified = DiffPresentation.unified(diff)
        let oldLines = old.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let newLines = new.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for pane in [left, right, unified] {
            let paneLines = pane.text.isEmpty && pane.lines.isEmpty ? [] : pane.text.components(separatedBy: "\n")
            #expect(paneLines.count == pane.lines.count)
            #expect(pane.lineNumberLabels.count == pane.lines.count)
            for (text, line) in zip(paneLines, pane.lines) {
                switch line.kind {
                case .filler: #expect(text.isEmpty)
                case .deleted: #expect(text == oldLines[line.oldLine!])
                case .inserted, .context: #expect(text == newLines[line.newLine!])
                case .hunkHeader: #expect(text.hasPrefix("@@ -"))
                }
            }
            let length = pane.text.utf16.count
            #expect(pane.semanticHighlights.allSatisfy { $0.range.length > 0 && NSMaxRange($0.range) <= length })
        }
    }
}
