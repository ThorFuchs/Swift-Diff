// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import SwiftDiff

/// The fixture texts with Git's whole output for them.
struct GitPatchFixture {
    var name: String
    var old: String
    var new: String
    /// `git diff -U0` and `-U3` output, keyed by context lines.
    var gitOutput: [Int: String]

    static func all() throws -> [GitPatchFixture] {
        let root = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { !$0.hasPrefix(".") && $0 != "GIT_VERSION" }
            .sorted()
        return try names.map { name in
            let directory = root.appendingPathComponent(name)
            func read(_ file: String) throws -> String {
                String(decoding: try Data(contentsOf: directory.appendingPathComponent(file)), as: UTF8.self)
            }
            return GitPatchFixture(
                name: name,
                old: try read("old"),
                new: try read("new"),
                gitOutput: [0: try read("histogram.diff"), 3: try read("unified.diff")]
            )
        }
    }

    /// Git's output from the `---` line on, without `diff --git` and
    /// `index`.
    static func body(_ output: String) -> String {
        guard let start = output.range(of: "\n--- ") else { return "" }
        return String(output[output.index(after: start.lowerBound)...])
    }
}

@Suite("Unified diffs")
struct UnifiedDiffTests {
    @Test("Unified diffs match Git's output")
    func matchesGit() throws {
        for fixture in try GitPatchFixture.all() {
            for (context, output) in fixture.gitOutput {
                let diff = TextDiff(old: fixture.old, new: fixture.new, options: DiffOptions(contextLines: context, indentHeuristic: false))
                #expect(
                    diff.unifiedDiff(oldName: "a/old", newName: "b/new") == GitPatchFixture.body(output),
                    "\(fixture.name), -U\(context)"
                )
            }
        }
    }

    @Test("A small diff")
    func smallDiff() {
        let diff = TextDiff(old: "a\nb\n", new: "a\nc\n")
        #expect(diff.unifiedDiff(oldName: "a/notes.txt", newName: "b/notes.txt") == """
            --- a/notes.txt
            +++ b/notes.txt
            @@ -1,2 +1,2 @@
             a
            -b
            +c

            """)
    }

    @Test("Equal texts give an empty diff")
    func equalTexts() {
        #expect(TextDiff(old: "a\n", new: "a\n").unifiedDiff(oldName: "a/x", newName: "b/x").isEmpty)
    }

    @Test("Created and deleted files name /dev/null")
    func devNull() {
        #expect(TextDiff(old: "", new: "a\n").unifiedDiff(oldName: nil, newName: "b/x") == """
            --- /dev/null
            +++ b/x
            @@ -0,0 +1 @@
            +a

            """)
        #expect(TextDiff(old: "a\nb\n", new: "").unifiedDiff(oldName: "a/x", newName: nil) == """
            --- a/x
            +++ /dev/null
            @@ -1,2 +0,0 @@
            -a
            -b

            """)
    }

    @Test("A missing final newline is marked")
    func missingNewline() {
        let text = TextDiff(old: "a", new: "b\n").unifiedDiff(oldName: "a/x", newName: "b/x")
        #expect(text == "--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n\\ No newline at end of file\n+b\n")
    }

    @Test("CRLF lines keep their carriage returns")
    func carriageReturns() throws {
        let old = "a\r\nb\r\n"
        let new = "a\r\nc\r\n"
        let text = TextDiff(old: old, new: new).unifiedDiff(oldName: "a/x", newName: "b/x")
        #expect(text.hasSuffix(" a\r\n-b\r\n+c\r\n"))
        #expect(try Patch(parsing: text).files[0].apply(to: old).text == new)
    }

    @Test("Hunk headers name the enclosing function")
    func functionNames() {
        let old = (["struct Store {\n", "    func load() {\n"] + (1...10).map { "        step\($0)()\n" } + ["    }\n", "}\n"]).joined()
        let new = old.replacingOccurrences(of: "step8()", with: "stepEight()")
        let diff = TextDiff(old: old, new: new)
        #expect(diff.unifiedDiff(oldName: "a/x", newName: "b/x").contains("@@ -7,7 +7,7 @@ struct Store {\n"))
        #expect(!diff.unifiedDiff(oldName: "a/x", newName: "b/x", includesFunctionNames: false).contains("struct"))
    }

    @Test("Function names stop after 80 bytes without splitting a character")
    func longFunctionNames() {
        let function = "a" + String(repeating: "é", count: 50)
        let old = function + "\n1\n2\n3\n4\n"
        let new = function + "\n1\n2\n3\nfour\n"
        let text = TextDiff(old: old, new: new, options: DiffOptions(contextLines: 1)).unifiedDiff(oldName: "a/x", newName: "b/x")
        #expect(text.contains("@@ -4,2 +4,2 @@ a" + String(repeating: "é", count: 39) + "\n"))
    }

    @Test("Names with spaces end in a tab, unusual names are quoted")
    func names() {
        let hunk = PatchHunk(oldLines: 0..<1, newLines: 0..<1, lines: [
            PatchLine(kind: .deleted, content: "a"),
            PatchLine(kind: .inserted, content: "b"),
        ])
        let spaced = FilePatch(oldName: "a/with space", newName: "b/with space", hunks: [hunk])
        #expect(spaced.text.hasPrefix("--- a/with space\t\n+++ b/with space\t\n"))
        let quoted = FilePatch(oldName: "a/quo\"te", newName: "b/tab\there", hunks: [hunk])
        #expect(quoted.text.hasPrefix("--- \"a/quo\\\"te\"\n+++ \"b/tab\\there\"\n"))
        let parsed = try? Patch(parsing: quoted.text)
        #expect(parsed?.files.first?.oldName == "a/quo\"te")
        #expect(parsed?.files.first?.newName == "b/tab\there")
    }
}

@Suite("Reading patches")
struct PatchParsingTests {
    @Test("Git's output reads back and writes unchanged")
    func gitRoundTrip() throws {
        for fixture in try GitPatchFixture.all() {
            for (context, output) in fixture.gitOutput {
                let patch = try Patch(parsing: output)
                #expect(patch.text == output, "\(fixture.name), -U\(context)")
                if output.isEmpty {
                    #expect(patch.files.isEmpty)
                    continue
                }
                #expect(patch.files.count == 1)
                #expect(patch.files.first?.oldName == "a/old")
                #expect(patch.files.first?.newName == "b/new")
                #expect(patch.files.first?.headerLines.first == "diff --git a/old b/new")
            }
        }
    }

    @Test("Hunk headers")
    func hunkHeaders() throws {
        let patch = try Patch(parsing: "--- a/x\n+++ b/x\n@@ -0,0 +1,2 @@ func f()\n+a\n+b\n@@ -5 +7,0 @@\n-c\n")
        let hunks = try #require(patch.files.first?.hunks)
        #expect(hunks.count == 2)
        #expect(hunks[0].oldLines == 0..<0)
        #expect(hunks[0].newLines == 0..<2)
        #expect(hunks[0].section == "func f()")
        #expect(hunks[1].oldLines == 4..<5)
        #expect(hunks[1].newLines == 7..<7)
        #expect(hunks[1].header == "@@ -5 +7,0 @@")
    }

    @Test("Several files, timestamps and a commit message")
    func severalFiles() throws {
        let text = """
            From 1234 Mon Sep 17 00:00:00 2001
            Subject: [PATCH] Change things

            ---
             x | 2 +-

            --- x.orig\t2026-12-01 10:00:00.000000000 +0100
            +++ x\t2026-12-02 10:00:00.000000000 +0100
            @@ -1 +1 @@
            -a
            +b
            --- y
            +++ y
            @@ -1,2 +1,2 @@
             keep
            -c
            +d
            --
            2.43.0

            """
        let patch = try Patch(parsing: text)
        #expect(patch.files.map(\.oldName) == ["x.orig", "y"])
        #expect(patch.files.map(\.newName) == ["x", "y"])
        #expect(try patch.files[1].apply(to: "keep\nc\n").text == "keep\nd\n")
    }

    @Test("Renames, new files and binary files from Git")
    func gitHeaders() throws {
        let text = """
            diff --git a/old name.txt b/new name.txt
            similarity index 100%
            rename from old name.txt
            rename to new name.txt
            diff --git a/empty b/empty
            new file mode 100644
            index 0000000..e69de29
            diff --git a/gone b/gone
            deleted file mode 100644
            index e69de29..0000000
            diff --git a/image.png b/image.png
            index 1111111..2222222 100644
            Binary files a/image.png and b/image.png differ
            diff --git "a/tab\\there.txt" "b/tab\\there.txt"
            index 1111111..2222222 100644
            --- "a/tab\\there.txt"
            +++ "b/tab\\there.txt"
            @@ -1 +1 @@
            -a
            +b

            """
        let patch = try Patch(parsing: text)
        #expect(patch.text == text)
        #expect(patch.files.count == 5)
        #expect(patch.files[0].oldName == "a/old name.txt")
        #expect(patch.files[0].newName == "b/new name.txt")
        #expect(patch.files[0].hunks.isEmpty)
        #expect(patch.files[1].isCreation)
        #expect(patch.files[1].newName == "b/empty")
        #expect(patch.files[2].isDeletion)
        #expect(patch.files[2].oldName == "a/gone")
        #expect(patch.files[3].isBinary)
        #expect(patch.files[4].oldName == "a/tab\there.txt")
        #expect(patch.files[4].newName == "b/tab\there.txt")
        // Git writes non-ASCII names as octal escapes by default.
        let octal = try Patch(parsing: "--- \"a/\\303\\244.txt\"\n+++ \"b/\\303\\244.txt\"\n@@ -1 +1 @@\n-a\n+b\n")
        #expect(octal.files.first?.oldName == "a/ä.txt")
        #expect(throws: PatchError.binaryPatch) { try patch.files[3].apply(to: "") }
    }

    @Test("A missing final newline")
    func noNewline() throws {
        let patch = try Patch(parsing: "--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n\\ No newline at end of file\n+a\n")
        let lines = try #require(patch.files.first?.hunks.first?.lines)
        #expect(lines.map(\.endsWithLineFeed) == [false, true])
        #expect(try patch.files[0].apply(to: "a").text == "a\n")
    }

    @Test("Empty context lines without their space")
    func strippedContext() throws {
        let patch = try Patch(parsing: "--- a/x\n+++ b/x\n@@ -1,3 +1,3 @@\n a\n\n-b\n+c\n")
        #expect(try patch.files[0].apply(to: "a\n\nb\n").text == "a\n\nc\n")
    }

    @Test("Malformed and cut-off hunks")
    func malformed() {
        #expect(throws: PatchError.malformedHunk(line: 3)) {
            try Patch(parsing: "--- a/x\n+++ b/x\n@@ -1,2 +1,2 @@\n a\n")
        }
        #expect(throws: PatchError.malformedHunk(line: 3)) {
            try Patch(parsing: "--- a/x\n+++ b/x\n@@ -x +1 @@\n-a\n")
        }
        #expect(throws: PatchError.malformedHunk(line: 5)) {
            try Patch(parsing: "--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n*b\n")
        }
    }
}

@Suite("Applying patches")
struct PatchApplicationTests {
    static let lines = (1...20).map { "line \($0)\n" }
    static let old = lines.joined()
    static let new = old.replacingOccurrences(of: "line 10\n", with: "ten\n")
    static var patch: FilePatch {
        get throws {
            let text = TextDiff(old: old, new: new).unifiedDiff(oldName: "a/x", newName: "b/x")
            return try #require(try Patch(parsing: text).files.first)
        }
    }

    @Test("Git's patches turn the old fixture texts into the new ones")
    func gitFixtures() throws {
        for fixture in try GitPatchFixture.all() {
            for (context, output) in fixture.gitOutput {
                guard let file = try Patch(parsing: output).files.first else { continue }
                #expect(try file.apply(to: fixture.old).text == fixture.new, "\(fixture.name), -U\(context)")
            }
        }
    }

    @Test("Hunks move when lines were added above them")
    func offset() throws {
        let result = try Self.patch.apply(to: "extra\nextra\n" + Self.old)
        #expect(result.text == "extra\nextra\n" + Self.new)
        #expect(result.placements == [HunkPlacement(offset: 2, fuzz: 0)])
    }

    @Test("Fuzz ignores changed context lines at the ends")
    func fuzz() throws {
        let changed = Self.old.replacingOccurrences(of: "line 7\n", with: "seven\n")
        #expect(throws: PatchError.hunkDoesNotApply(hunk: 0)) { try Self.patch.apply(to: changed) }
        let result = try Self.patch.apply(to: changed, options: PatchOptions(fuzz: 1))
        #expect(result.text == Self.new.replacingOccurrences(of: "line 7\n", with: "seven\n"))
        #expect(result.placements == [HunkPlacement(offset: 0, fuzz: 1)])
        #expect(PatchOptions(fuzz: -1).fuzz == 0)
    }

    @Test("Hunks at the start or end of a file stay there")
    func anchors() throws {
        let start = try #require(try Patch(parsing: TextDiff(old: Self.old, new: "top\n" + Self.old.dropFirst(7))
            .unifiedDiff(oldName: "a/x", newName: "b/x")).files.first)
        #expect(throws: PatchError.hunkDoesNotApply(hunk: 0)) { try start.apply(to: "extra\n" + Self.old) }
        let end = try #require(try Patch(parsing: TextDiff(old: Self.old, new: Self.old + "end\n")
            .unifiedDiff(oldName: "a/x", newName: "b/x")).files.first)
        #expect(throws: PatchError.hunkDoesNotApply(hunk: 0)) { try end.apply(to: Self.old + "extra\n") }
        #expect(try end.apply(to: Self.old).text == Self.old + "end\n")
    }

    @Test("Patches create and delete files")
    func createAndDelete() throws {
        let create = try Patch(parsing: "--- /dev/null\n+++ b/x\n@@ -0,0 +1,2 @@\n+a\n+b\n").files[0]
        #expect(create.isCreation)
        #expect(try create.apply(to: "").text == "a\nb\n")
        let delete = try Patch(parsing: "--- a/x\n+++ /dev/null\n@@ -1,2 +0,0 @@\n-a\n-b\n").files[0]
        #expect(delete.isDeletion)
        #expect(try delete.apply(to: "a\nb\n").text == "")
    }

    @Test("Lines compare by their bytes")
    func exactBytes() throws {
        // "é" as one scalar and as "e" with a combining accent.
        let patch = try Patch(parsing: "--- a/x\n+++ b/x\n@@ -1 +1 @@\n-caf\u{E9}\n+cafe\n").files[0]
        #expect(throws: PatchError.hunkDoesNotApply(hunk: 0)) { try patch.apply(to: "cafe\u{301}\n") }
    }

    @Test("Random diffs written as patches apply to the old text")
    func randomRoundTrips() throws {
        var generator = SplitMix64(state: 1214)
        let vocabulary = ["{\n", "}\n", "\n", "a\n", "b\n", "func f() {\n", "x = 1\r\n", "tail"]
        for _ in 0..<200 {
            let old = (0..<Int.random(in: 0...60, using: &generator)).map { _ in vocabulary.randomElement(using: &generator)! }
            var new = old
            for _ in 0..<Int.random(in: 1...6, using: &generator) {
                if Bool.random(using: &generator), !new.isEmpty {
                    new.remove(at: Int.random(in: 0..<new.count, using: &generator))
                } else {
                    new.insert(vocabulary.randomElement(using: &generator)!, at: Int.random(in: 0...new.count, using: &generator))
                }
            }
            let options = DiffOptions(
                algorithm: Bool.random(using: &generator) ? .histogram : .myers,
                contextLines: Int.random(in: 0...3, using: &generator)
            )
            let diff = TextDiff(old: old.joined(), new: new.joined(), options: options)
            let text = diff.unifiedDiff(oldName: "a/x", newName: "b/x")
            let patch = try Patch(parsing: text)
            #expect(patch.text == text)
            if let file = patch.files.first {
                #expect(try file.apply(to: old.joined()).text == new.joined())
            } else {
                #expect(diff.isEmpty)
            }
        }
    }
}
