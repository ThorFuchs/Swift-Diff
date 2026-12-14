// SPDX-License-Identifier: Apache-2.0

/// Changes to one or more files in the unified diff format.
///
/// A patch is what `git diff` and `diff -u` print. Read one with
/// ``init(parsing:)``, write one with ``text``, and apply each
/// ``FilePatch`` to its file's text with ``FilePatch/apply(to:options:)``.
///
/// ```swift
/// let patch = try Patch(parsing: gitDiffOutput)
/// for file in patch.files {
///     let result = try file.apply(to: contents(of: file.oldName))
///     save(result.text, to: file.newName)
/// }
/// ```
public struct Patch: Sendable, Hashable {
    /// The changes to each file, in order.
    public var files: [FilePatch]

    /// Creates a patch from file patches.
    ///
    /// - Parameter files: The changes to each file.
    public init(files: [FilePatch]) {
        self.files = files
    }

    /// The patch in the unified diff format.
    public var text: String {
        files.map(\.text).joined()
    }
}

/// The changes to one file in a ``Patch``.
///
/// File names are kept as the patch writes them, with prefixes such as Git's
/// `a/` and `b/`; a `nil` name stands for `/dev/null`, the missing side of a
/// created or deleted file.
public struct FilePatch: Sendable, Hashable {
    /// The old file's name, such as `a/Sources/App.swift`, or `nil` when
    /// the patch creates the file.
    public var oldName: String?

    /// The new file's name, such as `b/Sources/App.swift`, or `nil` when
    /// the patch deletes the file.
    public var newName: String?

    /// Git's extended header lines without their line feeds, such as
    /// `diff --git a/x b/x`, `index 3b18e51..a5c1d4e 100644` or
    /// `rename from x`. For binary patches they include the binary data.
    /// Empty for plain unified diffs.
    public var headerLines: [String]

    /// The changed regions of the file, in order.
    public var hunks: [PatchHunk]

    /// Whether the patch changes a binary file. Binary patches can be read
    /// and written, but not applied.
    public var isBinary: Bool

    /// Creates a file patch.
    ///
    /// - Parameters:
    ///   - oldName: The old file's name, or `nil` for a created file.
    ///   - newName: The new file's name, or `nil` for a deleted file.
    ///   - headerLines: Git's extended header lines.
    ///   - hunks: The changed regions.
    ///   - isBinary: Whether the patch changes a binary file.
    public init(
        oldName: String?,
        newName: String?,
        headerLines: [String] = [],
        hunks: [PatchHunk],
        isBinary: Bool = false
    ) {
        self.oldName = oldName
        self.newName = newName
        self.headerLines = headerLines
        self.hunks = hunks
        self.isBinary = isBinary
    }

    /// Creates the patch that turns a diff's old text into its new text.
    ///
    /// Each hunk header names the closest line above the hunk that starts
    /// with a letter, `_` or `$`, as Git does for files without a diff
    /// driver, so `diff.unifiedDiff(oldName: "a/old", newName: "b/new")`
    /// prints what `git diff --no-index` prints after its `diff --git` and
    /// `index` lines. Like Git, the name is cut after 80 bytes.
    ///
    /// Unified diffs end lines with line feeds. A line that ends in a lone
    /// carriage return is written with a line feed after it, so patches of
    /// texts with classic Mac line endings don't apply.
    ///
    /// - Parameters:
    ///   - diff: The diff to write.
    ///   - oldName: The old file's name, or `nil` for `/dev/null`.
    ///   - newName: The new file's name, or `nil` for `/dev/null`.
    ///   - includesFunctionNames: Whether hunk headers name the enclosing
    ///     function.
    public init(diff: TextDiff, oldName: String?, newName: String?, includesFunctionNames: Bool = true) {
        var hunks: [PatchHunk] = []
        var functionName = ""
        var searchLimit = -1
        for hunk in diff.hunks {
            if includesFunctionNames {
                // Like Git, search up to the previous hunk's start and keep
                // the previous name when there is no new one.
                var index = hunk.oldLines.lowerBound - 1
                while index > searchLimit {
                    if let name = Self.functionName(diff.old.fullLine(index)) {
                        functionName = name
                        break
                    }
                    index -= 1
                }
                searchLimit = hunk.oldLines.lowerBound - 1
            }
            // Context lines come from the new text, as in Git: with ignored
            // white space they can differ from the old ones.
            let lines = hunk.changes.map { change in
                switch change.kind {
                case .deleted:
                    PatchLine(kind: change.kind, line: change.oldLine ?? 0, of: diff.old)
                case .context, .inserted:
                    PatchLine(kind: change.kind, line: change.newLine ?? 0, of: diff.new)
                }
            }
            hunks.append(PatchHunk(oldLines: hunk.oldLines, newLines: hunk.newLines, section: functionName, lines: lines))
        }
        self.init(oldName: oldName, newName: newName, hunks: hunks)
    }

    /// Whether the patch creates the file.
    public var isCreation: Bool {
        oldName == nil && newName != nil
    }

    /// Whether the patch deletes the file.
    public var isDeletion: Bool {
        newName == nil && oldName != nil
    }

    /// The file patch in the unified diff format: the header lines, then,
    /// if there are hunks, the `---` and `+++` lines and the hunks.
    public var text: String {
        var text = ""
        for line in headerLines {
            text += line + "\n"
        }
        guard !hunks.isEmpty else { return text }
        text += "--- " + Self.formatName(oldName) + "\n"
        text += "+++ " + Self.formatName(newName) + "\n"
        for hunk in hunks {
            text += hunk.text
        }
        return text
    }

    /// Git's default function line: one that starts with a letter, `_` or
    /// `$`, cut after 80 bytes, without trailing white space.
    static func functionName(_ line: Substring) -> String? {
        guard let first = line.utf8.first,
              (first >= 0x41 && first <= 0x5A) || (first >= 0x61 && first <= 0x7A) || first == 0x5F || first == 0x24
        else { return nil }
        var bytes = Array(line.utf8.prefix(80))
        if line.utf8.count > 80 {
            // Don't split a character.
            var lead = bytes.count - 1
            while lead > 0 && bytes[lead] & 0xC0 == 0x80 { lead -= 1 }
            let byte = bytes[lead]
            let length = byte < 0x80 ? 1 : byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : 2
            if lead + length > bytes.count { bytes.removeSubrange(lead...) }
        }
        while let last = bytes.last, last == 0x20 || (last >= 0x09 && last <= 0x0D) {
            bytes.removeLast()
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// A file name for a `---` or `+++` line, quoted like Git when needed.
    static func formatName(_ name: String?) -> String {
        guard let name else { return "/dev/null" }
        let needsQuotes = name.unicodeScalars.contains { $0 == "\"" || $0 == "\\" || $0.value < 0x20 || $0.value == 0x7F }
        if needsQuotes {
            var quoted = "\""
            for scalar in name.unicodeScalars {
                switch scalar {
                case "\"": quoted += "\\\""
                case "\\": quoted += "\\\\"
                case "\u{07}": quoted += "\\a"
                case "\u{08}": quoted += "\\b"
                case "\t": quoted += "\\t"
                case "\n": quoted += "\\n"
                case "\u{0B}": quoted += "\\v"
                case "\u{0C}": quoted += "\\f"
                case "\r": quoted += "\\r"
                default:
                    if scalar.value < 0x20 || scalar.value == 0x7F {
                        let octal = String(scalar.value, radix: 8)
                        quoted += "\\" + String(repeating: "0", count: 3 - octal.count) + octal
                    } else {
                        quoted.unicodeScalars.append(scalar)
                    }
                }
            }
            return quoted + "\""
        }
        // Git ends names with spaces in a tab, so the name's end is clear.
        return name.contains(" ") ? name + "\t" : name
    }
}

/// One changed region of a ``FilePatch``.
public struct PatchHunk: Sendable, Hashable {
    /// The zero-based indexes of the old file's lines the hunk covers. An
    /// empty range inserts before its lower bound.
    public var oldLines: Range<Int>

    /// The zero-based indexes of the new file's lines the hunk covers.
    public var newLines: Range<Int>

    /// The text after the second `@@` of the header, usually the enclosing
    /// function; empty when there is none.
    public var section: String

    /// The hunk's lines in order.
    public var lines: [PatchLine]

    /// Creates a hunk.
    ///
    /// - Parameters:
    ///   - oldLines: The old file's lines the hunk covers.
    ///   - newLines: The new file's lines the hunk covers.
    ///   - section: The text after the header's second `@@`.
    ///   - lines: The hunk's lines in order.
    public init(oldLines: Range<Int>, newLines: Range<Int>, section: String = "", lines: [PatchLine]) {
        self.oldLines = oldLines
        self.newLines = newLines
        self.section = section
        self.lines = lines
    }

    /// The header line without its line feed, such as
    /// `@@ -12,7 +12,8 @@ func load()`. Counts of 1 are left out and empty
    /// ranges name the line before them, as in Git.
    public var header: String {
        "@@ -" + Self.format(oldLines) + " +" + Self.format(newLines) + " @@" + (section.isEmpty ? "" : " " + section)
    }

    /// The hunk in the unified diff format.
    public var text: String {
        var text = header + "\n"
        for line in lines {
            text += line.text
        }
        return text
    }

    static func format(_ range: Range<Int>) -> String {
        switch range.count {
        case 0: "\(range.lowerBound),0"
        case 1: "\(range.lowerBound + 1)"
        default: "\(range.lowerBound + 1),\(range.count)"
        }
    }
}

/// One line of a ``PatchHunk``.
public struct PatchLine: Sendable, Hashable {
    /// Whether the line is context, deleted or inserted.
    public var kind: LineChange.Kind

    /// The line without its final line feed. The carriage return of a CRLF
    /// line stays.
    public var content: String

    /// Whether the line ends in a line feed. Only a file's last line may
    /// not; the patch then says `\ No newline at end of file`.
    public var endsWithLineFeed: Bool

    /// Creates a patch line.
    ///
    /// - Parameters:
    ///   - kind: Whether the line is context, deleted or inserted.
    ///   - content: The line without its final line feed.
    ///   - endsWithLineFeed: Whether the line ends in a line feed.
    public init(kind: LineChange.Kind, content: String, endsWithLineFeed: Bool = true) {
        self.kind = kind
        self.content = content
        self.endsWithLineFeed = endsWithLineFeed
    }

    init(kind: LineChange.Kind, line index: Int, of text: DiffText) {
        let content = String(text.content(ofLine: index))
        switch text.lines[index].terminator {
        case .lf?:
            self.init(kind: kind, content: content)
        case .crlf?, .cr?:
            self.init(kind: kind, content: content + "\r")
        case nil:
            self.init(kind: kind, content: content, endsWithLineFeed: false)
        }
    }

    /// The line in the unified diff format, with its `" "`, `-` or `+`
    /// prefix.
    public var text: String {
        let prefix = switch kind {
        case .context: " "
        case .deleted: "-"
        case .inserted: "+"
        }
        return prefix + content + (endsWithLineFeed ? "\n" : "\n\\ No newline at end of file\n")
    }

    /// The line as it appears in the file.
    var bytes: [UInt8] {
        Array(content.utf8) + (endsWithLineFeed ? [0x0A] : [])
    }
}

extension TextDiff {
    /// The diff in the unified diff format, or an empty string when the
    /// texts are equal.
    ///
    /// ```swift
    /// let diff = TextDiff(old: "a\nb\n", new: "a\nc\n")
    /// print(diff.unifiedDiff(oldName: "a/notes.txt", newName: "b/notes.txt"))
    /// // --- a/notes.txt
    /// // +++ b/notes.txt
    /// // @@ -1,2 +1,2 @@
    /// //  a
    /// // -b
    /// // +c
    /// ```
    ///
    /// - Parameters:
    ///   - oldName: The old file's name, or `nil` for `/dev/null`.
    ///   - newName: The new file's name, or `nil` for `/dev/null`.
    ///   - includesFunctionNames: Whether hunk headers name the enclosing
    ///     function, as Git does.
    /// - Returns: The patch text.
    public func unifiedDiff(oldName: String?, newName: String?, includesFunctionNames: Bool = true) -> String {
        FilePatch(diff: self, oldName: oldName, newName: newName, includesFunctionNames: includesFunctionNames).text
    }
}
