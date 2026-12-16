// SPDX-License-Identifier: Apache-2.0
#if os(macOS)
import AppKit
import SwiftUI
import SwiftDiff
import SwiftDiffHighlight
@testable import SwiftDiffEditor
import SwiftHighlight
import SwiftHighlightApple
import SwiftHighlightEditor
import Testing

@Suite("Diff editor")
@MainActor
struct DiffEditorTests {
    @Test func showsPanesSideBySideOrUnified() {
        guard #available(macOS 27, *) else { return }
        DiffEditorScenarios().showsPanesSideBySideOrUnified()
    }

    @Test func scrollsBothSidesTogether() {
        guard #available(macOS 27, *) else { return }
        DiffEditorScenarios().scrollsBothSidesTogether()
    }

    @Test func movesBetweenChanges() {
        guard #available(macOS 27, *) else { return }
        DiffEditorScenarios().movesBetweenChanges()
    }

    @Test func changeBarsFollowEditsAndRevert() async throws {
        guard #available(macOS 27, *) else { return }
        try await DiffEditorScenarios().changeBarsFollowEditsAndRevert()
    }

    @Test func swiftUIViewHostsTheEditor() {
        guard #available(macOS 27, *) else { return }
        DiffEditorScenarios().swiftUIViewHostsTheEditor()
    }

    @Test func themeGetsChangeBackgrounds() {
        guard #available(macOS 27, *) else { return }
        let theme = HighlightTheme.github.addingDiffStyles()
        #expect(theme.style(forScope: DiffPresentation.deletedChangeScope)?.background != nil)
        #expect(theme.style(forScope: DiffPresentation.insertedChangeScope)?.background != nil)
    }
}

@available(macOS 27, *)
@MainActor
struct DiffEditorScenarios {
    private func makeView(width: CGFloat = 800, height: CGFloat = 300) -> (NSWindow, DiffEditorView) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let view = DiffEditorView(frame: window.contentLayoutRect)
        window.contentView = view
        return (window, view)
    }

    private func layout(_ view: DiffEditorView) {
        view.layoutSubtreeIfNeeded()
        for editor in [view.oldEditor, view.newEditor] {
            editor.layoutSubtreeIfNeeded()
            editor.textView.textLayoutManager?.textViewportLayoutController.layoutViewport()
        }
    }

    func showsPanesSideBySideOrUnified() {
        let (window, view) = makeView()
        defer { window.close() }
        view.diff = HighlightedDiff(diff: TextDiff(old: "let a = 1\nlet b = 2\n", new: "let a = 1\nlet b = 3\nlet c = 4\n"), language: "swift")
        layout(view)
        #expect(view.panes.count == 2)
        #expect(view.oldEditor.textView.string == view.panes[0].text)
        #expect(view.newEditor.textView.string == view.panes[1].text)
        #expect(view.newEditor.lineNumberLabels == view.panes[1].lineNumberLabels)
        #expect(view.oldEditor.textView.lineDecorations == view.panes[0].decorations)
        #expect(!view.oldEditor.textView.isEditable)
        #expect(!view.newEditor.isHidden)
        #expect(view.oldEditor.frame.maxX <= view.newEditor.frame.minX)

        view.diffLayout = .unified
        layout(view)
        #expect(view.panes.count == 1)
        #expect(view.newEditor.isHidden)
        #expect(view.oldEditor.frame == view.bounds)
        #expect(view.oldEditor.textView.string == view.panes[0].text)

        view.diff = nil
        #expect(view.oldEditor.textView.string.isEmpty)
    }

    func scrollsBothSidesTogether() {
        let (window, view) = makeView()
        defer { window.close() }
        let old = (1...300).map { "let value\($0) = \($0)\n" }.joined()
        let new = old.replacingOccurrences(of: "value150 = 150", with: "value150 = 0")
        view.diff = HighlightedDiff(diff: TextDiff(old: old, new: new, options: DiffOptions(contextLines: 300)), language: "swift")
        layout(view)
        view.oldEditor.contentView.scroll(to: NSPoint(x: 0, y: 400))
        view.oldEditor.reflectScrolledClipView(view.oldEditor.contentView)
        #expect(view.newEditor.contentView.bounds.origin.y == 400)
        view.newEditor.contentView.scroll(to: NSPoint(x: 0, y: 120))
        #expect(view.oldEditor.contentView.bounds.origin.y == 120)
    }

    func movesBetweenChanges() {
        let (window, view) = makeView()
        defer { window.close() }
        view.showsHunkHeaders = false
        view.diff = HighlightedDiff(diff: TextDiff(old: "a\nb\nc\nd\ne\n", new: "a\nB\nc\nd\nE\n", options: DiffOptions(contextLines: 10)), language: nil)
        layout(view)
        #expect(view.panes[0].changeStarts == [1, 4])
        view.selectNextChange(nil)
        #expect(view.oldEditor.textView.selectedRange() == NSRange(location: 2, length: 1))
        view.selectNextChange(nil)
        #expect(view.oldEditor.textView.selectedRange() == NSRange(location: 8, length: 1))
        view.selectNextChange(nil)
        #expect(view.oldEditor.textView.selectedRange() == NSRange(location: 2, length: 1))
        view.selectPreviousChange(nil)
        #expect(view.oldEditor.textView.selectedRange() == NSRange(location: 8, length: 1))
    }

    func changeBarsFollowEditsAndRevert() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let editor = CodeEditorView(frame: window.contentLayoutRect)
        window.contentView = editor
        let textView = editor.textView
        textView.string = "a\nB\nc\nd\n"
        let bars = ChangeBarController(textView: textView, baseText: "a\nb\nc\n")
        #expect(bars.changes.map(\.kind) == [.modified, .added])
        #expect(textView.lineDecorations.diffMarkers == [2: .changed, 4: .added])

        // Typing updates the bars after the delay.
        bars.delay = .milliseconds(10)
        var edits = 0
        let observation = textView.addEditObserver { _, _ in edits += 1 }
        defer { observation.cancel() }
        textView.insertText("", replacementRange: NSRange(location: 0, length: 2))
        #expect(textView.string == "B\nc\nd\n")
        #expect(edits == 1)
        let deadline = ContinuousClock.now + .seconds(5)
        while textView.lineDecorations.diffMarkers[4] != nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        // "a" and "b" became "B"; "d" is new.
        #expect(textView.lineDecorations.diffMarkers == [1: .changed, 3: .added])
        #expect(textView.lineDecorations.deletions.isEmpty)

        // Deleting a line leaves a deletion mark.
        bars.baseText = "B\nx\nc\nd\n"
        #expect(textView.lineDecorations.deletions == [2])
        #expect(textView.lineDecorations.diffMarkers.isEmpty)
        bars.baseText = "a\nb\nc\n"

        // Moving between changes selects their first lines.
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        #expect(bars.selectNextChange()?.kind == .added)
        #expect(textView.selectedRange() == NSRange(location: 4, length: 1))

        // Reverting restores the base's lines.
        let added = try #require(bars.change(atLine: 2))
        bars.revert(added)
        #expect(textView.string == "B\nc\n")
        let modified = try #require(bars.change(atLine: 0))
        bars.revert(modified)
        #expect(textView.string == "a\nb\nc\n")
        #expect(bars.changes.isEmpty)
        #expect(textView.lineDecorations.diffMarkers.isEmpty && textView.lineDecorations.deletions.isEmpty)

        bars.baseText = "x\n"
        #expect(!bars.changes.isEmpty)
    }

    func swiftUIViewHostsTheEditor() {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\n", new: "b\n"), language: nil)
        let host = NSHostingView(rootView: DiffView(diff, layout: .unified).frame(width: 600, height: 200))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width > 0)
    }
}
#endif
