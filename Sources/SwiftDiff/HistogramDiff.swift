// SPDX-License-Identifier: Apache-2.0

/// The Histogram diff, as in Git's `--histogram`.
///
/// It looks for the longest run of common lines whose rarest line occurs
/// least often in the old text, keeps that run, and solves the ranges before
/// and after it the same way. Anchoring on rare lines, such as a function's
/// signature, instead of frequent ones, such as `}` or blank lines, gives
/// diffs that are easier to read. When every common line occurs more than
/// ``maxChainLength`` times, the range falls back to ``MyersDiff``.
///
/// The selection rules follow Git's `xdiff/xhistogram.c`, so the result
/// matches `git diff --histogram` except where Git falls back to its own,
/// heuristic Myers implementation.
enum HistogramDiff {
    static let maxChainLength = 64

    /// Marks the changed lines of `a[a0..<a1]` and `b[b0..<b1]`.
    static func run(
        _ a: [Int], _ b: [Int],
        _ a0: Int, _ a1: Int, _ b0: Int, _ b1: Int,
        _ oldChanged: inout [Bool], _ newChanged: inout [Bool]
    ) {
        var a0 = a0, b0 = b0
        while true {
            if a0 >= a1 && b0 >= b1 {
                return
            }
            if a0 >= a1 {
                for index in b0..<b1 { newChanged[index] = true }
                return
            }
            if b0 >= b1 {
                for index in a0..<a1 { oldChanged[index] = true }
                return
            }
            switch longestCommonRegion(a, b, a0, a1, b0, b1) {
            case .fallback:
                MyersDiff.run(a, b, a0, a1, b0, b1, &oldChanged, &newChanged)
                return
            case .noCommonLine:
                for index in a0..<a1 { oldChanged[index] = true }
                for index in b0..<b1 { newChanged[index] = true }
                return
            case let .region(oldStart, newStart, oldLast, newLast):
                run(a, b, a0, oldStart, b0, newStart, &oldChanged, &newChanged)
                a0 = oldLast + 1
                b0 = newLast + 1
            }
        }
    }

    enum Region {
        /// A common run; the last indexes are inclusive, as in Git.
        case region(oldStart: Int, newStart: Int, oldLast: Int, newLast: Int)
        /// No line occurs in both ranges.
        case noCommonLine
        /// Every common line is too frequent.
        case fallback
    }

    static func longestCommonRegion(
        _ a: [Int], _ b: [Int],
        _ a0: Int, _ a1: Int, _ b0: Int, _ b1: Int
    ) -> Region {
        var occurrences: [Int: [Int]] = [:]
        for index in a0..<a1 {
            occurrences[a[index], default: []].append(index)
        }
        func count(at index: Int) -> Int {
            occurrences[a[index]]?.count ?? 0
        }

        var lowestCount = maxChainLength + 1
        var hasCommon = false
        var best: (oldStart: Int, newStart: Int, oldLast: Int, newLast: Int)?
        var bIndex = b0
        while bIndex < b1 {
            var bNext = bIndex + 1
            guard let positions = occurrences[b[bIndex]] else {
                bIndex = bNext
                continue
            }
            hasCommon = true
            if positions.count > lowestCount {
                bIndex = bNext
                continue
            }
            var position = 0
            while true {
                var oldStart = positions[position]
                var newStart = bIndex
                var oldLast = oldStart
                var newLast = bIndex
                var runCount = positions.count
                while a0 < oldStart && b0 < newStart && a[oldStart - 1] == b[newStart - 1] {
                    oldStart -= 1
                    newStart -= 1
                    if runCount > 1 { runCount = min(runCount, count(at: oldStart)) }
                }
                while oldLast < a1 - 1 && newLast < b1 - 1 && a[oldLast + 1] == b[newLast + 1] {
                    oldLast += 1
                    newLast += 1
                    if runCount > 1 { runCount = min(runCount, count(at: oldLast)) }
                }
                if bNext <= newLast {
                    bNext = newLast + 1
                }
                let bestSpan = best.map { $0.oldLast - $0.oldStart } ?? 0
                if bestSpan < oldLast - oldStart || runCount < lowestCount {
                    best = (oldStart, newStart, oldLast, newLast)
                    lowestCount = runCount
                }
                // Continue with the next occurrence after this run.
                var next = position + 1
                while next < positions.count && positions[next] <= oldLast {
                    next += 1
                }
                if next >= positions.count {
                    break
                }
                position = next
            }
            bIndex = bNext
        }
        if hasCommon && maxChainLength < lowestCount {
            return .fallback
        }
        guard let best else {
            return .noCommonLine
        }
        return .region(oldStart: best.oldStart, newStart: best.newStart, oldLast: best.oldLast, newLast: best.newLast)
    }
}
