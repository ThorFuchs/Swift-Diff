// SPDX-License-Identifier: Apache-2.0
#if os(macOS) || os(iOS)
import Foundation
public import SwiftDiff
public import SwiftHighlightEditor
import SwiftDiffHighlight
import SwiftHighlight
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Shows change bars in a ``CodeTextView``'s gutter: what the text changed
/// against a base, such as the last saved or committed version.
///
/// Added lines get a green bar, modified lines an amber one, and a red
/// wedge marks where lines were deleted. The bars follow typing: each edit
/// schedules a new diff after a short ``delay``. The controller can also
/// move between changes and revert one, through the text view, so Undo
/// brings it back.
///
/// ```swift
/// let bars = ChangeBarController(textView: editor.textView, baseText: savedText)
/// // After saving:
/// bars.baseText = editor.textView.string
/// ```
///
/// Keep the controller as long as the bars should update; it holds the
/// text view strongly and stops observing edits when it's released.
@available(macOS 27, iOS 27, *)
@MainActor
public final class ChangeBarController {
    /// The text view whose gutter shows the bars.
    public let textView: CodeTextView

    /// The text to compare with.
    public var baseText: String {
        didSet {
            guard baseText != oldValue else { return }
            update()
        }
    }

    /// How texts are compared. Context lines don't matter here.
    public var options: DiffOptions {
        didSet {
            guard options != oldValue else { return }
            update()
        }
    }

    /// How long after an edit the bars update. Defaults to 150 ms.
    public var delay: Duration = .milliseconds(150)

    /// The diff of the base text against the text, as of the last update.
    public private(set) var diff: TextDiff

    /// The changes, as of the last update.
    public private(set) var changes: [TextChange]

    private var observation: CodeEditObservation?
    private var pending: Task<Void, Never>?

    /// Starts showing change bars.
    ///
    /// - Parameters:
    ///   - textView: The text view whose gutter shows the bars.
    ///   - baseText: The text to compare with.
    ///   - options: How texts are compared.
    public init(textView: CodeTextView, baseText: String, options: DiffOptions = DiffOptions()) {
        self.textView = textView
        self.baseText = baseText
        self.options = options
        diff = TextDiff(old: baseText, new: textView.string, options: options)
        changes = diff.changes
        observation = textView.addEditObserver { [weak self] _, _ in
            self?.scheduleUpdate()
        }
        showBars()
    }

    isolated deinit {
        pending?.cancel()
        observation?.cancel()
    }

    /// Compares the text with the base now, instead of after the delay.
    public func update() {
        pending?.cancel()
        pending = nil
        diff = TextDiff(old: baseText, new: textView.string, options: options)
        changes = diff.changes
        showBars()
    }

    /// The change that covers a zero-based line, or the deletion just
    /// before it.
    public func change(atLine line: Int) -> TextChange? {
        if pending != nil { update() }
        return diff.change(atLine: line)
    }

    /// Replaces a change's lines with the base's lines, through the text
    /// view so the user can undo it.
    ///
    /// - Parameter change: One of ``changes``.
    public func revert(_ change: TextChange) {
        if pending != nil { update() }
        guard changes.contains(change) else { return }
        let edit = diff.reverting(change)
        replace(edit.range, with: edit.replacement)
        update()
    }

    /// Selects the first line of the next change after the insertion point,
    /// wrapping around after the last one, and scrolls to it.
    ///
    /// - Returns: The selected change, or `nil` when there is none.
    @discardableResult
    public func selectNextChange() -> TextChange? {
        if pending != nil { update() }
        let line = currentLine
        guard let change = changes.first(where: { $0.lines.lowerBound > line }) ?? changes.first else { return nil }
        select(change)
        return change
    }

    /// Selects the first line of the previous change before the insertion
    /// point, wrapping around before the first one, and scrolls to it.
    ///
    /// - Returns: The selected change, or `nil` when there is none.
    @discardableResult
    public func selectPreviousChange() -> TextChange? {
        if pending != nil { update() }
        let line = currentLine
        guard let change = changes.last(where: { $0.lines.lowerBound < line }) ?? changes.last else { return nil }
        select(change)
        return change
    }

    // MARK: Private

    private func scheduleUpdate() {
        pending?.cancel()
        let interval = self.delay
        pending = Task { [weak self] in
            try? await Task.sleep(for: interval)
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }

    private func showBars() {
        var decorations = textView.lineDecorations
        decorations.setChangeBars(changes)
        if decorations != textView.lineDecorations {
            textView.lineDecorations = decorations
        }
    }

    /// The zero-based line of the insertion point in the diffed text.
    private var currentLine: Int {
        diff.new.lineIndex(containing: min(selection.location, diff.new.utf16Count))
    }

    private func select(_ change: TextChange) {
        let lines = diff.new.lines
        let location = change.lines.lowerBound < lines.count ? lines[change.lines.lowerBound].start : diff.new.utf16Count
        let length = change.lines.isEmpty ? 0 : lines[change.lines.lowerBound].contentLength
        let range = NSRange(location: location, length: length)
        #if os(macOS)
        textView.setSelectedRange(range)
        #else
        textView.selectedRange = range
        #endif
        textView.scrollRangeToVisible(range)
    }

    private var selection: NSRange {
        #if os(macOS)
        textView.selectedRange()
        #else
        textView.selectedRange
        #endif
    }

    private func replace(_ range: NSRange, with text: String) {
        #if os(macOS)
        guard textView.shouldChangeText(in: range, replacementString: text) else { return }
        textView.replaceCharacters(in: range, with: text)
        textView.didChangeText()
        #else
        guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
              let end = textView.position(from: start, offset: range.length),
              let textRange = textView.textRange(from: start, to: end) else { return }
        textView.replace(textRange, withText: text)
        #endif
    }
}
#endif
