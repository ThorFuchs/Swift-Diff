# ``SwiftDiff``

Compare texts line by line, in Swift, on Apple platforms and Linux.

## Overview

SwiftDiff is the diff layer next to Swift-Highlight, Swift-LSP and
Swift-GitHub. It works in UTF-16 offsets and `NSRange`s, like those packages,
so diff results line up with highlighted text and editor selections without
conversion.

``TextDiff`` compares two texts line by line with the Histogram algorithm,
like `git diff --histogram`, or with Myers' algorithm for the fewest changed
lines. ``Patch`` writes, reads and applies diffs in the unified format.
Three-way merges follow the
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

### Patches

``TextDiff/unifiedDiff(oldName:newName:includesFunctionNames:)`` writes a
diff in the unified format, byte for byte as Git does. ``Patch`` reads the
output of `git diff` and `diff -u` into ``FilePatch`` values made of
``PatchHunk`` and ``PatchLine`` values.
``FilePatch/apply(to:options:)`` applies a file patch to a text, moving
hunks when the text has shifted and, with ``PatchOptions/fuzz``, ignoring
context lines at their ends. The ``PatchResult`` tells where each hunk
went; a ``PatchError`` names the hunk that doesn't apply.

The package's `swift-diff` command-line tool compares files and applies
patches with this API.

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

### Patches

- ``Patch``
- ``FilePatch``
- ``PatchHunk``
- ``PatchLine``
- ``PatchOptions``
- ``PatchResult``
- ``HunkPlacement``
- ``PatchError``

### Texts and lines

- ``DiffText``
- ``DiffLine``
- ``LineTerminator``
