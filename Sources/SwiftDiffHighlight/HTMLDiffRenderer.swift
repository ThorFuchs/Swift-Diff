// SPDX-License-Identifier: Apache-2.0
internal import Foundation
public import SwiftHighlight
internal import SwiftHighlightHTML

/// Renders a ``HighlightedDiff`` as an HTML table, unified or side by side.
///
/// Code is escaped and highlighted by `HTMLHighlightRenderer`, so tokens get
/// the same `hljs-` scope classes and role classes as other Swift-Highlight
/// HTML. Rows and cells get classes with the renderer's ``classPrefix``
/// (`diff-` by default):
///
/// - The table is `diff-table`, plus `diff-unified` or `diff-side-by-side`.
/// - Each row is `diff-hunk-header`, `diff-context`, `diff-deleted`,
///   `diff-inserted` or `diff-modified`.
/// - Line number cells are `diff-number` with a `data-line-number`
///   attribute, so CSS draws the numbers and copying the code leaves them
///   out. Code cells are `diff-code`.
/// - Each cell of a line is also `diff-deleted`, `diff-inserted` or
///   `diff-context`, and empty cells beside a deleted or inserted line are
///   `diff-empty`.
/// - Changed words within a line are `<span class="diff-change">`.
///
/// `stylesheet(palette:classPrefix:roleClassPrefix:)` writes the matching
/// CSS, with line and word backgrounds from the palette's `addition` and
/// `deletion` styles.
///
/// ```swift
/// let diff = HighlightedDiff(diff: TextDiff(old: old, new: new), language: "swift")
/// let renderer = HTMLDiffRenderer()
/// let table = try renderer.render(diff, layout: .sideBySide)
/// let css = try HTMLDiffRenderer.stylesheet(palette: .githubLight)
/// ```
public struct HTMLDiffRenderer: Sendable {
    /// The prefix of the table, row and cell classes, such as `diff-`. It
    /// may contain ASCII letters, digits, hyphens and underscores.
    public var classPrefix: String

    /// The prefix of token role classes, such as `code-` for
    /// `code-keyword`, or `nil` for scope classes only.
    public var roleClassPrefix: String?

    /// Creates a renderer.
    ///
    /// - Parameters:
    ///   - classPrefix: The prefix of the table, row and cell classes.
    ///   - roleClassPrefix: The prefix of token role classes, or `nil` for
    ///     `hljs-` scope classes only. A palette stylesheet styles tokens by
    ///     their role classes.
    public init(classPrefix: String = "diff-", roleClassPrefix: String? = "code-") {
        self.classPrefix = classPrefix
        self.roleClassPrefix = roleClassPrefix
    }

    /// Renders the diff as a `<table>` element.
    ///
    /// An empty diff renders an empty table.
    ///
    /// - Parameters:
    ///   - diff: The highlighted diff.
    ///   - layout: Whether to show one column or old and new side by side.
    /// - Returns: The table's HTML.
    /// - Throws: `HTMLHighlightRenderer.RenderError` for an invalid class
    ///   prefix or a text that contains NUL.
    public func render(_ diff: HighlightedDiff, layout: DiffLayout = .unified) throws -> String {
        let p = try Self.validated(classPrefix)
        let code = roleClassPrefix.map { HTMLHighlightRenderer(roleClassPrefix: $0) } ?? HTMLHighlightRenderer()
        let rows = diff.rows(layout: layout)
        let numberWidth = String(max(diff.diff.old.lines.count, diff.diff.new.lines.count, 1)).count
        let layoutClass = layout == .unified ? "unified" : "side-by-side"
        var html = "<table class=\"\(p)table \(p)\(layoutClass)\">"
        let numberColumn = "<col class=\"\(p)number-column\" style=\"width: \(numberWidth + 2)ch\">"
        switch layout {
        case .unified:
            html += "<colgroup>\(numberColumn)\(numberColumn)<col></colgroup>"
        case .sideBySide:
            html += "<colgroup>\(numberColumn)<col>\(numberColumn)<col></colgroup>"
        }
        html += "<tbody>"
        for row in rows {
            let rowClass: String
            switch row.kind {
            case .hunkHeader: rowClass = "hunk-header"
            case .context: rowClass = "context"
            case .deleted: rowClass = "deleted"
            case .inserted: rowClass = "inserted"
            case .modified: rowClass = "modified"
            }
            html += "<tr class=\"\(p)\(rowClass)\">"
            if row.kind == .hunkHeader {
                let header = row.hunkIndex < diff.hunkHeaders.count ? diff.hunkHeaders[row.hunkIndex] : ""
                let span = layout == .unified ? 3 : 4
                let text = try code.render(header, tokens: [])
                html += "<td class=\"\(p)code\" colspan=\"\(span)\">\(text)</td></tr>"
                continue
            }
            switch layout {
            case .unified:
                let state = row.kind == .deleted ? "deleted" : row.kind == .inserted ? "inserted" : "context"
                html += number(row.old, state: state, prefix: p)
                html += number(row.new, state: state, prefix: p)
                if let line = row.new ?? row.old {
                    html += try cell(line, state: state, prefix: p, code: code)
                } else {
                    html += "<td class=\"\(p)code \(p)\(state)\"></td>"
                }
            case .sideBySide:
                for (line, changed) in [(row.old, "deleted"), (row.new, "inserted")] {
                    let state = row.kind == .context ? "context" : line == nil ? "empty" : changed
                    html += number(line, state: state, prefix: p)
                    if let line {
                        html += try cell(line, state: state, prefix: p, code: code)
                    } else {
                        html += "<td class=\"\(p)code \(p)\(state)\"></td>"
                    }
                }
            }
            html += "</tr>"
        }
        return html + "</tbody></table>"
    }

    /// Renders a complete HTML document that shows the diff.
    ///
    /// The document has the stylesheet for `palette` and a heading with the
    /// title. Use it for a page of its own; to put a diff into an existing
    /// page, use ``render(_:layout:)`` and
    /// `stylesheet(palette:classPrefix:roleClassPrefix:)`.
    ///
    /// - Parameters:
    ///   - diff: The highlighted diff.
    ///   - layout: Whether to show one column or old and new side by side.
    ///   - title: The document's title, such as the file names.
    ///   - palette: The colors for the light and dark appearance.
    /// - Returns: The HTML document.
    /// - Throws: The errors of ``render(_:layout:)``.
    public func document(
        _ diff: HighlightedDiff,
        layout: DiffLayout = .unified,
        title: String,
        palette: AdaptiveCodePalette = AdaptiveCodePalette(light: .githubLight, dark: .githubDark)
    ) throws -> String {
        let escapedTitle = try HTMLHighlightRenderer().render(title, tokens: [])
        let table = try render(diff, layout: layout)
        let css = try Self.stylesheet(palette: palette, classPrefix: classPrefix, roleClassPrefix: roleClassPrefix ?? "code-")
        let page = "body { margin: 0; padding: 1rem; font-family: -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif; background-color: \(palette.light.background.hex); color: \(palette.light.foreground.hex); }\n"
            + "h1 { font-size: 1rem; font-weight: 600; margin: 0 0 0.75rem; }\n"
            + "@media (prefers-color-scheme: dark) {\n  body { background-color: \(palette.dark.background.hex); color: \(palette.dark.foreground.hex); }\n}\n"
        return """
            <!DOCTYPE html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta name="color-scheme" content="light dark">
            <title>\(escapedTitle)</title>
            <style>
            \(page)\(css)</style>
            </head>
            <body>
            <h1>\(escapedTitle)</h1>
            \(table)
            </body>
            </html>

            """
    }

    /// CSS for diff tables with one palette.
    ///
    /// The rules style tokens by role, like `CodePalette.stylesheet`, lay out
    /// the table, draw line numbers and `+` and `-` markers, and tint lines
    /// and changed words with the palette's `addition` and `deletion`
    /// styles.
    ///
    /// - Parameters:
    ///   - palette: The colors.
    ///   - classPrefix: The ``classPrefix`` used when rendering.
    ///   - roleClassPrefix: The ``roleClassPrefix`` used when rendering.
    /// - Returns: CSS rules, one per line.
    /// - Throws: `HTMLHighlightRenderer.RenderError.invalidClass` for an
    ///   invalid prefix.
    public static func stylesheet(palette: CodePalette, classPrefix: String = "diff-", roleClassPrefix: String = "code-") throws -> String {
        let p = try validated(classPrefix)
        let table = ".\(p)table"
        return try palette.stylesheet(roleClassPrefix: roleClassPrefix, containerSelector: table)
            + layoutRules(prefix: p).joined(separator: "\n") + "\n"
            + colorRules(palette, prefix: p).joined(separator: "\n") + "\n"
    }

    /// CSS for diff tables that follows the system's light or dark
    /// appearance.
    ///
    /// - Parameters:
    ///   - palette: The light and dark colors.
    ///   - classPrefix: The ``classPrefix`` used when rendering.
    ///   - roleClassPrefix: The ``roleClassPrefix`` used when rendering.
    /// - Returns: CSS rules, with the dark colors in a
    ///   `prefers-color-scheme: dark` media query.
    /// - Throws: `HTMLHighlightRenderer.RenderError.invalidClass` for an
    ///   invalid prefix.
    public static func stylesheet(palette: AdaptiveCodePalette, classPrefix: String = "diff-", roleClassPrefix: String = "code-") throws -> String {
        let p = try validated(classPrefix)
        let table = ".\(p)table"
        let dark = colorRules(palette.dark, prefix: p).map { "  " + $0 }
        return try palette.stylesheet(roleClassPrefix: roleClassPrefix, containerSelector: table)
            + layoutRules(prefix: p).joined(separator: "\n") + "\n"
            + colorRules(palette.light, prefix: p).joined(separator: "\n") + "\n"
            + "@media (prefers-color-scheme: dark) {\n" + dark.joined(separator: "\n") + "\n}\n"
    }

    // MARK: Cells

    private func number(_ line: DiffRowLine?, state: String, prefix p: String) -> String {
        guard let line else { return "<td class=\"\(p)number \(p)\(state)\"></td>" }
        return "<td class=\"\(p)number \(p)\(state)\" data-line-number=\"\(line.index + 1)\"></td>"
    }

    private func cell(_ line: DiffRowLine, state: String, prefix p: String, code: HTMLHighlightRenderer) throws -> String {
        "<td class=\"\(p)code \(p)\(state)\">" + (try highlighted(line, prefix: p, code: code)) + "</td>"
    }

    /// The line's code, with changed parts wrapped in change spans.
    private func highlighted(_ line: DiffRowLine, prefix p: String, code: HTMLHighlightRenderer) throws -> String {
        let text = line.text as NSString
        // Cut the line where changed parts start and end.
        var cuts: [(location: Int, isChanged: Bool)] = []
        var position = 0
        for change in line.changedRanges {
            let lower = max(change.location, position)
            let upper = min(NSMaxRange(change), text.length)
            guard upper > lower else { continue }
            if lower > position { cuts.append((position, false)) }
            cuts.append((lower, true))
            position = upper
        }
        if position < text.length || cuts.isEmpty { cuts.append((position, false)) }
        var html = ""
        for (index, cut) in cuts.enumerated() {
            let end = index + 1 < cuts.count ? cuts[index + 1].location : text.length
            let segment = NSRange(location: cut.location, length: end - cut.location)
            let tokens = line.tokens.compactMap { token -> HighlightToken? in
                let lower = max(token.range.location, segment.location)
                let upper = min(NSMaxRange(token.range), NSMaxRange(segment))
                guard upper > lower else { return nil }
                return HighlightToken(range: NSRange(location: lower - segment.location, length: upper - lower), scopes: token.scopes)
            }
            let fragment = try code.render(text.substring(with: segment), tokens: tokens)
            html += cut.isChanged ? "<span class=\"\(p)change\">\(fragment)</span>" : fragment
        }
        return html
    }

    // MARK: Stylesheets

    private static func layoutRules(prefix p: String) -> [String] {
        let table = ".\(p)table"
        return [
            "\(table) { border-collapse: collapse; width: 100%; table-layout: fixed; font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 12px; line-height: 1.5; tab-size: 4; }",
            "\(table) td { padding: 0 0.5em; vertical-align: top; }",
            "\(table) .\(p)number { text-align: right; opacity: 0.6; white-space: nowrap; user-select: none; -webkit-user-select: none; }",
            "\(table) .\(p)number::before { content: attr(data-line-number); }",
            "\(table) .\(p)code { white-space: pre-wrap; overflow-wrap: anywhere; padding-left: 2.5ch; text-indent: -1.5ch; }",
            "\(table) .\(p)code::before { display: inline-block; width: 1.5ch; text-indent: 0; content: \" \"; user-select: none; -webkit-user-select: none; }",
            "\(table) .\(p)code.\(p)deleted::before { content: \"-\"; }",
            "\(table) .\(p)code.\(p)inserted::before { content: \"+\"; }",
            "\(table) .\(p)hunk-header .\(p)code { padding-top: 0.25em; padding-bottom: 0.25em; opacity: 0.7; }",
            "\(table) .\(p)hunk-header .\(p)code::before { content: \"\"; }",
            "\(table).\(p)side-by-side .\(p)code + .\(p)number { border-left: 1px solid color-mix(in srgb, currentColor 15%, transparent); }",
            "\(table) .\(p)change { border-radius: 2px; }",
        ]
    }

    private static func colorRules(_ palette: CodePalette, prefix p: String) -> [String] {
        let table = ".\(p)table"
        let addition = palette.roles[.addition]
        let deletion = palette.roles[.deletion]
        let added = addition?.color ?? CodeColor(rgb: 0x2EA043)
        let removed = deletion?.color ?? CodeColor(rgb: 0xF85149)
        let addedLine = addition?.background.map { css($0) } ?? css(added, alpha: 0.15)
        let removedLine = deletion?.background.map { css($0) } ?? css(removed, alpha: 0.15)
        return [
            "\(table) .\(p)hunk-header td { background-color: color-mix(in srgb, currentColor 6%, transparent); }",
            "\(table) td.\(p)deleted { background-color: \(removedLine); }",
            "\(table) td.\(p)inserted { background-color: \(addedLine); }",
            "\(table) td.\(p)empty { background-color: color-mix(in srgb, currentColor 4%, transparent); }",
            "\(table) .\(p)deleted .\(p)change { background-color: \(css(removed, alpha: 0.3)); }",
            "\(table) .\(p)inserted .\(p)change { background-color: \(css(added, alpha: 0.3)); }",
        ]
    }

    private static func css(_ color: CodeColor) -> String {
        color.hex
    }

    private static func css(_ color: CodeColor, alpha: Double) -> String {
        let value = (alpha * Double(color.alpha) / 255 * 1000).rounded() / 1000
        return "rgba(\(color.red), \(color.green), \(color.blue), \(value))"
    }

    private static func validated(_ prefix: String) throws -> String {
        guard !prefix.isEmpty, prefix.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }) else { throw HTMLHighlightRenderer.RenderError.invalidClass(prefix) }
        return prefix
    }
}
