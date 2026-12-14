// SPDX-License-Identifier: Apache-2.0

/// The lines of two texts as integers: equal lines get the same number.
///
/// Lines compare by their exact UTF-8 bytes, terminator included, like Git.
/// Swift's `String` comparison would treat canonically equivalent lines,
/// such as a precomposed and a decomposed "é", as equal.
struct LineTable {
    let old: [Int]
    let new: [Int]

    init(old: DiffText, new: DiffText) {
        var numbers: [[UInt8]: Int] = [:]
        func number(_ line: Substring) -> Int {
            let bytes = Array(line.utf8)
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
}
