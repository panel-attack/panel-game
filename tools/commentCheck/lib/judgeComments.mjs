// Finds the comments a diff adds, decides which need judging, and records the ones kept.
import { readAddedLines } from "./diffLines.mjs";

/**
 * @typedef {import("./findComments.mjs").FoundComment} FoundComment
 * @typedef {import("./findComments.mjs").CommentFinder} CommentFinder
 * @typedef {import("./settings.mjs").Settings} Settings
 */

/**
 * @typedef {FoundComment & {id: string, type: string}} AddedComment a comment a change adds a line of; its id is the
 * same for the same words in the same file, wherever in it they move, and its type is what its length is set by
 */

/**
 * @typedef {object} Judgment
 * @property {AddedComment} comment
 * @property {"commentedOutCode" | "tooLong" | "unjudged"} problem what needs doing: deleting it, shortening it, or
 * deleting or keeping it
 * @property {number?} mostLines for a comment too long, the most lines of words it may have
 * @property {string[]} kinds the kinds it can be kept as
 */

export const KEEPABLE_KINDS = ["fileHeader", "classDoc", "functionDoc", "propertyDoc", "outsideConstraint"];

// Returns a hex hash of the text's UTF-8 bytes, the same the check's earlier Lua version gave, so comments kept with it
// stay kept
/** @param {string} text */
function hash(text) {
  let first = 5381;
  let second = 0;
  for (const byte of Buffer.from(text, "utf8")) {
    first = (first * 33 + byte) % 4294967296;
    second = (second * 31 + byte) % 65536;
  }
  return first.toString(16).padStart(8, "0") + second.toString(16).padStart(4, "0");
}

/** @param {FoundComment} comment @returns {AddedComment} */
function identify(comment) {
  const words = comment.lines.map((line) => line.trimStart()).join("\n");
  return {...comment, id: hash(`${comment.path}\n${words}`),
    type: comment.docType ?? (comment.isAtFileStart ? "fileHeader" : "comment")};
}

/**
 * Returns the comments the diff adds a line of, each whole, other than directives such as annotations
 * @param {string} diff the output of git diff -U0
 * @param {(path: string) => string?} readFile the text of a file after the change, null when it can't be read
 * @param {CommentFinder} finder
 * @returns {AddedComment[]}
 */
export function findAddedComments(diff, readFile, finder) {
  const added = [];
  for (const [path, addedLines] of readAddedLines(diff)) {
    if (addedLines.size === 0 || !finder.findLanguage(path, "")) {
      continue;
    }
    const text = readFile(path);
    if (text === null) {
      throw new Error(`comments: can't read ${path} to find its comments`);
    }
    for (const comment of finder.findComments(path, text)) {
      if (comment.lines.some((_, index) => addedLines.has(comment.line + index))) {
        added.push(identify(comment));
      }
    }
  }
  return added;
}

/** @param {AddedComment} comment @returns {string[]} the kinds the comment can be kept as */
export function findKeepableKinds(comment) {
  if (comment.docType) {
    return [comment.docType, "outsideConstraint"];
  }
  return comment.isAtFileStart ? ["fileHeader", "outsideConstraint"] : ["outsideConstraint"];
}

/**
 * @param {AddedComment} comment
 * @param {Settings} settings
 * @returns {Judgment?} what needs doing about the comment before someone keeps it, null when it passes on its own
 */
export function judgeComment(comment, settings) {
  const length = settings.findLength(comment.language, comment.type);
  const kinds = findKeepableKinds(comment);
  if (comment.isCode) {
    return {comment, problem: "commentedOutCode", mostLines: null, kinds: []};
  } else if (comment.textLineCount > 0 && comment.textLineCount <= length.passUpTo) {
    return null;
  } else if (length.keepUpTo !== null && comment.textLineCount > length.keepUpTo) {
    return {comment, problem: "tooLong", mostLines: length.keepUpTo, kinds: []};
  }
  return {comment, problem: "unjudged", mostLines: null, kinds};
}

/**
 * @param {AddedComment} comment
 * @param {string} kind
 * @param {string?} reason why the comment is necessary: how the project would suffer if it were removed
 * @param {Settings} settings
 * @returns {string?} why the comment can't be kept as the kind with the reason, null when it can
 */
export function findKeepProblem(comment, kind, reason, settings) {
  const judgment = judgeComment(comment, settings);
  if (!KEEPABLE_KINDS.includes(kind)) {
    return `${settings.rulesDocument} keeps no ${kind}: name one of ${KEEPABLE_KINDS.join(", ")}`;
  } else if (judgment?.problem === "commentedOutCode") {
    return "commented-out code is none of them: delete it, or make what it turns on a debug setting";
  } else if (judgment?.problem === "tooLong") {
    return `a ${comment.type} in ${comment.language} is ${judgment.mostLines} lines or fewer: shorten it`;
  } else if (!findKeepableKinds(comment).includes(kind)) {
    if (kind === "fileHeader") {
      return "a file header is the file's first comment, under nothing but directives such as a #! line";
    }
    return `it isn't a ${kind}: keep it as one of ${findKeepableKinds(comment).join(", ")}`;
  } else if (!reason || !/\S/.test(reason)) {
    return "give the reason the comment is necessary: what a reader would get wrong without it, and how the project "
      + "would suffer if it were removed. If removing it would hurt nothing, delete it";
  }
  return null;
}

/**
 * @param {AddedComment} comment
 * @param {string} kind one the comment can be kept as
 * @param {string} reason
 * @returns {string} the line that records the comment as kept, for the file readVerdicts reads
 */
export function formatVerdict(comment, kind, reason) {
  return `${comment.id}\t${comment.path}\t${kind}\t${reason.replace(/\s+/g, " ")}\n`;
}

/**
 * @param {string} text lines formatVerdict made
 * @returns {Map<string, string>} the kind each kept comment's id was kept as, for the ones kept with a reason
 */
export function readVerdicts(text) {
  const keptKinds = new Map();
  for (const line of text.split("\n")) {
    const [, id, kind, reason] = line.match(/^([0-9a-f]+)\t[^\t]*\t([^\t]*)\t(.*)$/) ?? [];
    if (id && KEEPABLE_KINDS.includes(kind) && /\S/.test(reason)) {
      keptKinds.set(id, kind);
    }
  }
  return keptKinds;
}

/**
 * @param {AddedComment[]} comments
 * @param {Map<string, string>} keptKinds from readVerdicts
 * @param {Settings} settings
 * @returns {Judgment[]} what needs doing about each comment that neither passes on its own nor was kept
 */
export function findUnjudged(comments, keptKinds, settings) {
  const unjudged = [];
  for (const comment of comments) {
    const judgment = judgeComment(comment, settings);
    const keptKind = keptKinds.get(comment.id);
    const isKept = judgment?.problem === "unjudged" && keptKind !== undefined && judgment.kinds.includes(keptKind);
    if (judgment && !isKept) {
      unjudged.push(judgment);
    }
  }
  return unjudged;
}
