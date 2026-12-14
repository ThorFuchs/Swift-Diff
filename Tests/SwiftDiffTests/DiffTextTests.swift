// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

@Suite("Line splitting")
struct DiffTextTests {
    @Test("An empty text has no lines")
    func empty() {
        let text = DiffText("")
        #expect(text.lines.isEmpty)
        #expect(text.endsWithTerminator)
        #expect(text.lineIndex(containing: 0) == 0)
    }

    @Test("Lines keep LF, CRLF and CR terminators")
    func mixedTerminators() {
        let text = DiffText("a\nbb\r\nccc\rd")
        #expect(text.lines.map(\.terminator) == [.lf, .crlf, .cr, nil])
        #expect((0..<4).map { String(text.content(ofLine: $0)) } == ["a", "bb", "ccc", "d"])
        #expect((0..<4).map { String(text.fullLine($0)) } == ["a\n", "bb\r\n", "ccc\r", "d"])
        #expect(!text.endsWithTerminator)
    }

    @Test("Full lines rebuild the exact text")
    func roundTrip() {
        let samples = ["", "\n", "\r\n", "\r", "\n\n", "\r\r\n", "a", "a\n", "a\r", "x\r\ny\n\rz", "\u{2028}a\u{2028}"]
        for sample in samples {
            let text = DiffText(sample)
            #expect(text.lines.indices.map { text.fullLine($0) }.joined() == sample)
        }
    }

    @Test("A final terminator adds no empty line")
    func finalTerminator() {
        let text = DiffText("a\nb\n")
        #expect(text.lines.count == 2)
        #expect(text.endsWithTerminator)
        #expect(text.lineIndex(containing: 4) == 2)
    }

    @Test("A lone CR at the end is a terminator")
    func trailingCarriageReturn() {
        let text = DiffText("a\r")
        #expect(text.lines.map(\.terminator) == [.cr])
        #expect(text.content(ofLine: 0) == "a")
    }

    @Test("Offsets are UTF-16 code units")
    func utf16Offsets() {
        let text = DiffText("👋🏽 hi\né\n")
        #expect(text.lines[0].contentLength == ("👋🏽 hi" as NSString).length)
        #expect(text.lines[1].start == ("👋🏽 hi\n" as NSString).length)
        #expect(text.content(ofLine: 1) == "é")
        #expect(text.utf16Count == ("👋🏽 hi\né\n" as NSString).length)
    }

    @Test("Offsets map to their lines")
    func lineIndex() {
        let text = DiffText("ab\r\ncd")
        #expect(text.lineIndex(containing: 0) == 0)
        #expect(text.lineIndex(containing: 2) == 0)
        #expect(text.lineIndex(containing: 3) == 0)
        #expect(text.lineIndex(containing: 4) == 1)
        #expect(text.lineIndex(containing: 6) == 1)
    }
}
