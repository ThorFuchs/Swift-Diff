// SPDX-License-Identifier: Apache-2.0

/// Eugene Myers' O(ND) difference algorithm in linear space.
///
/// It finds a shortest edit script: the fewest deleted plus inserted lines.
/// Each step finds the middle snake of the remaining range and solves the
/// two halves around it, so memory stays proportional to the input.
enum MyersDiff {
    /// Marks the changed lines of `a[a0..<a1]` and `b[b0..<b1]`.
    static func run(
        _ a: [Int], _ b: [Int],
        _ a0: Int, _ a1: Int, _ b0: Int, _ b1: Int,
        _ oldChanged: inout [Bool], _ newChanged: inout [Bool]
    ) {
        var a0 = a0, a1 = a1, b0 = b0, b1 = b1
        while true {
            while a0 < a1 && b0 < b1 && a[a0] == b[b0] {
                a0 += 1
                b0 += 1
            }
            while a0 < a1 && b0 < b1 && a[a1 - 1] == b[b1 - 1] {
                a1 -= 1
                b1 -= 1
            }
            if a0 == a1 {
                for index in b0..<b1 { newChanged[index] = true }
                return
            }
            if b0 == b1 {
                for index in a0..<a1 { oldChanged[index] = true }
                return
            }
            let snake = middleSnake(a, b, a0, a1, b0, b1)
            run(a, b, a0, snake.oldStart, b0, snake.newStart, &oldChanged, &newChanged)
            a0 = snake.oldEnd
            b0 = snake.newEnd
        }
    }

    /// The snake in the middle of an optimal path through the ranges, in
    /// absolute line indexes. The ranges must differ at both ends.
    static func middleSnake(
        _ a: [Int], _ b: [Int],
        _ a0: Int, _ a1: Int, _ b0: Int, _ b1: Int
    ) -> (oldStart: Int, newStart: Int, oldEnd: Int, newEnd: Int) {
        let n = a1 - a0
        let m = b1 - b0
        let delta = n - m
        let odd = delta & 1 != 0
        let offset = n + m + 1
        // Furthest x on each diagonal k = x - y, forward from the start and
        // backward from the end (in reversed coordinates).
        var forward = [Int](repeating: 0, count: 2 * offset + 2)
        var backward = forward
        for d in 0...((n + m + 1) / 2) {
            var k = -d
            while k <= d {
                var x: Int
                if k == -d || (k != d && forward[offset + k - 1] < forward[offset + k + 1]) {
                    x = forward[offset + k + 1]
                } else {
                    x = forward[offset + k - 1] + 1
                }
                var y = x - k
                let startX = x
                let startY = y
                while x < n && y < m && a[a0 + x] == b[b0 + y] {
                    x += 1
                    y += 1
                }
                forward[offset + k] = x
                let reversed = delta - k
                if odd && -(d - 1) <= reversed && reversed <= d - 1 && x + backward[offset + reversed] >= n {
                    return (a0 + startX, b0 + startY, a0 + x, b0 + y)
                }
                k += 2
            }
            k = -d
            while k <= d {
                var x: Int
                if k == -d || (k != d && backward[offset + k - 1] < backward[offset + k + 1]) {
                    x = backward[offset + k + 1]
                } else {
                    x = backward[offset + k - 1] + 1
                }
                var y = x - k
                let startX = x
                let startY = y
                while x < n && y < m && a[a1 - 1 - x] == b[b1 - 1 - y] {
                    x += 1
                    y += 1
                }
                backward[offset + k] = x
                let forwardDiagonal = delta - k
                if !odd && -d <= forwardDiagonal && forwardDiagonal <= d && x + forward[offset + forwardDiagonal] >= n {
                    return (a1 - x, b1 - y, a1 - startX, b1 - startY)
                }
                k += 2
            }
        }
        preconditionFailure("Myers found no middle snake")
    }
}
