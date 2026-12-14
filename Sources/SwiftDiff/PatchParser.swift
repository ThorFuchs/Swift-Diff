// SPDX-License-Identifier: Apache-2.0

/// Why a patch couldn't be read or applied.
public enum PatchError: Error, Sendable, Hashable, CustomStringConvertible {
    /// A hunk's header or lines are malformed, or the patch ends inside a
    /// hunk. `line` is the one-based line number in the patch text.
    case malformedHunk(line: Int)

    /// A hunk's old lines aren't in the text. `hunk` is the zero-based
    /// index in ``FilePatch/hunks``.
    case hunkDoesNotApply(hunk: Int)

    /// The patch changes a binary file, which can't be applied.
    case binaryPatch

    /// A description of the error.
    public var description: String {
        switch self {
        case .malformedHunk(let line): "Malformed hunk at line \(line) of the patch"
        case .hunkDoesNotApply(let hunk): "Hunk \(hunk + 1) doesn't apply"
        case .binaryPatch: "Binary patches can't be applied"
        }
    }
}

extension Patch {
    /// Reads a patch in the unified diff format.
    ///
    /// Reads the output of `git diff`, `git format-patch` and `diff -u`:
    /// Git's extended headers (renames, copies, modes, binary files), `---`
    /// and `+++` lines with or without timestamps, quoted file names, hunks
    /// and `\ No newline at end of file`. Text outside files, such as a
    /// commit message, is skipped.
    ///
    /// - Parameter text: The patch text.
    /// - Throws: ``PatchError/malformedHunk(line:)`` when a hunk is
    ///   malformed or cut off.
    public init(parsing text: String) throws {
        var parser = PatchParser(text)
        self.init(files: try parser.parse())
    }
}

/// Reads patches line by line. Lines split on line feeds only, so the
/// carriage return of a CRLF line stays in the line's content.
struct PatchParser {
    private var lines: [Substring]
    private var index = 0
    private var files: [FilePatch] = []
    private var current: File?

    /// A file patch being read, with what Git's header says about it.
    private struct File {
        var patch = FilePatch(oldName: nil, newName: nil, hunks: [])
        var hasNames = false
        var gitNames: (old: String, new: String)?
        var isCreation = false
        var isDeletion = false
        var renamedFrom: String?
        var renamedTo: String?
    }

    init(_ text: String) {
        // Split the UTF-8 bytes: "\r\n" is one Character, so splitting the
        // string on "\n" would miss CRLF lines.
        lines = text.utf8.split(separator: 0x0A, omittingEmptySubsequences: false).map { Substring($0) }
        if lines.last?.isEmpty == true { lines.removeLast() }
    }

    mutating func parse() throws -> [FilePatch] {
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("diff --git ") {
                finishFile()
                var file = File()
                file.patch.headerLines = [String(line)]
                file.gitNames = Self.gitNames(line.dropFirst("diff --git ".count))
                index += 1
                readExtendedHeader(into: &file)
                current = file
            } else if line.hasPrefix("--- "), index + 1 < lines.count, lines[index + 1].hasPrefix("+++ ") {
                if current == nil || current?.hasNames == true || current?.patch.hunks.isEmpty == false {
                    finishFile()
                    current = File()
                }
                current?.patch.oldName = Self.name(line.dropFirst(4))
                current?.patch.newName = Self.name(lines[index + 1].dropFirst(4))
                current?.hasNames = true
                index += 2
            } else if line.hasPrefix("@@ -"), current != nil {
                let hunk = try readHunk()
                current?.patch.hunks.append(hunk)
            } else {
                index += 1
            }
        }
        finishFile()
        return files
    }

    private mutating func finishFile() {
        guard var file = current else { return }
        current = nil
        if !file.hasNames {
            // Git leaves out the --- and +++ lines when only names, modes or
            // binary contents change.
            let old = file.renamedFrom.map { "a/" + $0 } ?? file.gitNames?.old
            let new = file.renamedTo.map { "b/" + $0 } ?? file.gitNames?.new
            file.patch.oldName = file.isCreation ? nil : old
            file.patch.newName = file.isDeletion ? nil : new
        }
        files.append(file.patch)
    }

    private mutating func readExtendedHeader(into file: inout File) {
        let prefixes = [
            "old mode ", "new mode ", "deleted file mode ", "new file mode ",
            "copy from ", "copy to ", "rename from ", "rename to ",
            "similarity index ", "dissimilarity index ", "index ", "Binary files ",
        ]
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("GIT binary patch") {
                // Keep the data so the patch writes back unchanged.
                file.patch.isBinary = true
                while index < lines.count && !lines[index].hasPrefix("diff --git ") {
                    file.patch.headerLines.append(String(lines[index]))
                    index += 1
                }
                return
            }
            guard prefixes.contains(where: { line.hasPrefix($0) }) else { return }
            file.patch.headerLines.append(String(line))
            if line.hasPrefix("new file mode ") { file.isCreation = true }
            if line.hasPrefix("deleted file mode ") { file.isDeletion = true }
            if line.hasPrefix("Binary files ") { file.patch.isBinary = true }
            if line.hasPrefix("rename from ") || line.hasPrefix("copy from ") {
                file.renamedFrom = Self.unquote(line.drop { $0 != " " }.dropFirst().drop { $0 != " " }.dropFirst())
            }
            if line.hasPrefix("rename to ") || line.hasPrefix("copy to ") {
                file.renamedTo = Self.unquote(line.drop { $0 != " " }.dropFirst().drop { $0 != " " }.dropFirst())
            }
            index += 1
        }
    }

    private mutating func readHunk() throws -> PatchHunk {
        let headerLine = index + 1
        guard let header = Self.hunkHeader(lines[index]) else {
            throw PatchError.malformedHunk(line: headerLine)
        }
        let (oldLines, newLines, section) = header
        index += 1
        var oldRemaining = oldLines.count
        var newRemaining = newLines.count
        var hunkLines: [PatchLine] = []
        while oldRemaining > 0 || newRemaining > 0 || (index < lines.count && lines[index].hasPrefix("\\")) {
            guard index < lines.count else { throw PatchError.malformedHunk(line: headerLine) }
            let line = lines[index]
            let kind: LineChange.Kind
            switch line.first {
            case " "?, nil:
                // Some tools strip the space from empty context lines.
                kind = .context
                oldRemaining -= 1
                newRemaining -= 1
            case "-"?:
                kind = .deleted
                oldRemaining -= 1
            case "+"?:
                kind = .inserted
                newRemaining -= 1
            case "\\"?:
                guard !hunkLines.isEmpty else { throw PatchError.malformedHunk(line: index + 1) }
                hunkLines[hunkLines.count - 1].endsWithLineFeed = false
                index += 1
                continue
            default:
                throw PatchError.malformedHunk(line: index + 1)
            }
            guard oldRemaining >= 0 && newRemaining >= 0 else { throw PatchError.malformedHunk(line: index + 1) }
            hunkLines.append(PatchLine(kind: kind, content: String(line.dropFirst())))
            index += 1
        }
        return PatchHunk(oldLines: oldLines, newLines: newLines, section: section, lines: hunkLines)
    }

    /// Reads `@@ -12,7 +12,8 @@ section`.
    static func hunkHeader(_ line: Substring) -> (Range<Int>, Range<Int>, String)? {
        let fields = line.dropFirst(3).split(separator: " ", maxSplits: 2, omittingEmptySubsequences: false)
        guard fields.count == 3,
              fields[0].hasPrefix("-"), fields[1].hasPrefix("+"), fields[2].hasPrefix("@@"),
              let old = range(fields[0].dropFirst()), let new = range(fields[1].dropFirst())
        else { return nil }
        var section = fields[2].dropFirst(2)
        if section.hasPrefix(" ") { section = section.dropFirst() }
        return (old, new, String(section))
    }

    /// `start,count` or `start`, one-based; an empty range names the line
    /// before it.
    static func range(_ field: Substring) -> Range<Int>? {
        let parts = field.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count <= 2, let start = Int(parts[0]), start >= 0 else { return nil }
        let count: Int
        if parts.count == 2 {
            guard let value = Int(parts[1]), value >= 0 else { return nil }
            count = value
        } else {
            count = 1
        }
        if count == 0 { return start..<start }
        guard start >= 1 else { return nil }
        return (start - 1)..<(start - 1 + count)
    }

    /// The name on a `---` or `+++` line: quoted, or up to a tab that
    /// starts a timestamp. `nil` for `/dev/null`.
    static func name(_ field: Substring) -> String? {
        let name: String
        if field.hasPrefix("\"") {
            name = unquote(field)
        } else if let tab = field.firstIndex(of: "\t") {
            name = String(field[..<tab])
        } else {
            name = String(field)
        }
        return name == "/dev/null" ? nil : name
    }

    /// The two names of `diff --git a/x b/y`.
    static func gitNames(_ field: Substring) -> (old: String, new: String)? {
        if field.hasPrefix("\"") {
            guard let quoted = quotedPrefix(field) else { return nil }
            let new = quoted.rest.dropFirst()
            return (quoted.name, new.hasPrefix("\"") ? unquote(new) : String(new))
        }
        // Unquoted names may contain spaces: prefer the split where both
        // names are the same path.
        let characters = Array(field)
        if characters.count % 2 == 1 {
            let middle = characters.count / 2
            let old = String(characters[..<middle])
            let new = String(characters[(middle + 1)...])
            if characters[middle] == " " && old.drop(while: { $0 != "/" }) == new.drop(while: { $0 != "/" }) {
                return (old, new)
            }
        }
        if let quote = field.firstIndex(of: "\"") {
            return (String(field[..<field.index(before: quote)]), unquote(field[quote...]))
        }
        let parts = field.split(separator: " ", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        return (String(parts[0]), String(parts[1]))
    }

    /// A C-style quoted name, or the text itself when it isn't quoted.
    static func unquote(_ field: Substring) -> String {
        quotedPrefix(field)?.name ?? String(field)
    }

    /// Reads a quoted name at the start of `field`; returns it and the rest
    /// after the closing quote.
    static func quotedPrefix(_ field: Substring) -> (name: String, rest: Substring)? {
        guard field.hasPrefix("\"") else { return nil }
        var bytes: [UInt8] = []
        var position = field.utf8.index(after: field.utf8.startIndex)
        let utf8 = field.utf8
        while position < utf8.endIndex {
            let byte = utf8[position]
            if byte == 0x22 {
                let rest = Substring(utf8[utf8.index(after: position)...])
                return (String(decoding: bytes, as: UTF8.self), rest)
            }
            if byte == 0x5C {
                position = utf8.index(after: position)
                guard position < utf8.endIndex else { return nil }
                let escaped = utf8[position]
                switch escaped {
                case 0x61: bytes.append(0x07) // a
                case 0x62: bytes.append(0x08) // b
                case 0x74: bytes.append(0x09) // t
                case 0x6E: bytes.append(0x0A) // n
                case 0x76: bytes.append(0x0B) // v
                case 0x66: bytes.append(0x0C) // f
                case 0x72: bytes.append(0x0D) // r
                case 0x30...0x37:
                    // Three octal digits, one byte; Git writes non-ASCII
                    // names this way.
                    var value = 0
                    for digit in 0..<3 {
                        guard position < utf8.endIndex, (0x30...0x37).contains(utf8[position]) else { return nil }
                        value = value * 8 + Int(utf8[position] - 0x30)
                        if digit < 2 { position = utf8.index(after: position) }
                    }
                    bytes.append(UInt8(truncatingIfNeeded: value))
                default: bytes.append(escaped)
                }
            } else {
                bytes.append(byte)
            }
            position = utf8.index(after: position)
        }
        return nil
    }
}
