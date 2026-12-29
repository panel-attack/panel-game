// Builds diffs and files for the tests, and finds the comments they add.
import { CommentFinder } from "../lib/findComments.mjs";
import { findAddedComments, findUnjudged } from "../lib/judgeComments.mjs";
import { readAddedLines } from "../lib/diffLines.mjs";
import { makeSettings } from "../lib/settings.mjs";

export const DEFAULT_SETTINGS = makeSettings({}, "README.md");
export const finder = await CommentFinder.load(DEFAULT_SETTINGS.languages);

/**
 * @param {string} path
 * @param {string} hunkHeader
 * @param {string[]} lines the hunk's lines, each starting with + or -
 * @returns {string} a diff of one file as git diff -U0 writes it
 */
export function makeDiff(path, hunkHeader, lines) {
  return [`diff --git a/${path} b/${path}`, `--- a/${path}`, `+++ b/${path}`, hunkHeader, ...lines].join("\n") + "\n";
}

/** @param {string[]} file @returns {string[]} the lines of a diff that adds each line of the file */
export function addEachLine(file) {
  return file.map((line) => `+${line}`);
}

/**
 * @param {string} path
 * @param {string[]} file
 * @returns {string} a diff that adds the whole file
 */
export function diffNewFile(path, file) {
  return makeDiff(path, `@@ -0,0 +1,${file.length} @@`, addEachLine(file));
}

/**
 * Finds the comments the diff adds, in the files given by path, or else in files of only the added lines, with blank
 * lines between them
 * @param {string} diff
 * @param {Record<string, string[]>?} files
 */
export function findAdded(diff, files = null) {
  const readFile = (path) => {
    if (files) {
      return files[path] ? files[path].join("\n") + "\n" : null;
    }
    const fileLines = [];
    const diffLines = diff.split("\n");
    const addedLines = readAddedLines(diff).get(path);
    let line = 0;
    let isInPath = false;
    for (const text of diffLines) {
      if (text.startsWith("+++ ")) {
        isInPath = text === `+++ b/${path}`;
      } else if (text.startsWith("@@ ")) {
        line = Number(text.match(/\+(\d+)/)[1]);
      } else if (isInPath && text.startsWith("+") && addedLines.has(line)) {
        while (fileLines.length < line - 1) {
          fileLines.push("");
        }
        fileLines[line - 1] = text.slice(1);
        line++;
      }
    }
    return fileLines.join("\n") + "\n";
  };
  return findAddedComments(diff, readFile, finder);
}

/** @param {string} path @param {string[]} file @returns the comments in the whole file */
export function findInFile(path, file) {
  return findAdded(diffNewFile(path, file), {[path]: file});
}

/** @param {{path: string, line: number, lines: string[], isCode: boolean}[]} comments */
export function describe(comments) {
  return comments.map((comment) => `${comment.path}:${comment.line} ${comment.lines.join(" / ")}`
    + (comment.isCode ? " (code)" : "")).join(", ");
}

/** @param {import("../lib/judgeComments.mjs").AddedComment[]} comments @param settings */
export function describeUnjudged(comments, settings = DEFAULT_SETTINGS) {
  return describe(findUnjudged(comments, new Map(), settings).map((judgment) => judgment.comment));
}
