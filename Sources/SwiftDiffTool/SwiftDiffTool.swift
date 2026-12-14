// SPDX-License-Identifier: Apache-2.0
import Foundation
import SwiftDiff
import SwiftDiffHighlight
import SwiftHighlight
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif

/// `swift-diff`: compares files and applies patches.
@main
struct SwiftDiffTool {
    static let version = "0.3.0"

    static let usage = """
        OVERVIEW: Compares text files and applies patches.

        USAGE: swift-diff [<options>] <old> <new>
               swift-diff apply [<options>] [<patch>]
               swift-diff merge [<options>] <ours> <base> <theirs>

        Compare two files and print a unified diff. Exits with 0 when the
        files are equal, 1 when they differ and 2 on errors. Use - to read a
        file from standard input.

          --histogram             Use the Histogram algorithm (default).
          --myers, --minimal      Use Myers' algorithm for the fewest changed lines.
          -U <n>, --unified <n>   Show <n> lines of context (default 3).
          --no-function-names     Leave function names out of hunk headers.
          --no-indent-heuristic   Don't place ambiguous changes by indentation.
          -w, --ignore-all-space  Ignore all white space.
          -b, --ignore-space-change
                                  Ignore changes in the amount of white space.
          --ignore-space-at-eol   Ignore white space at line ends.
          --ignore-cr-at-eol      Ignore carriage returns at line ends.
          --html                  Print an HTML page with syntax highlighting.
          --side-by-side          With --html, show old and new side by side.
          --language <name>       With --html, the language (default: from the
                                  file extension).

        apply: apply a patch from <patch> or standard input to the files it
        names. Nothing changes unless every hunk of every file applies.

          -p <n>                  Strip <n> leading path components (default 1).
          --directory <dir>       Apply in <dir> (default: current directory).
          --fuzz <n>              Let hunks ignore <n> context lines at each end (default 0).
          --check                 Only check that the patch applies.
          --ignore-whitespace     Match lines that differ in the amount of white space.

        merge: merge the changes from <base> to <theirs> into <ours>, like
        git merge-file. Writes the result to <ours>, with conflict markers
        where both sides changed the same lines. Exits with the number of
        conflicts (at most 127), or 255 on errors.

          -p, --stdout            Print the result instead of writing <ours>.
          --diff3                 Show the base lines in conflicts.
          --zdiff3                Like --diff3, without lines both sides share.
          --ours, --theirs        Resolve conflicts with one side.
          --union                 Resolve conflicts with both sides, ours first.
          -L <label>              Label ours, then base, then theirs (default: the paths).
          --marker-size <n>       Conflict marker length (default 7).
          --histogram, --myers    The algorithm, as for comparing.

          -h, --help              Show this help.
          --version               Show the version.

        """

    static func main() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        do {
            if arguments.first == "apply" {
                arguments.removeFirst()
                exit(try apply(arguments))
            }
            if arguments.first == "merge" {
                arguments.removeFirst()
                do {
                    exit(try merge(arguments))
                } catch var error as ToolError {
                    // Statuses up to 127 count conflicts.
                    error.status = 255
                    throw error
                }
            }
            exit(try compare(arguments))
        } catch let error as ToolError {
            printError("swift-diff: \(error.message)")
            exit(error.status)
        } catch {
            printError("swift-diff: \(error)")
            exit(2)
        }
    }

    // MARK: Compare

    static func compare(_ arguments: [String]) throws -> Int32 {
        var options = DiffOptions()
        var includesFunctionNames = true
        var html = false
        var layout = DiffLayout.unified
        var language: String?
        var paths: [String] = []
        var reader = ArgumentReader(arguments)
        while let argument = reader.next() {
            if reader.isAfterSeparator {
                paths.append(argument)
                continue
            }
            switch argument {
            case "-h", "--help":
                print(usage, terminator: "")
                return 0
            case "--version":
                print("swift-diff \(version)")
                return 0
            case "--histogram":
                options.algorithm = .histogram
            case "--myers", "--minimal":
                options.algorithm = .myers
            case "--no-function-names":
                includesFunctionNames = false
            case "--indent-heuristic":
                options.indentHeuristic = true
            case "--no-indent-heuristic":
                options.indentHeuristic = false
            case "-w", "--ignore-all-space":
                options.ignoredWhitespace = .all
            case "-b", "--ignore-space-change":
                options.ignoredWhitespace = .changes
            case "--ignore-space-at-eol":
                options.ignoredWhitespace = .atEndOfLine
            case "--ignore-cr-at-eol":
                options.ignoredWhitespace = .carriageReturnAtEndOfLine
            case "-U", "--unified":
                options.contextLines = try reader.number(for: argument)
            case "--html":
                html = true
            case "--side-by-side":
                layout = .sideBySide
            case "--language":
                language = try reader.value(for: argument)
            default:
                if let value = reader.attachedValue(argument, short: "-U", long: "--unified") {
                    options.contextLines = try ArgumentReader.number(value, for: "-U")
                } else if let value = reader.attachedValue(argument, short: nil, long: "--language") {
                    language = value
                } else if argument.hasPrefix("-") && argument != "-" {
                    throw ToolError.usage("unknown option \(argument)")
                } else {
                    paths.append(argument)
                }
            }
        }
        guard paths.count == 2 else {
            throw ToolError.usage("expected two files to compare")
        }
        let old = try read(paths[0])
        let new = try read(paths[1])
        let oldName = "a/" + paths[0]
        let newName = "b/" + paths[1]
        if html {
            if old.contains(0) || new.contains(0) {
                throw ToolError.failure("can't show binary files as HTML")
            }
            let diff = TextDiff(old: try text(old, path: paths[0]), new: try text(new, path: paths[1]), options: options)
            let name = language ?? languageName(for: paths[1]) ?? languageName(for: paths[0])
            let highlighted = HighlightedDiff(diff: diff, language: name)
            let title = paths[0] == paths[1] ? paths[0] : "\(paths[0]) → \(paths[1])"
            write(try HTMLDiffRenderer().document(highlighted, layout: layout, title: title))
            return diff.isEmpty ? 0 : 1
        }
        if old == new { return 0 }
        if old.contains(0) || new.contains(0) {
            print("Binary files \(oldName) and \(newName) differ")
            return 1
        }
        let diff = TextDiff(old: try text(old, path: paths[0]), new: try text(new, path: paths[1]), options: options)
        if diff.isEmpty { return 0 }
        write(diff.unifiedDiff(oldName: oldName, newName: newName, includesFunctionNames: includesFunctionNames))
        return 1
    }

    /// The highlighter's language for a file's extension, if it knows one.
    static func languageName(for path: String) -> String? {
        let fileExtension = URL(fileURLWithPath: path).pathExtension
        guard !fileExtension.isEmpty else { return nil }
        return Highlighter.shared.canonicalLanguageName(for: fileExtension)
    }

    // MARK: Merge

    static func merge(_ arguments: [String]) throws -> Int32 {
        var options = MergeOptions()
        var resolution = ConflictResolution.markers
        var printsResult = false
        var labels: [String] = []
        var paths: [String] = []
        var reader = ArgumentReader(arguments)
        while let argument = reader.next() {
            if reader.isAfterSeparator {
                paths.append(argument)
                continue
            }
            switch argument {
            case "-h", "--help":
                print(usage, terminator: "")
                return 0
            case "-p", "--stdout":
                printsResult = true
            case "-q", "--quiet":
                break
            case "--diff3":
                options.style = .diff3
            case "--zdiff3":
                options.style = .zealousDiff3
            case "--ours":
                resolution = .ours
            case "--theirs":
                resolution = .theirs
            case "--union":
                resolution = .union
            case "--histogram":
                options.algorithm = .histogram
            case "--myers", "--minimal":
                options.algorithm = .myers
            case "-L":
                labels.append(try reader.value(for: argument))
            case "--marker-size":
                options.markerSize = try reader.number(for: argument)
            default:
                if let value = reader.attachedValue(argument, short: nil, long: "--marker-size") {
                    options.markerSize = try ArgumentReader.number(value, for: "--marker-size")
                } else if argument.hasPrefix("-") && argument != "-" {
                    throw ToolError.usage("unknown option \(argument)")
                } else {
                    paths.append(argument)
                }
            }
        }
        guard paths.count == 3 else {
            throw ToolError.usage("expected the files ours, base and theirs")
        }
        guard labels.count <= 3 else {
            throw ToolError.usage("expected at most three labels")
        }
        options.oursLabel = labels.count > 0 ? labels[0] : paths[0]
        options.baseLabel = labels.count > 1 ? labels[1] : paths[1]
        options.theirsLabel = labels.count > 2 ? labels[2] : paths[2]
        let data = try paths.map(read)
        if data.contains(where: { $0.contains(0) }) {
            throw ToolError.failure("can't merge binary files")
        }
        let texts = try zip(data, paths).map { try text($0, path: $1) }
        let merge = TextMerge(base: texts[1], ours: texts[0], theirs: texts[2], options: options)
        let result = merge.text(resolving: resolution)
        if printsResult || paths[0] == "-" {
            write(result)
        } else {
            try save(result, to: paths[0])
        }
        return resolution == .markers ? Int32(min(merge.conflicts.count, 127)) : 0
    }

    // MARK: Apply

    static func apply(_ arguments: [String]) throws -> Int32 {
        var options = PatchOptions()
        var strip = 1
        var directory = "."
        var checkOnly = false
        var patchPath = "-"
        var reader = ArgumentReader(arguments)
        var hasPatchPath = false
        while let argument = reader.next() {
            if reader.isAfterSeparator {
                guard !hasPatchPath else { throw ToolError.usage("expected one patch") }
                patchPath = argument
                hasPatchPath = true
                continue
            }
            switch argument {
            case "-h", "--help":
                print(usage, terminator: "")
                return 0
            case "-p":
                strip = try reader.number(for: argument)
            case "--directory":
                directory = try reader.value(for: argument)
            case "--fuzz":
                options.fuzz = try reader.number(for: argument)
            case "--check":
                checkOnly = true
            case "--ignore-whitespace", "--ignore-space-change":
                options.ignoredWhitespace = .changes
            default:
                if let value = reader.attachedValue(argument, short: "-p", long: nil) {
                    strip = try ArgumentReader.number(value, for: "-p")
                } else if let value = reader.attachedValue(argument, short: nil, long: "--directory") {
                    directory = value
                } else if let value = reader.attachedValue(argument, short: nil, long: "--fuzz") {
                    options.fuzz = try ArgumentReader.number(value, for: "--fuzz")
                } else if argument.hasPrefix("-") && argument != "-" {
                    throw ToolError.usage("unknown option \(argument)")
                } else if hasPatchPath {
                    throw ToolError.usage("expected one patch")
                } else {
                    patchPath = argument
                    hasPatchPath = true
                }
            }
        }

        let patch = try Patch(parsing: text(read(patchPath), path: patchPath))
        guard !patch.files.isEmpty else {
            throw ToolError.failure("no patch found in \(patchPath == "-" ? "standard input" : patchPath)")
        }

        // Apply everything in memory first, so a failing hunk changes
        // nothing.
        struct Change {
            var path: String
            var contents: String?
            var removes: String?
        }
        var changes: [Change] = []
        let fileManager = FileManager.default
        for file in patch.files {
            let oldPath = try file.oldName.map { try path($0, strip: strip, in: directory) }
            let newPath = try file.newName.map { try path($0, strip: strip, in: directory) }
            guard let displayPath = newPath ?? oldPath else { continue }
            if file.isBinary {
                throw ToolError.failure("\(displayPath): binary patches aren't supported")
            }
            let oldText: String
            if let oldPath {
                guard let data = fileManager.contents(atPath: oldPath) else {
                    throw ToolError.failure("\(oldPath): no such file")
                }
                oldText = try text(data, path: oldPath)
            } else {
                if fileManager.fileExists(atPath: displayPath) {
                    throw ToolError.failure("\(displayPath): already exists")
                }
                oldText = ""
            }
            let result: PatchResult
            do {
                result = try file.apply(to: oldText, options: options)
            } catch let error as PatchError {
                throw ToolError.failure("\(displayPath): \(error)")
            }
            for (index, placement) in result.placements.enumerated() where placement.offset != 0 || placement.fuzz != 0 {
                var note = "\(displayPath): hunk \(index + 1) applied"
                if placement.offset != 0 { note += " at offset \(placement.offset)" }
                if placement.fuzz != 0 { note += " with fuzz \(placement.fuzz)" }
                printError(note)
            }
            let isCopy = file.headerLines.contains { $0.hasPrefix("copy from ") }
            if let newPath {
                let removes = oldPath != newPath && !isCopy ? oldPath : nil
                changes.append(Change(path: newPath, contents: result.text, removes: removes))
            } else if let oldPath {
                guard result.text.isEmpty else {
                    throw ToolError.failure("\(oldPath): the file isn't empty after deleting its lines")
                }
                changes.append(Change(path: oldPath, contents: nil, removes: oldPath))
            }
        }
        guard !checkOnly else {
            print("The patch applies to \(changes.count) \(changes.count == 1 ? "file" : "files").")
            return 0
        }
        for change in changes {
            if let contents = change.contents {
                try save(contents, to: change.path)
                print("patched \(change.path)")
            }
            if let removed = change.removes {
                try fileManager.removeItem(atPath: removed)
                if change.contents == nil { print("deleted \(removed)") }
            }
        }
        return 0
    }

    /// A patch name without its first `strip` components, in `directory`.
    static func path(_ name: String, strip: Int, in directory: String) throws -> String {
        let components = name.split(separator: "/", omittingEmptySubsequences: true)
        guard components.count > strip else {
            throw ToolError.failure("\(name): can't strip \(strip) path components")
        }
        let relative = components.dropFirst(strip).joined(separator: "/")
        guard !components.dropFirst(strip).contains("..") else {
            throw ToolError.failure("\(name): the path leaves the directory")
        }
        return directory == "." ? relative : directory + "/" + relative
    }

    // MARK: Files

    static func read(_ path: String) throws -> Data {
        if path == "-" {
            return FileHandle.standardInput.readDataToEndOfFile()
        }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue {
            throw ToolError.failure("\(path): comparing directories isn't supported yet")
        }
        guard let data = FileManager.default.contents(atPath: path) else {
            throw ToolError.failure("\(path): no such file")
        }
        return data
    }

    static func text(_ data: Data, path: String) throws -> String {
        guard let text = String(data: data, encoding: .utf8) else {
            throw ToolError.failure("\(path): not UTF-8 text")
        }
        return text
    }

    /// Writes a file, keeping an existing file's permissions.
    static func save(_ text: String, to path: String) throws {
        let data = Data(text.utf8)
        if let handle = FileHandle(forWritingAtPath: path) {
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: data)
            try handle.close()
            return
        }
        let directory = URL(fileURLWithPath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: path, contents: data) else {
            throw ToolError.failure("\(path): can't write the file")
        }
    }

    static func write(_ text: String) {
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    static func printError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}

/// An error with its exit status: 2 for usage errors, 1 otherwise.
struct ToolError: Error {
    var message: String
    var status: Int32

    static func usage(_ message: String) -> ToolError {
        ToolError(message: message + "\nRun swift-diff --help for usage.", status: 2)
    }

    static func failure(_ message: String) -> ToolError {
        ToolError(message: message, status: 1)
    }
}

/// Reads command-line arguments one by one.
struct ArgumentReader {
    private var arguments: [String]
    private var index = 0
    private(set) var isAfterSeparator = false

    init(_ arguments: [String]) {
        self.arguments = arguments
    }

    /// The next argument; skips a `--` that ends the options.
    mutating func next() -> String? {
        guard index < arguments.count else { return nil }
        if arguments[index] == "--" && !isAfterSeparator {
            isAfterSeparator = true
            index += 1
            return next()
        }
        index += 1
        return arguments[index - 1]
    }

    mutating func value(for option: String) throws -> String {
        guard index < arguments.count else { throw ToolError.usage("\(option) needs a value") }
        index += 1
        return arguments[index - 1]
    }

    mutating func number(for option: String) throws -> Int {
        try Self.number(value(for: option), for: option)
    }

    static func number(_ value: String, for option: String) throws -> Int {
        guard let number = Int(value), number >= 0 else {
            throw ToolError.usage("\(option) needs a number, not \(value)")
        }
        return number
    }

    /// The value of `-U5` or `--unified=5`.
    func attachedValue(_ argument: String, short: String?, long: String?) -> String? {
        if let short, argument.hasPrefix(short), argument.count > short.count, !argument.hasPrefix("--") {
            return String(argument.dropFirst(short.count))
        }
        if let long, argument.hasPrefix(long + "=") {
            return String(argument.dropFirst(long.count + 1))
        }
        return nil
    }
}
