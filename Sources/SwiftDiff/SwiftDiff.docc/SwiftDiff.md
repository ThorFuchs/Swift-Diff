# ``SwiftDiff``

Compare texts line by line, in Swift, on Apple platforms and Linux.

## Overview

SwiftDiff is the diff layer next to Swift-Highlight, Swift-LSP and
Swift-GitHub. It works in UTF-16 offsets and `NSRange`s, like those packages,
so diff results line up with highlighted text and editor selections without
conversion.

``TextDiff`` compares two texts line by line with the Histogram algorithm,
like `git diff --histogram`, or with Myers' algorithm for the fewest changed
lines. The unified format, patches and three-way merges follow the
[plan](https://github.com/ThorFuchs/Swift-Diff/issues/1).

### Comparing texts

``TextDiff`` lists the changed lines of both texts and groups them into
``DiffHunk`` values with unchanged context lines around them. Each
``LineChange`` names its line in the old text, the new text, or both.
``DiffOptions`` chooses the ``DiffAlgorithm`` and the number of context
lines.

The changed lines are the ones Git marks for
`git diff --histogram --no-indent-heuristic`: the package's tests compare
them with Git's output for a set of fixtures. Git's indentation heuristic,
which can move a change to a different but equivalent place, isn't applied
yet.

### Lines

``DiffText`` splits a text into ``DiffLine`` values. Each line keeps its
``LineTerminator``, so a diff can rebuild the exact text, including mixed
line endings and a missing final newline.

## Topics

### Comparing texts

- ``TextDiff``
- ``DiffOptions``
- ``DiffAlgorithm``
- ``DiffHunk``
- ``LineChange``

### Texts and lines

- ``DiffText``
- ``DiffLine``
- ``LineTerminator``
