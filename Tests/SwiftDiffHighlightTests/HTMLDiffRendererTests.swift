// SPDX-License-Identifier: Apache-2.0
import Foundation
import SwiftDiff
import SwiftDiffHighlight
import SwiftHighlight
import SwiftHighlightHTML
import Testing

@Suite("HTML diff renderer")
struct HTMLDiffRendererTests {
    @Test("A unified table has a row per line")
    func unified() throws {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\nb\n", new: "a\nc\n"), language: nil)
        let html = try HTMLDiffRenderer().render(diff)
        let expected = "<table class=\"diff-table diff-unified\">"
            + "<colgroup><col class=\"diff-number-column\" style=\"width: 3ch\"><col class=\"diff-number-column\" style=\"width: 3ch\"><col></colgroup><tbody>"
            + "<tr class=\"diff-hunk-header\"><td class=\"diff-code\" colspan=\"3\">@@ -1,2 +1,2 @@</td></tr>"
            + "<tr class=\"diff-context\"><td class=\"diff-number diff-context\" data-line-number=\"1\"></td>"
            + "<td class=\"diff-number diff-context\" data-line-number=\"1\"></td><td class=\"diff-code diff-context\">a</td></tr>"
            + "<tr class=\"diff-deleted\"><td class=\"diff-number diff-deleted\" data-line-number=\"2\"></td>"
            + "<td class=\"diff-number diff-deleted\"></td><td class=\"diff-code diff-deleted\"><span class=\"diff-change\">b</span></td></tr>"
            + "<tr class=\"diff-inserted\"><td class=\"diff-number diff-inserted\"></td>"
            + "<td class=\"diff-number diff-inserted\" data-line-number=\"2\"></td><td class=\"diff-code diff-inserted\"><span class=\"diff-change\">c</span></td></tr>"
            + "</tbody></table>"
        #expect(html == expected)
    }

    @Test("A side-by-side table leaves the missing side empty")
    func sideBySide() throws {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\nb\nc\n", new: "a\nB\n"), language: nil)
        let html = try HTMLDiffRenderer().render(diff, layout: .sideBySide)
        #expect(html.hasPrefix("<table class=\"diff-table diff-side-by-side\"><colgroup>"))
        #expect(html.contains("<td class=\"diff-code\" colspan=\"4\">@@ -1,3 +1,2 @@</td>"))
        #expect(html.contains(
            "<tr class=\"diff-modified\"><td class=\"diff-number diff-deleted\" data-line-number=\"2\"></td>"
                + "<td class=\"diff-code diff-deleted\"><span class=\"diff-change\">b</span></td>"
                + "<td class=\"diff-number diff-inserted\" data-line-number=\"2\"></td>"
                + "<td class=\"diff-code diff-inserted\"><span class=\"diff-change\">B</span></td></tr>"
        ))
        #expect(html.contains(
            "<tr class=\"diff-deleted\"><td class=\"diff-number diff-deleted\" data-line-number=\"3\"></td>"
                + "<td class=\"diff-code diff-deleted\"><span class=\"diff-change\">c</span></td>"
                + "<td class=\"diff-number diff-empty\"></td><td class=\"diff-code diff-empty\"></td></tr>"
        ))
    }

    @Test("Code is highlighted and escaped")
    func highlighting() throws {
        let diff = HighlightedDiff(diff: TextDiff(old: "let a = b < c\n", new: "let a = b > c\n"), language: "swift")
        let html = try HTMLDiffRenderer().render(diff)
        #expect(html.contains("<span class=\"hljs-keyword code-keyword\">let</span>"))
        #expect(html.contains("&lt;"))
        #expect(html.contains("&gt;"))
        #expect(!html.contains(" < "))

        let scopesOnly = try HTMLDiffRenderer(roleClassPrefix: nil).render(diff)
        #expect(scopesOnly.contains("<span class=\"hljs-keyword\">let</span>"))
    }

    @Test("A token that crosses a changed word is split, not broken")
    func nestedSpans() throws {
        let diff = HighlightedDiff(diff: TextDiff(old: "let s = \"one two\"\n", new: "let s = \"one six\"\n"), language: "swift")
        let html = try HTMLDiffRenderer().render(diff)
        // The string token closes before the change span opens and reopens
        // inside it, so every element is well-formed.
        #expect(html.contains("<span class=\"diff-change\"><span class=\"hljs-string code-string\">six</span></span>"))
        #expect(html.components(separatedBy: "<span").count == html.components(separatedBy: "</span>").count)
    }

    @Test("Custom prefixes are used and checked")
    func prefixes() throws {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\n", new: "b\n"), language: nil)
        let html = try HTMLDiffRenderer(classPrefix: "d_", roleClassPrefix: "r-").render(diff)
        #expect(html.hasPrefix("<table class=\"d_table d_unified\">"))
        #expect(throws: HTMLHighlightRenderer.RenderError.invalidClass("bad prefix")) {
            try HTMLDiffRenderer(classPrefix: "bad prefix").render(diff)
        }
        #expect(throws: HTMLHighlightRenderer.RenderError.self) {
            try HTMLDiffRenderer.stylesheet(palette: .githubLight, classPrefix: "")
        }
    }

    @Test("A text with NUL can't be rendered")
    func nul() {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\u{0}\n", new: "b\n"), language: nil)
        #expect(throws: HTMLHighlightRenderer.RenderError.nullCharacter) {
            try HTMLDiffRenderer().render(diff)
        }
    }

    @Test("The stylesheet takes line colors from the palette")
    func stylesheet() throws {
        let css = try HTMLDiffRenderer.stylesheet(palette: .githubLight)
        #expect(css.contains(".diff-table td.diff-inserted { background-color: #f0fff4; }"))
        #expect(css.contains(".diff-table td.diff-deleted { background-color: #ffeef0; }"))
        #expect(css.contains(".diff-table .diff-inserted .diff-change { background-color: rgba(34, 134, 58, 0.3); }"))
        #expect(css.contains(".diff-table .code-keyword {"))
        #expect(css.contains(".diff-table .diff-code.diff-deleted::before { content: \"-\"; }"))

        let adaptive = try HTMLDiffRenderer.stylesheet(palette: AdaptiveCodePalette(light: .githubLight, dark: .githubDark))
        #expect(adaptive.contains("@media (prefers-color-scheme: dark) {"))
        #expect(adaptive.contains("  .diff-table td.diff-inserted { background-color: #033a16; }"))
    }

    @Test("Without addition and deletion styles, lines get green and red")
    func fallbackColors() throws {
        let palette = CodePalette(name: "Plain", isDark: false, foreground: CodeColor(rgb: 0x000000), background: CodeColor(rgb: 0xFFFFFF), roles: [:])
        let css = try HTMLDiffRenderer.stylesheet(palette: palette)
        #expect(css.contains(".diff-table td.diff-inserted { background-color: rgba(46, 160, 67, 0.15); }"))
        #expect(css.contains(".diff-table td.diff-deleted { background-color: rgba(248, 81, 73, 0.15); }"))
    }

    @Test("A document has a title, a stylesheet and the table")
    func document() throws {
        let diff = HighlightedDiff(diff: TextDiff(old: "a\n", new: "b\n"), language: nil)
        let html = try HTMLDiffRenderer().document(diff, title: "old <1> → new")
        #expect(html.hasPrefix("<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">"))
        #expect(html.contains("<title>old &lt;1&gt; → new</title>"))
        #expect(html.contains("<h1>old &lt;1&gt; → new</h1>"))
        #expect(html.contains("<style>\n"))
        #expect(html.contains("<table class=\"diff-table diff-unified\">"))
        #expect(html.hasSuffix("</body>\n</html>\n"))
    }
}
