// SPDX-License-Identifier: Apache-2.0
#if os(macOS)
public import AppKit
public import SwiftDiffHighlight
public import SwiftHighlightApple
public import SwiftHighlightEditor
import SwiftHighlight

/// Shows a diff in code editors: old and new side by side, or one unified
/// column.
///
/// Each side is highlighted by its own file's grammar. Side by side, filler
/// lines keep unchanged and replaced lines level, and the two editors
/// scroll together. The editors are read-only.
///
/// ```swift
/// let view = DiffEditorView(frame: window.contentLayoutRect)
/// view.diff = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift")
/// window.contentView = view
/// ```
@available(macOS 27, *)
@MainActor
public final class DiffEditorView: NSView {
    /// The diff to show, or `nil` for empty editors.
    public var diff: HighlightedDiff? {
        didSet {
            guard diff != oldValue else { return }
            reload()
        }
    }

    /// Whether old and new are side by side or in one column. Defaults to
    /// side by side.
    public var diffLayout: DiffLayout = .sideBySide {
        didSet {
            guard diffLayout != oldValue else { return }
            reload()
        }
    }

    /// Whether each hunk starts with a header line. Defaults to `true`.
    public var showsHunkHeaders = true {
        didSet {
            guard showsHunkHeaders != oldValue else { return }
            reload()
        }
    }

    /// The colors and font. Changed words get backgrounds from
    /// `HighlightTheme.addingDiffStyles()`.
    public var theme: HighlightTheme = .github {
        didSet {
            guard theme != oldValue else { return }
            reload()
        }
    }

    /// The editor for the old text, or the only editor in the unified
    /// layout.
    public let oldEditor: CodeEditorView

    /// The editor for the new text; hidden in the unified layout.
    public let newEditor: CodeEditorView

    /// The panes shown: old and new side by side, or the unified pane.
    public private(set) var panes: [DiffPane] = []

    private var currentChange: Int?
    private var isSyncing = false
    private var observers: [any NSObjectProtocol] = []

    /// Creates an empty diff view.
    public override init(frame frameRect: NSRect) {
        oldEditor = CodeEditorView(frame: .zero)
        newEditor = CodeEditorView(frame: .zero)
        super.init(frame: frameRect)
        for editor in [oldEditor, newEditor] {
            editor.wrapsLines = false
            addSubview(editor)
            editor.contentView.postsBoundsChangedNotifications = true
            observers.append(NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: editor.contentView,
                queue: nil
            ) { [weak self, weak editor] _ in
                MainActor.assumeIsolated {
                    guard let self, let editor else { return }
                    self.syncScrolling(from: editor)
                }
            })
        }
        reload()
    }

    /// Not supported; create diff views in code.
    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("DiffEditorView doesn't support decoding")
    }

    isolated deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public override var isFlipped: Bool { true }

    /// Places the editors: two equal columns side by side, or one.
    public override func layout() {
        super.layout()
        if diffLayout == .sideBySide {
            let width = floor((bounds.width - 1) / 2)
            oldEditor.frame = NSRect(x: 0, y: 0, width: width, height: bounds.height)
            newEditor.frame = NSRect(x: width + 1, y: 0, width: bounds.width - width - 1, height: bounds.height)
        } else {
            oldEditor.frame = bounds
        }
    }

    /// Scrolls to the next change and selects its first line, wrapping
    /// around after the last one.
    @objc public func selectNextChange(_ sender: Any?) {
        goToChange(forward: true)
    }

    /// Scrolls to the previous change and selects its first line, wrapping
    /// around before the first one.
    @objc public func selectPreviousChange(_ sender: Any?) {
        goToChange(forward: false)
    }

    private func goToChange(forward: Bool) {
        guard let pane = panes.first else { return }
        let starts = pane.changeStarts
        guard let index = DiffPaneDisplay.change(after: currentChange, in: starts, forward: forward) else { return }
        currentChange = index
        let range = DiffPaneDisplay.range(ofLine: starts[index], in: pane.text)
        oldEditor.textView.setSelectedRange(range)
        oldEditor.textView.scrollRangeToVisible(range)
        syncScrolling(from: oldEditor)
    }

    private func reload() {
        currentChange = nil
        if let diff {
            switch diffLayout {
            case .sideBySide:
                let (old, new) = DiffPresentation.sideBySide(diff, showsHunkHeaders: showsHunkHeaders)
                panes = [old, new]
            case .unified:
                panes = [DiffPresentation.unified(diff, showsHunkHeaders: showsHunkHeaders)]
            }
        } else {
            let empty = DiffPane(text: "", lines: [], lineNumberLabels: [], semanticHighlights: [], decorations: CodeLineDecorations())
            panes = diffLayout == .sideBySide ? [empty, empty] : [empty]
        }
        DiffPaneDisplay.show(panes[0], in: oldEditor, theme: theme)
        if panes.count > 1 {
            DiffPaneDisplay.show(panes[1], in: newEditor, theme: theme)
        }
        newEditor.isHidden = diffLayout != .sideBySide
        needsLayout = true
    }

    /// Scrolls the other editor to the same position.
    private func syncScrolling(from source: CodeEditorView) {
        guard diffLayout == .sideBySide, !isSyncing else { return }
        let target = source === oldEditor ? newEditor : oldEditor
        isSyncing = true
        defer { isSyncing = false }
        let origin = source.contentView.bounds.origin
        guard target.contentView.bounds.origin != origin else { return }
        target.contentView.scroll(to: origin)
        target.reflectScrolledClipView(target.contentView)
    }
}
#endif
