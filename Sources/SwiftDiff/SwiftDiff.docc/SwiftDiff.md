# ``SwiftDiff``

Compare texts line by line, in Swift, on Apple platforms and Linux.

## Overview

SwiftDiff is the diff layer next to Swift-Highlight, Swift-LSP and
Swift-GitHub. It works in UTF-16 offsets and `NSRange`s, like those packages,
so diff results line up with highlighted text and editor selections without
conversion.

This first version splits texts into lines. Line diffs with the Histogram and
Myers algorithms, the unified format, patches and three-way merges follow
the [plan](https://github.com/ThorFuchs/Swift-Diff/issues/1).

### Lines

``DiffText`` splits a text into ``DiffLine`` values. Each line keeps its
``LineTerminator``, so a diff can rebuild the exact text, including mixed
line endings and a missing final newline.

## Topics

### Texts and lines

- ``DiffText``
- ``DiffLine``
- ``LineTerminator``
