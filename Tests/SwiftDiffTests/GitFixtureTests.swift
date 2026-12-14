// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

/// Compares the diffs with Git's output for the same files.
///
/// `Tools/generate-fixtures.py` writes Git's `-U0` output for every fixture;
/// these tests read its hunk headers. Histogram diffs must mark exactly the
/// lines Git marks. Myers diffs must change as many lines as
/// `git diff --minimal`: both are minimal, but ties may be broken
/// differently.
@Suite("Git fixtures")
struct GitFixtureTests {
    struct Fixture {
        var name: String
        var old: String
        var new: String
        var histogram: (old: IndexSet, new: IndexSet)
        var minimal: (old: IndexSet, new: IndexSet)
        var indentHeuristic: (old: IndexSet, new: IndexSet)
    }

    static func fixtures() throws -> [Fixture] {
        let root = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { !$0.hasPrefix(".") && $0 != "GIT_VERSION" }
            .sorted()
        return try names.map { name in
            let directory = root.appendingPathComponent(name)
            func read(_ file: String) throws -> String {
                String(decoding: try Data(contentsOf: directory.appendingPathComponent(file)), as: UTF8.self)
            }
            return Fixture(
                name: name,
                old: try read("old"),
                new: try read("new"),
                histogram: changedLines(inGitDiff: try read("histogram.diff")),
                minimal: changedLines(inGitDiff: try read("minimal.diff")),
                indentHeuristic: changedLines(inGitDiff: try read("indent-heuristic.diff"))
            )
        }
    }

    /// The zero-based changed lines named by the hunk headers of `-U0` output.
    static func changedLines(inGitDiff diff: String) -> (old: IndexSet, new: IndexSet) {
        var old = IndexSet()
        var new = IndexSet()
        for line in diff.split(separator: "\n") where line.hasPrefix("@@ -") {
            let fields = line.split(separator: " ")
            old.formUnion(range(String(fields[1].dropFirst())))
            new.formUnion(range(String(fields[2].dropFirst())))
        }
        return (old, new)
    }

    /// `start,count` or `start`, one-based, to a zero-based range.
    static func range(_ field: String) -> IndexSet {
        let parts = field.split(separator: ",").map { Int($0)! }
        let count = parts.count > 1 ? parts[1] : 1
        guard count > 0 else { return IndexSet() }
        return IndexSet(integersIn: (parts[0] - 1)..<(parts[0] - 1 + count))
    }

    @Test("There are fixtures")
    func fixturesExist() throws {
        #expect(try Self.fixtures().count >= 30)
    }

    @Test("Histogram diffs mark the lines Git marks")
    func histogramMatchesGit() throws {
        for fixture in try Self.fixtures() {
            let diff = TextDiff(old: fixture.old, new: fixture.new, options: DiffOptions(algorithm: .histogram, contextLines: 0, indentHeuristic: false))
            #expect(diff.changedOldLines == fixture.histogram.old, "\(fixture.name): deleted lines")
            #expect(diff.changedNewLines == fixture.histogram.new, "\(fixture.name): inserted lines")
        }
    }

    @Test("With the indentation heuristic, diffs mark the lines plain git diff marks")
    func indentHeuristicMatchesGit() throws {
        var differences = 0
        for fixture in try Self.fixtures() {
            let diff = TextDiff(old: fixture.old, new: fixture.new)
            #expect(diff.changedOldLines == fixture.indentHeuristic.old, "\(fixture.name): deleted lines")
            #expect(diff.changedNewLines == fixture.indentHeuristic.new, "\(fixture.name): inserted lines")
            if fixture.indentHeuristic.old != fixture.histogram.old || fixture.indentHeuristic.new != fixture.histogram.new {
                differences += 1
            }
        }
        // Some fixtures must show the heuristic at work.
        #expect(differences >= 2)
    }

    @Test("Myers diffs are as small as git diff --minimal")
    func myersIsMinimal() throws {
        for fixture in try Self.fixtures() {
            let diff = TextDiff(old: fixture.old, new: fixture.new, options: DiffOptions(algorithm: .myers))
            #expect(diff.changedOldLines.count == fixture.minimal.old.count, "\(fixture.name): deleted lines")
            #expect(diff.changedNewLines.count == fixture.minimal.new.count, "\(fixture.name): inserted lines")
        }
    }

    @Test("Every fixture diff rebuilds the new text")
    func fixturesRoundTrip() throws {
        for fixture in try Self.fixtures() {
            for algorithm in DiffAlgorithm.allCases {
                let diff = TextDiff(old: fixture.old, new: fixture.new, options: DiffOptions(algorithm: algorithm))
                #expect(rebuildNew(from: diff) == fixture.new, "\(fixture.name), \(algorithm)")
            }
        }
    }
}
