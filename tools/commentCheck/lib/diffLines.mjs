// Reads the lines a git diff -U0 adds.

/**
 * Returns the lines the diff adds, by file, from the repository's root
 * @param {string} diff the output of git diff -U0
 * @returns {Map<string, Set<number>>} each changed file's added lines, in the file after the change, counted from 1
 */
export function readAddedLines(diff) {
  const addedLinesByPath = new Map();
  let addedLines = null;
  let line = 0;
  // a file's --- and +++ lines come between its diff line and its first hunk; past that, a line starting with them is a
  // removed or added line, such as a removed comment
  let isInFileHeader = false;
  for (const text of diff.split("\n")) {
    if (text.startsWith("diff ")) {
      isInFileHeader = true;
      addedLines = null;
    } else if (isInFileHeader && text.startsWith("+++ ")) {
      const path = text.match(/^\+\+\+ b\/(.+)$/)?.[1];
      if (path) {
        addedLines = addedLinesByPath.get(path) ?? new Set();
        addedLinesByPath.set(path, addedLines);
      }
    } else if (text.startsWith("@@ ")) {
      isInFileHeader = false;
      line = Number(text.match(/^@@ -\d+(?:,\d+)? \+(\d+)/)?.[1]);
    } else if (isInFileHeader) {
      continue;
    } else if (text.startsWith("+")) {
      addedLines?.add(line);
      line++;
    } else if (text.startsWith(" ")) {
      line++;
    }
  }
  return addedLinesByPath;
}
