// SPDX-License-Identifier: Apache-2.0
import Foundation
import SwiftDiff
import SwiftDiffHighlight
import SwiftHighlight
import Testing

@Suite("Highlighted diff rows")
struct HighlightedDiffTests {
    @Test("A unified layout shows deleted lines above inserted ones")
    func unifiedRows() {
        let diff = TextDiff(old: "a\nb\nc\n", new: "a\nB\nc\n")
        let rows = HighlightedDiff(diff: diff, language: nil).rows(layout: .unified)
        #expect(rows.map(\.kind) == [.hunkHeader, .context, .deleted, .inserted, .context])
        #expect(rows.map { $0.old?.index } == [nil, 0, 1, nil, 2])
        #expect(rows.map { $0.new?.index } == [nil, 0, nil, 1, 2])
        #expect(rows[2].old?.role == .deletion)
        #expect(rows[3].new?.role == .addition)
        #expect(rows[1].old?.role == nil)
        #expect(rows.allSatisfy { $0.hunkIndex == 0 })
    }

    @Test("A side-by-side layout pairs replaced lines")
    func sideBySideRows() {
        let diff = TextDiff(old: "a\nb\nc\nd\n", new: "a\nX\nd\n")
        let rows = HighlightedDiff(diff: diff, language: nil).rows(layout: .sideBySide)
        #expect(rows.map(\.kind) == [.hunkHeader, .context, .modified, .deleted, .context])
        #expect(rows[2].old?.text == "b")
        #expect(rows[2].new?.text == "X")
        #expect(rows[3].old?.text == "c")
        #expect(rows[3].new == nil)

        let insertion = TextDiff(old: "a\n", new: "a\nb\nc\n")
        let inserted = HighlightedDiff(diff: insertion, language: nil).rows(layout: .sideBySide)
        #expect(inserted.map(\.kind) == [.hunkHeader, .context, .inserted, .inserted])
        #expect(inserted[2].old == nil)
    }

    @Test("Hunk headers name the enclosing function")
    func hunkHeaders() {
        let old = "func a() {\n    one()\n    two()\n    three()\n    four()\n    five()\n}\n"
        let new = "func a() {\n    one()\n    two()\n    three()\n    four()\n    5()\n}\n"
        let highlighted = HighlightedDiff(diff: TextDiff(old: old, new: new, options: DiffOptions(contextLines: 1)), language: nil)
        #expect(highlighted.hunkHeaders == ["@@ -5,3 +5,3 @@ func a() {"])
        let rows = highlighted.rows()
        #expect(rows.filter { $0.kind == .hunkHeader }.count == 1)
    }

    @Test("Each line gets the tokens of its own text")
    func tokens() {
        let diff = TextDiff(old: "let a = 1\nlet b = 2\n", new: "let a = 1\nlet b = 3\n")
        let rows = HighlightedDiff(diff: diff, language: "swift").rows()
        let inserted = rows.first { $0.kind == .inserted }?.new
        #expect(inserted?.tokens.first?.range == NSRange(location: 0, length: 3))
        #expect(inserted?.tokens.first?.scope == "keyword")
        #expect(inserted?.range == NSRange(location: 10, length: 9))
        #expect(inserted?.changedRanges == [NSRange(location: 8, length: 1)])
        let deleted = rows.first { $0.kind == .deleted }?.old
        #expect(deleted?.changedRanges == [NSRange(location: 8, length: 1)])
        #expect(deleted?.tokens.allSatisfy { NSMaxRange($0.range) <= 9 } == true)
    }

    @Test("A block comment keeps its color on every line")
    func multilineTokens() {
        let old = "/* one\n   two\n*/\nlet a = 1\n"
        let new = "/* one\n   three\n*/\nlet a = 1\n"
        let rows = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift").rows()
        let inserted = rows.first { $0.kind == .inserted }?.new
        let tokens = inserted?.tokens ?? []
        #expect(!tokens.isEmpty)
        #expect(tokens.allSatisfy { $0.scopes.first == "comment" })
        #expect(tokens.map(\.range.length).reduce(0, +) == 8)
    }

    @Test("Without a known language, lines have no tokens")
    func plainText() {
        let diff = TextDiff(old: "let a = 1\n", new: "let a = 2\n")
        for language in [nil, "no-such-language"] {
            let rows = HighlightedDiff(diff: diff, language: language).rows()
            #expect(rows.allSatisfy { ($0.old?.tokens ?? []).isEmpty && ($0.new?.tokens ?? []).isEmpty })
            #expect(rows.contains { !($0.new?.changedRanges ?? []).isEmpty })
        }
    }

    @Test("Inline changes can be left out or found by character")
    func inlineGranularity() {
        let diff = TextDiff(old: "colour\n", new: "color\n")
        let none = HighlightedDiff(diff: diff, language: nil, inlineGranularity: nil)
        #expect(none.inlineDiffs.isEmpty)
        #expect(none.rows().allSatisfy { ($0.old?.changedRanges ?? []).isEmpty })
        let characters = HighlightedDiff(diff: diff, language: nil, inlineGranularity: .characters).rows()
        #expect(characters.first { $0.kind == .deleted }?.old?.changedRanges == [NSRange(location: 4, length: 1)])
        #expect(characters.first { $0.kind == .inserted }?.new?.changedRanges == [])
    }

    @Test("Line breaks stay out of the lines")
    func lineBreaks() {
        let diff = TextDiff(old: "let a = 1\r\nlet b = 2\r\n", new: "let a = 1\r\nlet b = 3\r\n")
        let rows = HighlightedDiff(diff: diff, language: "swift").rows()
        let inserted = rows.first { $0.kind == .inserted }?.new
        #expect(inserted?.text == "let b = 3")
        #expect(inserted?.range == NSRange(location: 11, length: 9))
        #expect(inserted?.tokens.allSatisfy { NSMaxRange($0.range) <= 9 } == true)
    }

    @Test("Ranges count UTF-16 code units")
    func utf16() {
        let diff = TextDiff(old: "let 👍🏽 = \"a\"\n", new: "let 👍🏽 = \"b\"\n")
        let rows = HighlightedDiff(diff: diff, language: nil).rows()
        // 👍🏽 is four UTF-16 code units.
        #expect(rows.first { $0.kind == .inserted }?.new?.changedRanges == [NSRange(location: 12, length: 1)])
    }

    @Test("Highlight results must belong to the diff's texts")
    func results() throws {
        let highlighter = Highlighter()
        let diff = TextDiff(old: "let a = 1\n", new: "let a = 2\n")
        let old = highlighter.highlight(diff.old.string, as: "swift")
        let new = highlighter.highlight(diff.new.string, as: "swift")
        let highlighted = try HighlightedDiff(diff: diff, oldResult: old, newResult: new)
        #expect(highlighted.oldTokens == old.tokens)
        #expect(highlighted.newTokens == new.tokens)
        #expect(throws: (any Error).self) {
            try HighlightedDiff(diff: diff, oldResult: new, newResult: old)
        }
    }

    @Test("Equal texts have no rows")
    func equal() {
        let highlighted = HighlightedDiff(diff: TextDiff(old: "a\n", new: "a\n"), language: "swift")
        #expect(highlighted.rows().isEmpty)
        #expect(highlighted.rows(layout: .sideBySide).isEmpty)
        #expect(highlighted.hunkHeaders.isEmpty)
    }

    @Test("Random edits show every line once, in order", arguments: 0..<20)
    func randomEdits(seed: UInt64) {
        var generator = SeededGenerator(seed: seed)
        let words = ["let", "var", "a", "b", "{", "}", "// note", "1", "\"s\""]
        func text() -> String {
            (0..<Int.random(in: 0...25, using: &generator)).map { _ in
                (0..<Int.random(in: 0...4, using: &generator)).map { _ in words.randomElement(using: &generator)! }.joined(separator: " ")
            }.map { $0 + "\n" }.joined()
        }
        let diff = TextDiff(old: text(), new: text(), options: DiffOptions(contextLines: 2))
        let highlighted = HighlightedDiff(diff: diff, language: "swift")
        for layout in DiffLayout.allCases {
            let rows = highlighted.rows(layout: layout)
            let oldIndexes = rows.compactMap { $0.old?.index }
            let newIndexes = rows.compactMap { $0.new?.index }
            #expect(oldIndexes == diff.hunks.flatMap { Array($0.oldLines) })
            #expect(newIndexes == diff.hunks.flatMap { Array($0.newLines) })
            for row in rows {
                for line in [row.old, row.new].compactMap({ $0 }) {
                    let length = (line.text as NSString).length
                    #expect(line.tokens.allSatisfy { $0.range.length > 0 && NSMaxRange($0.range) <= length })
                    #expect(line.changedRanges.allSatisfy { $0.length > 0 && NSMaxRange($0) <= length })
                }
            }
        }
    }
}

/// A deterministic random number generator (SplitMix64).
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
