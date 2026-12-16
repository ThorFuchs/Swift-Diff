// SPDX-License-Identifier: Apache-2.0
#if os(macOS) || os(iOS)
public import SwiftUI
public import SwiftDiffHighlight
public import SwiftHighlightApple

/// A SwiftUI view that shows a diff in code editors, side by side or in one
/// column.
///
/// It wraps ``DiffEditorView``. In a compact width, such as an iPhone in
/// portrait, it shows one column.
///
/// ```swift
/// DiffView(HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift"))
/// ```
@available(macOS 27, iOS 27, *)
public struct DiffView: View {
    private let diff: HighlightedDiff
    private let layout: DiffLayout
    private let showsHunkHeaders: Bool
    private let theme: HighlightTheme

    /// Creates a diff view.
    ///
    /// - Parameters:
    ///   - diff: The highlighted diff.
    ///   - layout: Side by side or one column.
    ///   - showsHunkHeaders: Whether each hunk starts with a header line.
    ///   - theme: The colors and font.
    public init(
        _ diff: HighlightedDiff,
        layout: DiffLayout = .sideBySide,
        showsHunkHeaders: Bool = true,
        theme: HighlightTheme = .github
    ) {
        self.diff = diff
        self.layout = layout
        self.showsHunkHeaders = showsHunkHeaders
        self.theme = theme
    }

    /// The diff editor.
    public var body: some View {
        DiffEditorRepresentable(diff: diff, layout: layout, showsHunkHeaders: showsHunkHeaders, theme: theme)
    }
}

@available(macOS 27, iOS 27, *)
struct DiffEditorRepresentable {
    let diff: HighlightedDiff
    let layout: DiffLayout
    let showsHunkHeaders: Bool
    let theme: HighlightTheme

    @MainActor
    func configure(_ view: DiffEditorView) {
        view.theme = theme
        view.showsHunkHeaders = showsHunkHeaders
        view.diffLayout = layout
        view.diff = diff
    }
}

#if os(macOS)
@available(macOS 27, *)
extension DiffEditorRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> DiffEditorView {
        let view = DiffEditorView(frame: .zero)
        configure(view)
        return view
    }

    func updateNSView(_ view: DiffEditorView, context: Context) {
        configure(view)
    }
}
#else
@available(iOS 27, *)
extension DiffEditorRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> DiffEditorView {
        let view = DiffEditorView(frame: .zero)
        configure(view)
        return view
    }

    func updateUIView(_ view: DiffEditorView, context: Context) {
        configure(view)
    }
}
#endif
#endif
