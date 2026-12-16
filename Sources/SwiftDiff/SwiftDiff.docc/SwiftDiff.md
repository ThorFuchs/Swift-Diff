# ``SwiftDiff``

Compare texts line by line, in Swift, on Apple platforms and Linux.

## Overview

SwiftDiff is the diff layer next to Swift-Highlight, Swift-LSP and
Swift-GitHub. It works in UTF-16 offsets and `NSRange`s, like those packages,
so diff results line up with highlighted text and editor selections without
conversion.

``TextDiff`` compares two texts line by line with the Histogram algorithm,
like `git diff --histogram`, or with Myers' algorithm for the fewest changed
lines. ``Patch`` writes, reads and applies diffs in the unified format, and
``TextMerge`` merges two sides of a common base.

### Comparing texts

``TextDiff`` lists the changed lines of both texts and groups them into
``DiffHunk`` values with unchanged context lines around them. Each
``LineChange`` names its line in the old text, the new text, or both.
``DiffOptions`` chooses the ``DiffAlgorithm`` and the number of context
lines.

The changed lines are the ones Git marks for `git diff --histogram`,
including Git's indentation heuristic, which places ambiguous changes where
their edges fit the code's indentation; ``DiffOptions/indentHeuristic``
turns it off, like `--no-indent-heuristic`. The package's tests compare
both with Git's output for a set of fixtures.
``DiffOptions/ignoredWhitespace`` makes lines that differ only in white
space count as equal, with the same choices as Git, from
``IgnoredWhitespace/carriageReturnAtEndOfLine`` to ``IgnoredWhitespace/all``.

### Changes against a base

- ``TextChange``

### Inline differences

``TextDiff/inlineDiffs(granularity:)`` compares the words or characters of
replaced lines and returns ``InlineDiff`` values with the UTF-16 ranges that
changed, so an editor can highlight them within the changed lines. The
``InlineGranularity`` chooses between words and characters.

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

### Merging texts

``TextMerge`` combines two texts that both started from a common base, as
`git merge-file` does. Its ``MergeRegion`` values take lines from our side,
their side, or name a ``MergeConflict`` where both changed the same lines.
`text` writes conflict markers in a ``ConflictStyle``, and
`text(resolving:)` resolves conflicts with
a ``ConflictResolution``. ``MergeOptions`` sets the algorithm, the marker
size and the labels.

### Lines

``DiffText`` splits a text into ``DiffLine`` values. Each line keeps its
``LineTerminator``, so a diff can rebuild the exact text, including mixed
line endings and a missing final newline.

## Topics

### Comparing texts

- ``TextDiff``
- ``DiffOptions``
- ``DiffAlgorithm``
- ``IgnoredWhitespace``
- ``DiffHunk``
- ``LineChange``

### Changes against a base

- ``TextChange``

### Inline differences

- ``InlineDiff``
- ``InlineGranularity``

### Patches

- ``Patch``
- ``FilePatch``
- ``PatchHunk``
- ``PatchLine``
- ``PatchOptions``
- ``PatchResult``
- ``HunkPlacement``
- ``PatchError``

### Merging texts

- ``TextMerge``
- ``MergeOptions``
- ``ConflictStyle``
- ``ConflictResolution``
- ``MergeRegion``
- ``MergeConflict``

### Texts and lines

- ``DiffText``
- ``DiffLine``
- ``LineTerminator``
