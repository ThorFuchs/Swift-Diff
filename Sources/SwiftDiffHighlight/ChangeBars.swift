// SPDX-License-Identifier: Apache-2.0
public import SwiftDiff
public import SwiftHighlight

extension CodeLineDecorations {
    /// Replaces the diff markers and deletions with change bars.
    ///
    /// Added lines get `added` markers, modified lines `changed` markers, and
    /// each deletion marks the line after the deleted lines. Highlighted
    /// lines stay.
    ///
    /// ```swift
    /// let diff = TextDiff(old: base, new: textView.string)
    /// textView.lineDecorations.setChangeBars(diff.changes)
    /// ```
    ///
    /// - Parameter changes: The changes of a text against its base, such as
    ///   `TextDiff.changes`.
    public mutating func setChangeBars(_ changes: [TextChange]) {
        diffMarkers = [:]
        deletions = []
        for change in changes {
            switch change.kind {
            case .added:
                for line in change.lines { diffMarkers[line + 1] = .added }
            case .modified:
                for line in change.lines { diffMarkers[line + 1] = .changed }
            case .deleted:
                deletions.insert(change.lines.lowerBound + 1)
            }
        }
    }
}
