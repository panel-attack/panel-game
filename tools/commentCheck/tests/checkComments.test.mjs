import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const CHECK_COMMENTS = fileURLToPath(new URL("../checkComments.mjs", import.meta.url));
const ISOLATED_GIT = {...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1",
  GIT_AUTHOR_NAME: "Tester", GIT_AUTHOR_EMAIL: "tester@example.com", GIT_COMMITTER_NAME: "Tester",
  GIT_COMMITTER_EMAIL: "tester@example.com"};
const repositories = [];

after(() => {
  for (const repository of repositories) {
    rmSync(repository, {recursive: true, force: true});
  }
});

/** @returns {string} a new repository with one empty commit */
function makeRepository() {
  const repository = mkdtempSync(path.join(tmpdir(), "commentCheck-"));
  repositories.push(repository);
  git(repository, ["init", "--quiet", "--initial-branch=main"]);
  git(repository, ["commit", "--quiet", "--allow-empty", "-m", "Start"]);
  return repository;
}

/** @param {string} repository @param {string[]} gitArguments @returns {string} what git prints */
function git(repository, gitArguments) {
  const result = spawnSync("git", gitArguments, {cwd: repository, env: ISOLATED_GIT, encoding: "utf8"});
  assert.equal(result.status, 0, result.stderr);
  return result.stdout;
}

/** @param {string} repository @param {Record<string, string>} files contents by path, staged */
function stage(repository, files) {
  for (const [filePath, text] of Object.entries(files)) {
    mkdirSync(path.dirname(path.join(repository, filePath)), {recursive: true});
    writeFileSync(path.join(repository, filePath), text);
    git(repository, ["add", filePath]);
  }
}

/**
 * @param {string} repository
 * @param {string[]} commandArguments
 * @param {string} input standard input
 * @returns {{status: number?, stdout: string, stderr: string}}
 */
function checkComments(repository, commandArguments = [], input = "") {
  return spawnSync("node", [CHECK_COMMENTS, ...commandArguments],
    {cwd: repository, env: ISOLATED_GIT, encoding: "utf8", input});
}

/** @param {string} stderr @returns {string} the id in the first keep command the check printed */
function findKeptId(stderr) {
  return stderr.match(/checkComments\.mjs keep (?:--in \w+ )?([0-9a-f]{12}) /)[1];
}

test("a staged comment nobody judged stops the commit until someone keeps it", () => {
  const repository = makeRepository();
  stage(repository, {"src/garden.lua": "local beds = 1\n-- the beds\nlocal seeds = 2\n"});
  const refused = checkComments(repository);
  assert.equal(refused.status, 1);
  assert.match(refused.stderr, /src\/garden\.lua:2\n {4}-- the beds\n {2}keep it: node .*checkComments\.mjs keep/);
  const id = findKeptId(refused.stderr);
  assert.equal(checkComments(repository, ["keep", id, "fileHeader", "names the beds"]).status, 1);
  const kept = checkComments(repository, ["keep", id, "outsideConstraint", "the engine reads beds before seeds"]);
  assert.equal(kept.status, 0, kept.stderr);
  assert.equal(checkComments(repository).status, 0);
});

test("commented-out code can't be kept", () => {
  const repository = makeRepository();
  stage(repository, {"src/garden.c": "int beds;\n// beds = count_beds(garden);\nint seeds;\n"});
  const refused = checkComments(repository);
  assert.match(refused.stderr, /is commented-out code/);
  assert.doesNotMatch(refused.stderr, /keep it:/);
});

test("files .gitattributes marks as vendored or generated, and languages left out, aren't checked", () => {
  const repository = makeRepository();
  stage(repository, {
    ".gitattributes": "vendor/** linguist-vendored\nsrc/parser.c linguist-generated\n",
    ".commentCheck.json": "{\"languages\": [\"lua\", \"c\"]}\n",
    "vendor/lib.lua": "-- the library\nlocal lib = 1\n", "src/parser.c": "/* the tables */\nint tables;\n",
    "Sources/Garden.swift": "// the beds\nlet beds = 1\n", "src/garden.c": "/* the seeds */\nint seeds;\n",
  });
  const result = checkComments(repository);
  assert.equal(result.status, 1);
  assert.deepEqual(result.stderr.match(/^\S+:\d+$/gm), ["src/garden.c:1"]);
});

test("the settings' rules document is the one the refusal names", () => {
  const repository = makeRepository();
  stage(repository, {
    ".commentCheck.json": "{\"rulesDocument\": \"docs/comments.md\"}\n", "build.sh": "x=1\n# the build\ny=2\n",
  });
  assert.match(checkComments(repository).stderr, /keep it as docs\/comments\.md says/);
});

test("a merge isn't checked", () => {
  const repository = makeRepository();
  stage(repository, {"src/garden.lua": "local beds = 1\n-- the beds\nlocal seeds = 2\n"});
  writeFileSync(path.join(repository, ".git", "MERGE_HEAD"), git(repository, ["rev-parse", "HEAD"]));
  const result = checkComments(repository);
  assert.equal(result.status, 0);
  assert.match(result.stdout, /not checked/);
});

test("comments a rebase brings are listed, and can be kept in their commit", () => {
  const repository = makeRepository();
  stage(repository, {"src/garden.py": "beds = 1\n# the beds\nseeds = 2\n"});
  git(repository, ["commit", "--quiet", "--no-verify", "-m", "Add the beds"]);
  const commit = git(repository, ["rev-parse", "HEAD"]).trim();
  const rewritten = `${"0".repeat(40)} ${commit}\n`;
  const listed = checkComments(repository, ["rewritten"], rewritten);
  assert.equal(listed.status, 0);
  assert.match(listed.stderr, /Add the beds adds comments nobody judged/);
  assert.match(listed.stderr, new RegExp(`keep --in ${commit} `));
  const id = findKeptId(listed.stderr);
  const kept = checkComments(repository, ["keep", "--in", commit, id, "outsideConstraint", "the importer counts beds"]);
  assert.equal(kept.status, 0, kept.stderr);
  assert.equal(checkComments(repository, ["rewritten"], rewritten).stderr, "");
});
