// Installs the comment check:
//   node install.mjs <repository> [folder]: copies this folder into the repository, at tools/commentCheck unless a folder
//     is named, marks it vendored in .gitattributes, and installs it there; commit the copy
//   node install.mjs: installs tree-sitter and the hooks for the repository this folder is in, once per clone
// Running it again keeps the repository's other hook steps and replaces only the comment check's.
import { execFileSync } from "node:child_process";
import { appendFileSync, chmodSync, cpSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { CommentFinder } from "./lib/findComments.mjs";
import { readSettings } from "./lib/settings.mjs";

const PACKAGE_DIRECTORY = path.dirname(fileURLToPath(import.meta.url));
const PACKAGE_FILES = ["README.md", "install.mjs", "checkComments.mjs", "package.json", "package-lock.json", ".npmrc",
  ".gitignore", "grammars", "lib", "tests"];

/** @param {string} directory @param {string[]} gitArguments @returns {string} */
function git(directory, gitArguments) {
  return execFileSync("git", ["-C", directory, ...gitArguments], {encoding: "utf8"}).trim();
}

/**
 * Copies the package into another repository and installs the copy
 * @param {string} repository
 * @param {string} folder where the copy goes, from the repository's root
 */
function copyInto(repository, folder) {
  const repositoryRoot = git(repository, ["rev-parse", "--show-toplevel"]);
  const destination = path.join(repositoryRoot, folder);
  mkdirSync(destination, {recursive: true});
  for (const file of PACKAGE_FILES) {
    cpSync(path.join(PACKAGE_DIRECTORY, file), path.join(destination, file), {recursive: true});
  }
  const attributesPath = path.join(repositoryRoot, ".gitattributes");
  const vendoredLine = `${folder.split(path.sep).join("/")}/** linguist-vendored`;
  const attributes = existsSync(attributesPath) ? readFileSync(attributesPath, "utf8") : "";
  if (!attributes.split("\n").includes(vendoredLine)) {
    appendFileSync(attributesPath, `${attributes === "" || attributes.endsWith("\n") ? "" : "\n"}${vendoredLine}\n`);
  }
  console.log(`Copied the comment check to ${destination}, marked vendored in .gitattributes`);
  execFileSync(process.execPath, [path.join(destination, "install.mjs")], {stdio: "inherit"});
}

/**
 * Puts a step in a hook in place of the line matching the pattern, which an earlier run may have written, or else after
 * the hook's first line, which names the shell
 * @param {string} hooksDirectory
 * @param {string} hook
 * @param {RegExp} pattern
 * @param {string} step
 * @param {string} purpose what the step does, for the message
 */
function setStep(hooksDirectory, hook, pattern, step, purpose) {
  const hookPath = path.join(hooksDirectory, hook);
  const lines = existsSync(hookPath) ? readFileSync(hookPath, "utf8").replace(/\n$/, "").split("\n") : ["#!/bin/sh"];
  const stepIndex = lines.findIndex((line) => pattern.test(line));
  if (stepIndex >= 0) {
    lines[stepIndex] = step;
  } else {
    lines.splice(1, 0, step);
  }
  writeFileSync(hookPath, lines.join("\n") + "\n");
  chmodSync(hookPath, 0o755);
  console.log(`${hookPath} ${purpose}`);
}

/** Installs tree-sitter and the hooks for the repository the package is in */
async function installHere() {
  const repositoryRoot = git(PACKAGE_DIRECTORY, ["rev-parse", "--show-toplevel"]);
  const relativeDirectory = path.relative(repositoryRoot, PACKAGE_DIRECTORY).split(path.sep).join("/");
  await CommentFinder.load(readSettings(repositoryRoot, `${relativeDirectory}/README.md`).languages);
  const hooksDirectory = path.resolve(repositoryRoot,
    git(repositoryRoot, ["rev-parse", "--path-format=absolute", "--git-path", "hooks"]));
  mkdirSync(hooksDirectory, {recursive: true});
  // the hooks are shared by every worktree of the clone, so each step runs the check of the branch checked out, and a
  // branch from before the check goes on without it
  const script = `commentCheck="$(git rev-parse --show-toplevel)/${relativeDirectory}/checkComments.mjs"`;
  const pattern = /checkComments[.]mjs/;
  setStep(hooksDirectory, "pre-commit", pattern,
    `${script}; [ ! -f "$commentCheck" ] || node "$commentCheck" || exit 1`, "checks that each new comment was judged");
  setStep(hooksDirectory, "post-rewrite", pattern,
    `${script}; rewritten="$(git rev-parse --git-path commentCheckRewrittenCommits)"; cat > "$rewritten"; `
    + `[ "$1" != rebase ] || [ ! -f "$commentCheck" ] || node "$commentCheck" rewritten < "$rewritten"; `
    + `exec < "$rewritten"`, "checks that each comment a rebase's commits add was judged");
}

if (process.argv[2]) {
  copyInto(process.argv[2], process.argv[3] ?? path.join("tools", "commentCheck"));
} else {
  await installHere();
}
