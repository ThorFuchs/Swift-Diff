// SPDX-License-Identifier: Apache-2.0

/// Options for applying a ``FilePatch``.
public struct PatchOptions: Sendable, Hashable {
    /// The number of context lines a hunk may ignore at each end when it
    /// doesn't apply with all of them. The default, 0, needs every context
    /// line, like `git apply`; GNU `patch` allows 2.
    public var fuzz: Int

    /// Which white space differences the patch's old lines may have from
    /// the text's lines and still match. The default is
    /// ``IgnoredWhitespace/none``; ``IgnoredWhitespace/changes`` works like
    /// `git apply --ignore-whitespace`, for example to apply a patch made
    /// with `git diff -b`. The lines the patch adds keep their own white
    /// space.
    public var ignoredWhitespace: IgnoredWhitespace

    /// Creates options.
    ///
    /// - Parameters:
    ///   - fuzz: The number of context lines a hunk may ignore at each end;
    ///     negative values count as 0.
    ///   - ignoredWhitespace: Which white space differences lines may have
    ///     and still match.
    public init(fuzz: Int = 0, ignoredWhitespace: IgnoredWhitespace = .none) {
        self.fuzz = max(0, fuzz)
        self.ignoredWhitespace = ignoredWhitespace
    }
}

/// The text a ``FilePatch`` produced, and where each hunk went.
public struct PatchResult: Sendable, Hashable {
    /// The patched text.
    public var text: String

    /// Where each hunk applied, in the order of ``FilePatch/hunks``.
    public var placements: [HunkPlacement]

    /// Creates a result.
    ///
    /// - Parameters:
    ///   - text: The patched text.
    ///   - placements: Where each hunk applied.
    public init(text: String, placements: [HunkPlacement]) {
        self.text = text
        self.placements = placements
    }
}

/// Where a hunk applied.
public struct HunkPlacement: Sendable, Hashable {
    /// How many lines after the place the hunk names it applied; negative
    /// when it applied before it.
    public var offset: Int

    /// How many context lines the hunk ignored at each end.
    public var fuzz: Int

    /// Creates a placement.
    ///
    /// - Parameters:
    ///   - offset: How many lines from the named place the hunk applied.
    ///   - fuzz: How many context lines the hunk ignored at each end.
    public init(offset: Int, fuzz: Int) {
        self.offset = offset
        self.fuzz = fuzz
    }
}

extension FilePatch {
    /// Applies the patch to a file's text.
    ///
    /// Each hunk applies where its old lines, context included, appear in
    /// the text. When the text changed since the patch was made, a hunk
    /// moves to the nearest place where its old lines appear, and
    /// ``PatchOptions/fuzz`` lets it ignore context lines at its ends. A
    /// hunk that starts with context at the top of the file stays at the
    /// top, and one that ends without trailing context stays at the end, as
    /// in `git apply`. Lines compare by their exact bytes.
    ///
    /// ```swift
    /// let patch = try Patch(parsing: patchText)
    /// let result = try patch.files[0].apply(to: oldText)
    /// result.text                 // the new text
    /// result.placements[0].offset // 0 unless the text moved
    /// ```
    ///
    /// Apply a patch that creates a file to an empty string; a patch that
    /// deletes a file returns an empty text.
    ///
    /// - Parameters:
    ///   - text: The file's current text.
    ///   - options: How strictly hunks must match.
    /// - Returns: The patched text and where each hunk applied.
    /// - Throws: ``PatchError/hunkDoesNotApply(hunk:)`` for the first hunk
    ///   that doesn't apply, or ``PatchError/binaryPatch``.
    public func apply(to text: String, options: PatchOptions = PatchOptions()) throws -> PatchResult {
        guard !isBinary else { throw PatchError.binaryPatch }
        let source = Self.lines(of: text)
        let sourceKeys = source.map { LineTable.key($0, ignoring: options.ignoredWhitespace) }
        var output: [UInt8] = []
        output.reserveCapacity(text.utf8.count)
        var cursor = 0
        var drift = 0
        var placements: [HunkPlacement] = []

        for (hunkIndex, hunk) in hunks.enumerated() {
            let lines = hunk.lines.map { line in
                (kind: line.kind, bytes: line.bytes, key: LineTable.key(line.bytes, ignoring: options.ignoredWhitespace))
            }
            let leading = lines.prefix { $0.kind == .context }.count
            var trailing = 0
            while trailing < lines.count - leading && lines[lines.count - 1 - trailing].kind == .context {
                trailing += 1
            }
            let hasContext = lines.contains { $0.kind == .context }
            let anchoredAtStart = hasContext && leading == 0 && hunk.oldLines.lowerBound == 0
            let anchoredAtEnd = hasContext && trailing == 0
            var placement: (position: Int, preimageCount: Int, postimage: [[UInt8]], placement: HunkPlacement)?

            for fuzz in 0...options.fuzz {
                // More fuzz than context changes nothing.
                if fuzz > max(leading, trailing) && fuzz > 0 { break }
                let dropLeading = min(fuzz, leading)
                let dropTrailing = min(fuzz, trailing)
                let body = lines[dropLeading..<(lines.count - dropTrailing)]
                let preimage = body.filter { $0.kind != .inserted }.map(\.key)
                let last = source.count - preimage.count
                guard last >= cursor else { continue }
                let expected = hunk.oldLines.lowerBound + dropLeading + drift
                func matches(at position: Int) -> Bool {
                    guard position >= cursor && position <= last else { return false }
                    for (offset, line) in preimage.enumerated() where sourceKeys[position + offset] != line {
                        return false
                    }
                    return true
                }
                var found: Int?
                if anchoredAtStart {
                    found = matches(at: 0) ? 0 : nil
                } else if anchoredAtEnd {
                    found = matches(at: last) ? last : nil
                } else {
                    // Search outwards from the expected place.
                    let reach = max(expected - cursor, last - expected)
                    var distance = 0
                    while distance <= reach {
                        if matches(at: expected - distance) {
                            found = expected - distance
                            break
                        }
                        if distance > 0 && matches(at: expected + distance) {
                            found = expected + distance
                            break
                        }
                        distance += 1
                    }
                }
                if let found {
                    let offset = found - (hunk.oldLines.lowerBound + dropLeading)
                    // Context lines keep the text's own lines, which may
                    // differ from the patch's in ignored white space.
                    var postimage: [[UInt8]] = []
                    var position = found
                    for line in body {
                        switch line.kind {
                        case .context:
                            postimage.append(source[position])
                            position += 1
                        case .deleted:
                            position += 1
                        case .inserted:
                            postimage.append(line.bytes)
                        }
                    }
                    placement = (found, preimage.count, postimage, HunkPlacement(offset: offset, fuzz: fuzz))
                    break
                }
            }

            guard let placement else { throw PatchError.hunkDoesNotApply(hunk: hunkIndex) }
            for line in source[cursor..<placement.position] { output += line }
            for line in placement.postimage { output += line }
            cursor = placement.position + placement.preimageCount
            drift = placement.placement.offset
            placements.append(placement.placement)
        }
        for line in source[cursor...] { output += line }
        return PatchResult(text: String(decoding: output, as: UTF8.self), placements: placements)
    }

    /// The text's lines with their line feeds, split on line feeds only.
    static func lines(of text: String) -> [[UInt8]] {
        var lines: [[UInt8]] = []
        var line: [UInt8] = []
        for byte in text.utf8 {
            line.append(byte)
            if byte == 0x0A {
                lines.append(line)
                line.removeAll(keepingCapacity: true)
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }
}
