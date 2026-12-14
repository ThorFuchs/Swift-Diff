// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

/// Three texts with Git's merges of them.
struct GitMergeFixture {
    var name: String
    var base: String
    var ours: String
    var theirs: String
    /// `git merge-file` output for `merge`, `diff3`, `zdiff3` and `union`.
    var results: [String: String]
    /// Git's conflict count for each of them.
    var conflicts: [String: Int]

    static func all() throws -> [GitMergeFixture] {
        let root = try #require(Bundle.module.url(forResource: "MergeFixtures", withExtension: nil))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { !$0.hasPrefix(".") && $0 != "GIT_VERSION" }
            .sorted()
        return try names.map { name in
            let directory = root.appendingPathComponent(name)
            func read(_ file: String) throws -> String {
                String(decoding: try Data(contentsOf: directory.appendingPathComponent(file)), as: UTF8.self)
            }
            var conflicts: [String: Int] = [:]
            for line in try read("conflicts").split(separator: "\n") {
                let fields = line.split(separator: " ")
                conflicts[String(fields[0])] = Int(fields[1])
            }
            var results: [String: String] = [:]
            for style in ["merge", "diff3", "zdiff3", "union"] {
                results[style] = try read(style + ".txt")
            }
            return GitMergeFixture(
                name: name, base: try read("base"), ours: try read("ours"), theirs: try read("theirs"),
                results: results, conflicts: conflicts
            )
        }
    }
}

@Suite("Three-way merges")
struct TextMergeTests {
    @Test("There are merge fixtures")
    func fixturesExist() throws {
        #expect(try GitMergeFixture.all().count >= 30)
    }

    @Test("Merges match git merge-file in every style")
    func matchesGit() throws {
        let styles: [String: ConflictStyle] = ["merge": .merge, "diff3": .diff3, "zdiff3": .zealousDiff3]
        for fixture in try GitMergeFixture.all() {
            for (name, style) in styles {
                let merge = TextMerge(base: fixture.base, ours: fixture.ours, theirs: fixture.theirs, options: MergeOptions(style: style))
                #expect(merge.text == fixture.results[name], "\(fixture.name), \(name)")
                #expect(merge.conflicts.count == fixture.conflicts[name], "\(fixture.name), \(name): conflicts")
            }
            let merge = TextMerge(base: fixture.base, ours: fixture.ours, theirs: fixture.theirs)
            #expect(merge.text(resolving: .union) == fixture.results["union"], "\(fixture.name), union")
        }
    }

    @Test("Resolving with one side leaves no markers and keeps that side's changes")
    func resolutions() throws {
        for fixture in try GitMergeFixture.all() {
            let merge = TextMerge(base: fixture.base, ours: fixture.ours, theirs: fixture.theirs)
            for resolution in [ConflictResolution.ours, .theirs, .union] {
                #expect(!merge.text(resolving: resolution).contains("<<<<<<< ours"), "\(fixture.name), \(resolution)")
            }
            if !merge.hasConflicts {
                #expect(merge.text(resolving: .ours) == merge.text)
            }
        }
    }

    @Test("A clean merge takes both sides' changes")
    func cleanMerge() {
        let merge = TextMerge(base: "a\nb\nc\nd\ne\n", ours: "A\nb\nc\nd\ne\n", theirs: "a\nb\nc\nd\nE\n")
        #expect(!merge.hasConflicts)
        #expect(merge.text == "A\nb\nc\nd\nE\n")
        #expect(merge.regions == [.ours(0..<4), .theirs(4..<5)])
    }

    @Test("Overlapping changes conflict")
    func conflict() throws {
        let merge = TextMerge(base: "a\nb\nc\n", ours: "a\nB1\nc\n", theirs: "a\nB2\nc\n")
        let conflict = try #require(merge.conflicts.first)
        #expect(merge.conflicts.count == 1)
        #expect(conflict == MergeConflict(base: 1..<2, ours: 1..<2, theirs: 1..<2))
        #expect(merge.text == "a\n<<<<<<< ours\nB1\n=======\nB2\n>>>>>>> theirs\nc\n")
        #expect(merge.text(resolving: .theirs) == "a\nB2\nc\n")
        #expect(merge.text { _ in .ours } == "a\nB1\nc\n")
        let diff3 = TextMerge(base: "a\nb\nc\n", ours: "a\nB1\nc\n", theirs: "a\nB2\nc\n", options: MergeOptions(style: .diff3, markerSize: 3, oursLabel: nil, baseLabel: "o", theirsLabel: "t"))
        #expect(diff3.text == "a\n<<<\nB1\n||| o\nb\n===\nB2\n>>> t\nc\n")
    }

    @Test("Identical changes don't conflict")
    func identicalChanges() {
        let merge = TextMerge(base: "a\nb\nc\n", ours: "a\nB\nc\n", theirs: "a\nB\nc\n")
        #expect(!merge.hasConflicts)
        #expect(merge.text == "a\nB\nc\n")
    }

    @Test("When only one side changed, the result is that side")
    func oneSide() {
        #expect(TextMerge(base: "a\n", ours: "a\n", theirs: "b").text == "b")
        #expect(TextMerge(base: "a\n", ours: "b\r\n", theirs: "a\n").text == "b\r\n")
        #expect(TextMerge(base: "", ours: "", theirs: "").regions.isEmpty)
    }

    @Test("Merging identical sides changes nothing")
    func identicalSides() {
        var generator = SplitMix64(state: 7)
        let vocabulary = ["{\n", "}\n", "\n", "a\n", "b\n", "x = 1\r\n"]
        for _ in 0..<100 {
            let base = (0..<Int.random(in: 0...30, using: &generator)).map { _ in vocabulary.randomElement(using: &generator)! }.joined()
            let side = (0..<Int.random(in: 0...30, using: &generator)).map { _ in vocabulary.randomElement(using: &generator)! }.joined()
            let merge = TextMerge(base: base, ours: side, theirs: side)
            #expect(!merge.hasConflicts)
            #expect(merge.text == side)
        }
    }

    @Test("Markers end in CRLF in CRLF files")
    func carriageReturns() {
        let merge = TextMerge(base: "a\r\nb\r\n", ours: "a\r\nours\r\n", theirs: "a\r\ntheirs\r\n")
        #expect(merge.text == "a\r\n<<<<<<< ours\r\nours\r\n=======\r\ntheirs\r\n>>>>>>> theirs\r\n")
    }

    @Test("A marker size below 1 counts as 7")
    func markerSize() {
        #expect(MergeOptions(markerSize: 0).markerSize == 7)
    }
}
