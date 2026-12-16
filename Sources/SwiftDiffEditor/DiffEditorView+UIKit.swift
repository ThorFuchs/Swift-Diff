// SPDX-License-Identifier: Apache-2.0
#if os(iOS)
public import UIKit
public import SwiftDiffHighlight
public import SwiftHighlightApple
public import SwiftHighlightEditor
import SwiftHighlight

/// Shows a diff in code editors: old and new side by side, or one unified
/// column.
///
/// Each side is highlighted by its own file's grammar. Side by side, filler
/// lines keep unchanged and replaced lines level, and the two editors
/// scroll together. In a compact width, such as an iPhone in portrait, the
/// view shows the unified layout. The editors are read-only.
@available(iOS 27, *)
@MainActor
public final class DiffEditorView: UIView {
    /// The diff to show, or `nil` for empty editors.
    public var diff: HighlightedDiff? {
        didSet {
            guard diff != oldValue else { return }
            reload()
        }
    }

    /// Whether old and new are side by side or in one column. Defaults to
    /// side by side; a compact width shows one column anyway.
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

    /// The layout shown: ``diffLayout``, or unified in a compact width.
    public private(set) var shownLayout: DiffLayout = .sideBySide

    private var currentChange: Int?
    private var isSyncing = false
    private var observations: [NSKeyValueObservation] = []

    /// Creates an empty diff view.
    public override init(frame: CGRect) {
        oldEditor = CodeEditorView(frame: .zero)
        newEditor = CodeEditorView(frame: .zero)
        super.init(frame: frame)
        for editor in [oldEditor, newEditor] {
            editor.wrapsLines = false
            addSubview(editor)
        }
        observations = [
            oldEditor.textView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.syncScrolling(fromOld: true) }
            },
            newEditor.textView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.syncScrolling(fromOld: false) }
            },
        ]
        reload()
    }

    /// Not supported; create diff views in code.
    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("DiffEditorView doesn't support decoding")
    }

    /// Places the editors and switches to one column in a compact width.
    public override func layoutSubviews() {
        super.layoutSubviews()
        let layout = effectiveLayout
        if layout != shownLayout {
            reload()
        }
        if shownLayout == .sideBySide {
            let width = floor((bounds.width - 1) / 2)
            oldEditor.frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
            newEditor.frame = CGRect(x: width + 1, y: 0, width: bounds.width - width - 1, height: bounds.height)
        } else {
            oldEditor.frame = bounds
        }
    }

    /// Scrolls to the next change and selects its first line, wrapping
    /// around after the last one.
    public func selectNextChange() {
        goToChange(forward: true)
    }

    /// Scrolls to the previous change and selects its first line, wrapping
    /// around before the first one.
    public func selectPreviousChange() {
        goToChange(forward: false)
    }

    private var effectiveLayout: DiffLayout {
        traitCollection.horizontalSizeClass == .compact ? .unified : diffLayout
    }

    private func goToChange(forward: Bool) {
        guard let pane = panes.first else { return }
        let starts = pane.changeStarts
        guard let index = DiffPaneDisplay.change(after: currentChange, in: starts, forward: forward) else { return }
        currentChange = index
        let range = DiffPaneDisplay.range(ofLine: starts[index], in: pane.text)
        oldEditor.textView.selectedRange = range
        oldEditor.textView.scrollRangeToVisible(range)
        syncScrolling(fromOld: true)
    }

    private func reload() {
        currentChange = nil
        shownLayout = effectiveLayout
        if let diff {
            switch shownLayout {
            case .sideBySide:
                let (old, new) = DiffPresentation.sideBySide(diff, showsHunkHeaders: showsHunkHeaders)
                panes = [old, new]
            case .unified:
                panes = [DiffPresentation.unified(diff, showsHunkHeaders: showsHunkHeaders)]
            }
        } else {
            let empty = DiffPane(text: "", lines: [], lineNumberLabels: [], semanticHighlights: [], decorations: CodeLineDecorations())
            panes = shownLayout == .sideBySide ? [empty, empty] : [empty]
        }
        DiffPaneDisplay.show(panes[0], in: oldEditor, theme: theme)
        if panes.count > 1 {
            DiffPaneDisplay.show(panes[1], in: newEditor, theme: theme)
        }
        newEditor.isHidden = shownLayout != .sideBySide
        setNeedsLayout()
    }

    /// Scrolls the other editor to the same position.
    private func syncScrolling(fromOld: Bool) {
        guard shownLayout == .sideBySide, !isSyncing else { return }
        let source = fromOld ? oldEditor.textView : newEditor.textView
        let target = fromOld ? newEditor.textView : oldEditor.textView
        guard target.contentOffset != source.contentOffset else { return }
        isSyncing = true
        defer { isSyncing = false }
        target.setContentOffset(source.contentOffset, animated: false)
    }
}
#endif
