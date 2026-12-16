// SPDX-License-Identifier: Apache-2.0
import Foundation
import SwiftDiff
import Testing

@Suite("Text changes")
struct TextChangeTests {
    @Test("Changes are added, modified or deleted lines")
    func kinds() {
        let diff = TextDiff(old: "a\nb\nc\nd\n", new: "a\nB\nc\nx\ny\n", options: DiffOptions(contextLines: 0))
        #expect(diff.changes == [
            TextChange(kind: .modified, lines: 1..<2, baseLines: 1..<2),
            TextChange(kind: .modified, lines: 3..<5, baseLines: 3..<4),
        ])
        let added = TextDiff(old: "a\nc\n", new: "a\nb\nc\n")
        #expect(added.changes == [TextChange(kind: .added, lines: 1..<2, baseLines: 1..<1)])
        let deleted = TextDiff(old: "a\nb\nc\n", new: "a\nc\n")
        #expect(deleted.changes == [TextChange(kind: .deleted, lines: 1..<1, baseLines: 1..<2)])
        #expect(deleted.change(atLine: 1)?.kind == .deleted)
        #expect(deleted.change(atLine: 0) == nil)
        #expect(added.change(atLine: 1)?.kind == .added)
        #expect(added.change(atLine: 2) == nil)
        #expect(TextDiff(old: "a\n", new: "a\n").changes.isEmpty)
    }

    @Test("Reverting a change restores the base lines")
    func reverting() {
        let diff = TextDiff(old: "a\nb\nc\n", new: "a\nB\nc\nd\n")
        let (range, replacement) = diff.reverting(diff.changes[0])
        #expect(range == NSRange(location: 2, length: 2))
        #expect(replacement == "b\n")
        let (end, nothing) = diff.reverting(diff.changes[1])
        #expect(end == NSRange(location: 6, length: 2))
        #expect(nothing == "")

        let deletion = TextDiff(old: "a\nb\n", new: "a\n")
        let (point, lines) = deletion.reverting(deletion.changes[0])
        #expect(point == NSRange(location: 2, length: 0))
        #expect(lines == "b\n")
    }

    @Test("Reverting every change gives the base", arguments: 0..<30)
    func revertAll(seed: UInt64) {
        var generator = SplitMix64(state: seed)
        let words = ["a", "b", "c", "é", "👍🏽", ""]
        func text() -> String {
            var text = (0..<Int.random(in: 0...12, using: &generator)).map { _ in
                words.randomElement(using: &generator)! + (Bool.random(using: &generator) ? "\r\n" : "\n")
            }.joined()
            if Bool.random(using: &generator) { text += words.randomElement(using: &generator)! }
            return text
        }
        let base = text()
        var current = text()
        // Revert from the last change, so earlier ranges stay valid.
        let diff = TextDiff(old: base, new: current)
        for change in diff.changes.reversed() {
            let (range, replacement) = diff.reverting(change)
            current = (current as NSString).replacingCharacters(in: range, with: replacement)
        }
        #expect(current == base)
    }
}

