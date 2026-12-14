// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

@Suite("Ignored white space")
struct WhitespaceTests {
    static let files: [IgnoredWhitespace: String] = [
        .all: "ignore-all-space.diff",
        .changes: "ignore-space-change.diff",
        .atEndOfLine: "ignore-space-at-eol.diff",
        .carriageReturnAtEndOfLine: "ignore-cr-at-eol.diff",
    ]

    struct Fixture {
        var name: String
        var old: String
        var new: String
        var gitOutput: [IgnoredWhitespace: String]
    }

    static func fixtures() throws -> [Fixture] {
        let root = try #require(Bundle.module.url(forResource: "WhitespaceFixtures", withExtension: nil))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { !$0.hasPrefix(".") }
            .sorted()
        return try names.map { name in
            let directory = root.appendingPathComponent(name)
            func read(_ file: String) throws -> String {
                String(decoding: try Data(contentsOf: directory.appendingPathComponent(file)), as: UTF8.self)
            }
            var output: [IgnoredWhitespace: String] = [:]
            for (whitespace, file) in files {
                output[whitespace] = try read(file)
            }
            return Fixture(name: name, old: try read("old"), new: try read("new"), gitOutput: output)
        }
    }

    @Test("Diffs that ignore white space match Git's")
    func matchesGit() throws {
        let fixtures = try Self.fixtures()
        #expect(fixtures.count >= 15)
        for fixture in fixtures {
            for (whitespace, output) in fixture.gitOutput {
                let diff = TextDiff(old: fixture.old, new: fixture.new, options: DiffOptions(ignoredWhitespace: whitespace))
                #expect(diff.unifiedDiff(oldName: "a/old", newName: "b/new") == GitPatchFixture.body(output), "\(fixture.name), \(whitespace)")
            }
        }
    }

    @Test("Each option ignores what the weaker ones ignore")
    func strength() {
        let pairs = [
            ("a\r\n", "a\n"),
            ("a  \n", "a\n"),
            ("a  b\n", "a b\n"),
            (" a\n", "a\n"),
            ("a\n", "a"),
        ]
        let expected: [IgnoredWhitespace: [Bool]] = [
            .none: [false, false, false, false, false],
            .carriageReturnAtEndOfLine: [true, false, false, false, true],
            .atEndOfLine: [true, true, false, false, true],
            .changes: [true, true, true, false, true],
            .all: [true, true, true, true, true],
        ]
        for (whitespace, equal) in expected {
            for ((old, new), isEqual) in zip(pairs, equal) {
                let diff = TextDiff(old: old, new: new, options: DiffOptions(ignoredWhitespace: whitespace))
                #expect(diff.isEmpty == isEqual, "\(whitespace): \(old.debugDescription) and \(new.debugDescription)")
            }
        }
    }

    @Test("Patches made with ignored white space apply with ignored white space")
    func applying() throws {
        for fixture in try Self.fixtures() {
            let diff = TextDiff(old: fixture.old, new: fixture.new, options: DiffOptions(ignoredWhitespace: .changes))
            guard let file = try Patch(parsing: diff.unifiedDiff(oldName: "a/old", newName: "b/new")).files.first else { continue }
            let result = try file.apply(to: fixture.old, options: PatchOptions(ignoredWhitespace: .changes))
            // The result has the new text's changed lines and the old text's
            // unchanged ones, so it equals the new text up to ignored white
            // space.
            #expect(TextDiff(old: result.text, new: fixture.new, options: DiffOptions(ignoredWhitespace: .changes)).isEmpty, "\(fixture.name)")
        }
    }

    @Test("Applying keeps the text's own context lines")
    func keepsContext() throws {
        let patch = try Patch(parsing: "--- a/x\n+++ b/x\n@@ -1,3 +1,3 @@\n a\n-b\n+B\n c\n").files[0]
        #expect(throws: PatchError.hunkDoesNotApply(hunk: 0)) { try patch.apply(to: "a  \nb\nc\t\n") }
        let result = try patch.apply(to: "a  \nb\nc\t\n", options: PatchOptions(ignoredWhitespace: .atEndOfLine))
        #expect(result.text == "a  \nB\nc\t\n")
    }
}
