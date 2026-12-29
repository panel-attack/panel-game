import assert from "node:assert/strict";
import { test } from "node:test";
import { CommentFinder } from "../lib/findComments.mjs";
import { findKeepProblem } from "../lib/judgeComments.mjs";
import { makeSettings } from "../lib/settings.mjs";
import { describeUnjudged, findInFile } from "./helpers.mjs";

const FIVE_LINE_DOC = ["/// One", "/// two", "/// three", "/// four", "/// five", "func sow() {}"];
const LICENSE_HEADER = ["// Copyright the garden's authors", "// Licensed under the MIT license", "import Foundation"];

test("a language's lengths override the defaults for all languages, which override the built-in ones", () => {
  const settings = makeSettings({lengths: {
    default: {functionDoc: {passUpTo: 4, keepUpTo: 6}, comment: {passUpTo: 1}},
    swift: {functionDoc: {passUpTo: 5}},
  }}, "README.md");
  assert.deepEqual(settings.findLength("swift", "functionDoc"), {passUpTo: 5, keepUpTo: 6});
  assert.deepEqual(settings.findLength("c", "functionDoc"), {passUpTo: 4, keepUpTo: 6});
  assert.deepEqual(settings.findLength("lua", "comment"), {passUpTo: 1, keepUpTo: null});
  assert.deepEqual(settings.findLength("lua", "classDoc"), {passUpTo: 3, keepUpTo: 3});
});

test("lengths decide which comments pass and which are too long to keep", () => {
  const comments = findInFile("Sources/Garden.swift", FIVE_LINE_DOC);
  const longerDocs = makeSettings({lengths: {swift: {functionDoc: {passUpTo: 5, keepUpTo: 8}}}}, "README.md");
  assert.equal(describeUnjudged(comments), "Sources/Garden.swift:1 /// One / /// two / /// three / /// four / /// five");
  assert.equal(describeUnjudged(comments, longerDocs), "");
  const keptLonger = makeSettings({lengths: {swift: {functionDoc: {passUpTo: 3, keepUpTo: null}}}}, "README.md");
  assert.equal(findKeepProblem(comments[0], "functionDoc", "says what it sows", keptLonger), null);
  assert.match(findKeepProblem(comments[0], "functionDoc", "says what it sows", makeSettings({}, "README.md")),
    /a functionDoc in swift is 3 lines or fewer/);
});

test("a repository can let license headers pass", () => {
  const comments = findInFile("Sources/Garden.swift", LICENSE_HEADER);
  const settings = makeSettings({lengths: {default: {fileHeader: {passUpTo: 2}}}}, "README.md");
  assert.equal(describeUnjudged(comments, settings), "");
  assert.notEqual(describeUnjudged(comments), "");
});

test("only the languages the settings name are checked", async () => {
  const settings = makeSettings({languages: ["lua"]}, "README.md");
  const luaOnly = await CommentFinder.load(settings.languages);
  assert.deepEqual(luaOnly.findComments("Sources/Garden.swift", FIVE_LINE_DOC.join("\n")), []);
  assert.equal(luaOnly.findComments("garden.lua", "-- the beds\nlocal beds = 1\n").length, 1);
});

test("the rules document the settings name is the one messages send people to", () => {
  const settings = makeSettings({rulesDocument: "docs/comments.md"}, "README.md");
  const comments = findInFile("Sources/Garden.swift", FIVE_LINE_DOC);
  assert.match(findKeepProblem(comments[0], "remark", "says what it sows", settings), /^docs\/comments\.md keeps no/);
});

test("settings that are wrong say what is wrong", () => {
  const cases = [
    [[], /isn't an object/],
    [{rules: "x"}, /rules isn't a setting/],
    [{rulesDocument: 1}, /rulesDocument isn't a path/],
    [{languages: ["kotlin"]}, /languages isn't a list of languages/],
    [{lengths: {kotlin: {}}}, /lengths\.kotlin isn't a language/],
    [{lengths: {swift: {methodDoc: {}}}}, /lengths\.swift\.methodDoc isn't a comment type/],
    [{lengths: {swift: {functionDoc: 3}}}, /lengths\.swift\.functionDoc isn't an object/],
    [{lengths: {swift: {functionDoc: {most: 3}}}}, /most isn't one of passUpTo, keepUpTo/],
    [{lengths: {swift: {functionDoc: {passUpTo: -1}}}}, /passUpTo isn't a count of lines$/],
    [{lengths: {swift: {functionDoc: {passUpTo: null}}}}, /passUpTo isn't a count of lines$/],
    [{lengths: {swift: {functionDoc: {keepUpTo: 1.5}}}}, /keepUpTo isn't a count of lines or null/],
  ];
  for (const [settings, message] of cases) {
    assert.throws(() => makeSettings(settings, "README.md"), message, JSON.stringify(settings));
  }
});
