// Refuses a commit that adds a comment nobody judged. The hooks install.mjs installs run it:
//   node <this folder>/checkComments.mjs: lists the staged change's unjudged comments
//   node <this folder>/checkComments.mjs keep [--in <commit>] <id> <kind> "<reason>": keeps one
//   node <this folder>/checkComments.mjs rewritten < <old and new commits>: lists those of the commits a rebase made
import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { CommentFinder } from "./lib/findComments.mjs";
import { findAddedComments, findKeepProblem, findUnjudged, formatVerdict, readVerdicts } from "./lib/judgeComments.mjs";
import { listExtensions } from "./lib/languages.mjs";
import { readSettings } from "./lib/settings.mjs";

/** @typedef {import("./lib/judgeComments.mjs").AddedComment} AddedComment */
/** @typedef {import("./lib/judgeComments.mjs").Judgment} Judgment */

const EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904";

/** @param {string[]} gitArguments @returns {string} what git prints */
function git(gitArguments) {
  return execFileSync("git", gitArguments, {encoding: "utf8", maxBuffer: 1 << 30});
}

const repositoryRoot = git(["rev-parse", "--show-toplevel"]).trim();
process.chdir(repositoryRoot);
const packageDirectory = path.relative(repositoryRoot, path.dirname(fileURLToPath(import.meta.url))) || ".";
const gitDirectory = git(["rev-parse", "--path-format=absolute", "--git-common-dir"]).trim();
const verdictsPath = path.join(gitDirectory, "keptComments");
const settings = readSettings(repositoryRoot, `${packageDirectory}/README.md`);
const keepCommand = `node ${packageDirectory}/checkComments.mjs keep`;

/**
 * @param {string[]} compared what git diff compares, such as --cached or two commits
 * @returns {string} the diff of the files whose comments are checked, less those .gitattributes marks as vendored or
 * generated
 */
function diffCheckedFiles(compared) {
  return git(["diff", ...compared, "-U0", "-M", "--diff-filter=AMR", "--",
    ...listExtensions(settings.languages).map((extension) => `*.${extension}`),
    ":(exclude,attr:linguist-vendored)", ":(exclude,attr:linguist-generated)"]);
}

/** @param {string} source worktree, or a git object prefix such as : for the staged files or <commit>: for a commit's */
function makeFileReader(source) {
  return (/** @type {string} */ filePath) => {
    if (source === "worktree") {
      return existsSync(filePath) ? readFileSync(filePath, "utf8") : null;
    }
    try {
      return git(["show", `${source}${filePath}`]);
    } catch {
      return null;
    }
  };
}

/** @returns {Map<string, string>} */
function readKeptKinds() {
  return readVerdicts(existsSync(verdictsPath) ? readFileSync(verdictsPath, "utf8") : "");
}

/**
 * @param {Judgment[]} unjudged
 * @param {string} keep the command that keeps one of them
 * @returns {string} what to tell whoever commits about each comment
 */
function describeUnjudged(unjudged, keep) {
  const lines = [];
  for (const {comment, problem, mostLines, kinds} of unjudged) {
    lines.push(`${comment.path}:${comment.line}`, ...comment.lines.map((line) => `    ${line}`));
    if (problem === "commentedOutCode") {
      lines.push("  is commented-out code, which git keeps once it is deleted");
    } else if (problem === "tooLong") {
      lines.push(`  is a ${comment.type} of ${comment.textLineCount} lines: shorten it to ${mostLines} or fewer`);
    } else {
      lines.push(`  keep it: ${keep} ${comment.id} <${kinds.join("|")}> "<how the project would suffer if this `
        + "comment were removed>\"");
    }
  }
  return lines.join("\n") + "\n";
}

/**
 * @param {CommentFinder} finder
 * @param {string[]} compared what git diff compares
 * @param {string} source where the changed files are read, as makeFileReader takes it
 * @returns {AddedComment[]}
 */
function findChangeComments(finder, compared, source) {
  return findAddedComments(diffCheckedFiles(compared), makeFileReader(source), finder);
}

/** @param {CommentFinder} finder @returns {number} the exit code: 1 when any comment the staged change adds is unjudged */
function checkStagedChange(finder) {
  const unjudged = findUnjudged(findChangeComments(finder, ["--cached"], ":"), readKeptKinds(), settings);
  if (unjudged.length === 0) {
    return 0;
  }
  process.stderr.write(describeUnjudged(unjudged, keepCommand));
  process.stderr.write(`comments: ${unjudged.length} new comments aren't judged yet. Delete each one, moving what it says `
    + `into a name, the commit message or an issue, or keep it as ${settings.rulesDocument} says, with the command `
    + "under it, naming its kind and the reason it is necessary: what a reader would get wrong without it. Or commit "
    + "with --no-verify to skip the check\n");
  return 1;
}

/**
 * Keeps one comment the change or commit adds
 * @param {CommentFinder} finder
 * @param {string[]} keepArguments [--in <commit>] <id> <kind> <reason>
 * @returns {number} the exit code
 */
function keepComment(finder, keepArguments) {
  const commit = keepArguments[0] === "--in" ? keepArguments[1] : null;
  const [id = "", kind = "", reason = ""] = commit ? keepArguments.slice(2) : keepArguments;
  const comments = commit ? findChangeComments(finder, [findParent(commit), commit], `${commit}:`)
    : findChangeComments(finder, ["HEAD"], "worktree");
  const comment = comments.find((candidate) => candidate.id === id);
  if (!comment) {
    process.stderr.write(`No comment this change adds has the id ${id}\n`);
    return 1;
  }
  const problem = findKeepProblem(comment, kind, reason, settings);
  if (problem) {
    process.stderr.write(`Not kept: ${problem}\n`);
    return 1;
  }
  appendFileSync(verdictsPath, formatVerdict(comment, kind, reason));
  process.stdout.write(`Kept ${comment.path}:${comment.line}\n`);
  return 0;
}

/** @param {string} commit @returns {string} its first parent, or the empty tree for a root commit */
function findParent(commit) {
  try {
    return git(["rev-parse", "--verify", "--quiet", `${commit}^`]).trim();
  } catch {
    return EMPTY_TREE;
  }
}

/**
 * Lists the unjudged comments of the commits a rebase made, as post-rewrite gets them on standard input
 * @param {CommentFinder} finder
 * @returns {number} the exit code, 0 as the rebase is already done
 */
function checkRewrittenCommits(finder) {
  const keptKinds = readKeptKinds();
  let isAnyUnjudged = false;
  for (const line of readFileSync(0, "utf8").split("\n")) {
    const commit = line.split(" ")[1];
    if (!commit) {
      continue;
    }
    const comments = findChangeComments(finder, [findParent(commit), commit], `${commit}:`);
    const unjudged = findUnjudged(comments, keptKinds, settings);
    if (unjudged.length > 0) {
      const subject = git(["log", "-1", "--format=%h %s", commit]).trim();
      process.stderr.write(`The commit ${subject} adds comments nobody judged:\n`);
      process.stderr.write(describeUnjudged(unjudged, `${keepCommand} --in ${commit}`));
      isAnyUnjudged = true;
    }
  }
  if (isAnyUnjudged) {
    process.stderr.write(`comments: the rebase is done, but judge each comment above as ${settings.rulesDocument} `
      + "says: amend its commit to delete it, or keep it with the command under it, naming its kind\n");
  }
  return 0;
}

const [command, ...commandArguments] = process.argv.slice(2);
if (command === undefined && existsSync(git(["rev-parse", "--git-path", "MERGE_HEAD"]).trim())) {
  process.stdout.write("comments: not checked, as a merge brings comments its own commits added\n");
  process.exit(0);
}
let finder;
try {
  finder = await CommentFinder.load(settings.languages);
} catch (error) {
  process.stderr.write(`comments: couldn't load tree-sitter: ${error.message}\nRun node ${packageDirectory}/install.mjs `
    + "to see why, or commit with --no-verify\n");
  process.exit(2);
}
if (command === "keep") {
  process.exitCode = keepComment(finder, commandArguments);
} else if (command === "rewritten") {
  process.exitCode = checkRewrittenCommits(finder);
} else if (command === undefined) {
  process.exitCode = checkStagedChange(finder);
} else {
  process.stderr.write(`comments: no command ${command}; use keep or rewritten, or nothing to check the staged change\n`);
  process.exitCode = 2;
}
