// SPDX-License-Identifier: Apache-2.0

/// The lines of two texts as integers: equal lines get the same number.
///
/// Lines compare by their exact UTF-8 bytes, terminator included, like Git.
/// Swift's `String` comparison would treat canonically equivalent lines,
/// such as a precomposed and a decomposed "é", as equal. With ignored white
/// space, lines compare by a key without the ignored parts, which makes the
/// same lines equal as Git's `xdl_recmatch`.
struct LineTable {
    let old: [Int]
    let new: [Int]

    init(old: DiffText, new: DiffText, ignoredWhitespace: IgnoredWhitespace = .none) {
        var numbers: [[UInt8]: Int] = [:]
        func number(_ line: Substring) -> Int {
            let bytes = Self.key(Array(line.utf8), ignoring: ignoredWhitespace)
            if let existing = numbers[bytes] {
                return existing
            }
            let next = numbers.count
            numbers[bytes] = next
            return next
        }
        self.old = old.lines.indices.map { number(old.fullLine($0)) }
        self.new = new.lines.indices.map { number(new.fullLine($0)) }
    }

    /// Git's white space: space, tab, line feed, vertical tab, form feed and
    /// carriage return.
    static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || (byte >= 0x09 && byte <= 0x0D)
    }

    /// The bytes two lines must share to count as equal.
    static func key(_ line: [UInt8], ignoring whitespace: IgnoredWhitespace) -> [UInt8] {
        switch whitespace {
        case .none:
            return line
        case .carriageReturnAtEndOfLine:
            guard line.last == 0x0A else { return line }
            var key = line.dropLast()
            if key.last == 0x0D { key = key.dropLast() }
            return Array(key)
        case .atEndOfLine:
            var end = line.count
            while end > 0 && isSpace(line[end - 1]) { end -= 1 }
            return Array(line[..<end])
        case .changes:
            var key: [UInt8] = []
            var index = 0
            while index < line.count {
                if isSpace(line[index]) {
                    while index < line.count && isSpace(line[index]) { index += 1 }
                    // A run inside the line counts as one space; at the end
                    // it doesn't count.
                    if index < line.count { key.append(0x20) }
                } else {
                    key.append(line[index])
                    index += 1
                }
            }
            return key
        case .all:
            return line.filter { !isSpace($0) }
        }
    }
}
