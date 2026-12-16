// SPDX-License-Identifier: Apache-2.0
#if os(macOS) || os(iOS)
import Foundation
import SwiftDiffHighlight
public import SwiftHighlightApple
import SwiftHighlight
import SwiftHighlightEditor
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension HighlightTheme {
    /// The theme with backgrounds for changed words in diff panes.
    ///
    /// Changed words in deleted lines get a translucent red background, in
    /// inserted lines a translucent green one, under the scopes
    /// `DiffPresentation.deletedChangeScope` and
    /// `DiffPresentation.insertedChangeScope`. A theme that already styles
    /// those scopes keeps its styles.
    ///
    /// - Returns: The theme with the diff styles added.
    public func addingDiffStyles() -> HighlightTheme {
        var theme = self
        let deleted = HighlightScope(DiffPresentation.deletedChangeScope)
        let inserted = HighlightScope(DiffPresentation.insertedChangeScope)
        if theme.styles[deleted] == nil {
            theme.styles[deleted] = ScopeStyle(background: HighlightColor.systemRed.withAlphaComponent(0.3))
        }
        if theme.styles[inserted] == nil {
            theme.styles[inserted] = ScopeStyle(background: HighlightColor.systemGreen.withAlphaComponent(0.3))
        }
        return theme
    }
}

/// Shows diff panes in code editors.
@available(macOS 27, iOS 27, *)
@MainActor
enum DiffPaneDisplay {
    /// Shows a pane read-only, with its highlights, markers and labels.
    static func show(_ pane: DiffPane, in editor: CodeEditorView, theme: HighlightTheme) {
        let textView = editor.textView
        textView.isEditable = false
        textView.language = nil
        textView.highlightsCurrentLine = false
        textView.allowsFolding = false
        let diffTheme = theme.addingDiffStyles()
        if textView.theme != diffTheme { textView.theme = diffTheme }
        if textView.string != pane.text { textView.string = pane.text }
        textView.semanticHighlights = pane.semanticHighlights
        textView.lineDecorations = pane.decorations
        editor.lineNumberLabels = pane.lineNumberLabels
    }

    /// The UTF-16 range of a line of a pane's text, without its line feed.
    static func range(ofLine line: Int, in text: String) -> NSRange {
        var current = 0
        var start = 0
        var offset = 0
        for unit in text.utf16 {
            if unit == 0x0A {
                if current == line { return NSRange(location: start, length: offset - start) }
                current += 1
                start = offset + 1
            }
            offset += 1
        }
        return NSRange(location: current == line ? start : offset, length: current == line ? offset - start : 0)
    }

    /// The change to go to from the current one: the next or previous of
    /// `starts`, wrapping around.
    static func change(after current: Int?, in starts: [Int], forward: Bool) -> Int? {
        guard !starts.isEmpty else { return nil }
        guard let current else { return forward ? 0 : starts.count - 1 }
        return forward ? (current + 1) % starts.count : (current - 1 + starts.count) % starts.count
    }
}
#endif
