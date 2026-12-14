# Changelog

## Unreleased

- **Package skeleton.** The `SwiftDiff` library for macOS 15, iOS 18 and
  Linux, with CI on Linux (x86_64, arm64, Thread Sanitizer), macOS 27 and
  the iOS Simulator, and DocC that fails on undocumented public symbols.
- **Lines.** `DiffText` splits a text into `DiffLine` values with UTF-16
  ranges. Each line keeps its `LineTerminator` (LF, CRLF or CR), so the
  lines rebuild the exact text, including mixed line endings and a missing
  final newline. `lineIndex(containing:)` finds the line of a UTF-16 offset.
