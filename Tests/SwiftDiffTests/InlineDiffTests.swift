// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

@Suite("Inline differences")
struct InlineDiffTests {
    func pieces(_ text: String, _ ranges: [NSRange]) -> [String] {
        ranges.map { (text as NSString).substring(with: $0) }
    }

    @Test("A changed word")
    func changedWord() throws {
        let old = "let total = price * 2\n"
        let new = "let total = price * count\n"
        let inline = try #require(TextDiff(old: old, new: new).inlineDiffs().first)
        #expect(inline.oldLines == 0..<1)
        #expect(inline.newLines == 0..<1)
        #expect(inline.deletedRanges == [NSRange(location: 20, length: 1)])
        #expect(inline.insertedRanges == [NSRange(location: 20, length: 5)])
    }

    @Test("Changed words separated by a space join")
    func joinedPhrase() throws {
        let old = "a quick brown fox\n"
        let new = "a slow red fox\n"
        let inline = try #require(TextDiff(old: old, new: new).inlineDiffs().first)
        #expect(pieces(old, inline.deletedRanges) == ["quick brown"])
        #expect(pieces(new, inline.insertedRanges) == ["slow red"])
    }

    @Test("Several lines and several changes")
    func severalLines() throws {
        let old = "keep\nfunc load(id: Int) {\n    fetch(id)\n}\n"
        let new = "keep\nfunc load(id: String) {\n    fetch(id, cached: true)\n}\n"
        let inline = try #require(TextDiff(old: old, new: new).inlineDiffs().first)
        #expect(inline.oldLines == 1..<3)
        #expect(pieces(old, inline.deletedRanges) == ["Int"])
        #expect(pieces(new, inline.insertedRanges) == ["String", ", cached: true"])
    }

    @Test("Pure insertions and deletions have no inline differences")
    func pureChanges() {
        #expect(TextDiff(old: "a\n", new: "a\nb\n").inlineDiffs().isEmpty)
        #expect(TextDiff(old: "a\nb\n", new: "a\n").inlineDiffs().isEmpty)
        #expect(TextDiff(old: "a\n", new: "a\n").inlineDiffs().isEmpty)
    }

    @Test("Characters, accents and emoji")
    func characters() throws {
        let old = "café 👍🏽 ok\n"
        let new = "cafe 👍🏿 ok\n"
        let words = try #require(TextDiff(old: old, new: new).inlineDiffs().first)
        #expect(pieces(old, words.deletedRanges) == ["café 👍🏽"])
        let characters = try #require(TextDiff(old: old, new: new).inlineDiffs(granularity: .characters).first)
        #expect(pieces(old, characters.deletedRanges) == ["é", "👍🏽"])
        #expect(pieces(new, characters.insertedRanges) == ["e", "👍🏿"])
    }

    @Test("Ranges point into the whole texts")
    func offsets() throws {
        let old = "first line\nx = 1\n"
        let new = "first line\nx = 2\n"
        let inline = try #require(TextDiff(old: old, new: new).inlineDiffs().first)
        #expect(inline.deletedRanges == [NSRange(location: 15, length: 1)])
        #expect(inline.insertedRanges == [NSRange(location: 15, length: 1)])
    }

    @Test("Unchanged pieces outside the ranges rebuild both texts")
    func randomEdits() {
        var generator = SplitMix64(state: 1215)
        let words = ["a", "bb", "c_d", "42", " ", "  ", "(", ")", "é", "👍", "\t"]
        for _ in 0..<200 {
            let old = (0..<Int.random(in: 1...20, using: &generator)).map { _ in words.randomElement(using: &generator)! }.joined() + "\n"
            var newWords = Array(old.dropLast()).map(String.init)
            for _ in 0..<Int.random(in: 1...4, using: &generator) {
                let index = Int.random(in: 0...newWords.count, using: &generator)
                newWords.insert(words.randomElement(using: &generator)!, at: index)
            }
            let new = newWords.joined() + "\n"
            for granularity in InlineGranularity.allCases {
                for inline in TextDiff(old: old, new: new).inlineDiffs(granularity: granularity) {
                    // Without the changed pieces and white space, both texts
                    // read the same.
                    let oldRest = remove(inline.deletedRanges, from: old)
                    let newRest = remove(inline.insertedRanges, from: new)
                    #expect(oldRest == newRest, "\(old.debugDescription) → \(new.debugDescription)")
                    for range in inline.deletedRanges + inline.insertedRanges {
                        #expect(range.length > 0)
                    }
                }
            }
        }
    }

    /// The text without the ranges and without white space, which joined
    /// ranges may take on one side only.
    func remove(_ ranges: [NSRange], from text: String) -> String {
        let string = text as NSString
        var result = ""
        var position = 0
        for range in ranges {
            result += string.substring(with: NSRange(location: position, length: range.location - position))
            position = NSMaxRange(range)
        }
        result += string.substring(from: position)
        return String(result.filter { !$0.isWhitespace })
    }
}
