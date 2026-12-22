import assert from "node:assert/strict";
import { test } from "node:test";
import { findKeepProblem, findUnjudged, formatVerdict, readVerdicts } from "../lib/judgeComments.mjs";
import { DEFAULT_SETTINGS, describe, describeUnjudged, findAdded, findInFile, makeDiff } from "./helpers.mjs";

test("each run of comment lines is one comment", () => {
  const comments = findAdded(makeDiff("src/scene.lua", "@@ -40,0 +41,5 @@", [
    "+  -- drawn after the panels,", "+  -- so the overlay covers them", "+  self:addOverlay()", "+  -- a second one",
    "+  self:load()",
  ]));
  assert.equal(describe(comments), "src/scene.lua:41 -- drawn after the panels, / -- so the overlay covers them, "
    + "src/scene.lua:44 -- a second one");
});

test("a comment after code is found, but not two dashes in a string", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -1,0 +1,3 @@", [
    "+local x = 1 -- one more than none", "+local separator = \"--\" .. '--'", "+local path = \"a\\\"--b\"",
  ]));
  assert.equal(describe(comments), "src/game.lua:1 -- one more than none");
});

test("annotations are not comments", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -1,0 +1,4 @@", [
    "+---@param scene Scene", "+---@return boolean", "+local value = settings.get(key) --[[@as boolean]]",
    "+---@diagnostic disable-next-line: undefined-global",
  ]));
  assert.equal(describe(comments), "");
});

test("commented-out code is marked", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -1,0 +1,8 @@", [
    "+  -- self:addOverlay()", "+  x = 1", "+  -- if isPaused then", "+  x = 2", "+  -- local scene = app.stack:top()",
    "+  x = 3", "+  -- return the scene, or nil when none is open", "+  x = 4",
  ]));
  assert.equal(describe(comments), "src/game.lua:1 -- self:addOverlay() (code), src/game.lua:3 -- if isPaused then (code), "
    + "src/game.lua:5 -- local scene = app.stack:top() (code), src/game.lua:7 -- return the scene, or nil when none is open");
});

test("a block comment over several lines is one comment", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -1,0 +1,4 @@", [
    "+--[[ the first line", "+the second line", "+]]", "+local x = 1",
  ]));
  assert.equal(describe(comments), "src/game.lua:1 --[[ the first line / the second line / ]]");
});

test("a comment keeps its id when it moves, but not when its words or file change", () => {
  const comment = "-- the café's engine calls this before the first frame";
  const before = findAdded(makeDiff("src/menu.lua", "@@ -1,0 +1,1 @@", [`+${comment}`]))[0];
  const moved = findAdded(makeDiff("src/menu.lua", "@@ -80,0 +81,1 @@", [`+    ${comment}`]))[0];
  const reworded = findAdded(makeDiff("src/menu.lua", "@@ -1,0 +1,1 @@", [`+${comment} drawn`]))[0];
  const otherFile = findAdded(makeDiff("src/other.lua", "@@ -1,0 +1,1 @@", [`+${comment}`]))[0];
  assert.equal(before.id, "a51f547a5125", "the id the check's Lua version gave, so kept comments stay kept");
  assert.equal(moved.id, before.id);
  assert.notEqual(reworded.id, before.id);
  assert.notEqual(otherFile.id, before.id);
});

test("only comments without a verdict are unjudged", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -1,0 +1,3 @@", [
    "+-- the engine calls this before the first frame", "+x = 1", "+-- drawn last, so the overlay covers the panels",
  ]));
  const verdicts = readVerdicts(formatVerdict(comments[0], "outsideConstraint", "the engine's call order"));
  const unjudged = findUnjudged(comments, verdicts, DEFAULT_SETTINGS).map((judgment) => judgment.comment);
  assert.equal(describe(unjudged), "src/game.lua:3 -- drawn last, so the overlay covers the panels");
});

test("commented-out code can't be kept", () => {
  const comments = findAdded(makeDiff("src/main.lua", "@@ -1,0 +1,2 @@", [
    "+-- uncommented to profile", "+--require(\"profiler\").start(\"all\", \"profile.log\")",
  ]));
  assert.ok(comments[0].isCode);
  assert.ok(findKeepProblem(comments[0], "outsideConstraint", "the profiler is turned on in code", DEFAULT_SETTINGS));
});

test("a kept comment is a kind it can be, with a reason", () => {
  const [comment] = findAdded(makeDiff("src/game.lua", "@@ -1,0 +5 @@", ["+-- the engine calls this first"]));
  const reason = "the engine's call order isn't in our code";
  assert.ok(findKeepProblem(comment, "useful", reason, DEFAULT_SETTINGS));
  assert.ok(findKeepProblem(comment, "classDoc", reason, DEFAULT_SETTINGS));
  assert.ok(findKeepProblem(comment, "functionDoc", reason, DEFAULT_SETTINGS));
  assert.ok(findKeepProblem(comment, "outsideConstraint", null, DEFAULT_SETTINGS));
  assert.ok(findKeepProblem(comment, "outsideConstraint", " ", DEFAULT_SETTINGS));
  assert.equal(findKeepProblem(comment, "outsideConstraint", reason, DEFAULT_SETTINGS), null);
  const isKeptBy = (verdict) => findUnjudged([comment], readVerdicts(verdict), DEFAULT_SETTINGS).length === 0;
  assert.ok(isKeptBy(formatVerdict(comment, "outsideConstraint", reason)));
  assert.ok(!isKeptBy(`${comment.id}\tsrc/game.lua\t${reason}\n`));
  assert.ok(!isKeptBy(`${comment.id}\tsrc/game.lua\tfunctionDoc\t${reason}\n`));
  assert.ok(!isKeptBy(`${comment.id}\tsrc/game.lua\toutsideConstraint\t\n`));
});

test("a file header is the file's first comment", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -0,0 +1,3 @@", ["+-- Runs the game", "+local x = 1", "+-- the x"]));
  assert.equal(findKeepProblem(comments[0], "fileHeader", "how to run it", DEFAULT_SETTINGS), null);
  assert.ok(findKeepProblem(comments[1], "fileHeader", "how to run it", DEFAULT_SETTINGS));
});

test("removed comments are not new comments", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -3,2 +3,2 @@", [
    "--- the old words", "-local x = 1", "+-- the new words", "+local x = 2",
  ]));
  assert.equal(describe(comments), "src/game.lua:3 -- the new words");
});

test("class and function docs of three lines or fewer pass, and longer ones can't be kept", () => {
  const comments = findInFile("src/board.lua", [
    "-- Draws the board", "---@class Board", "local Board = class(function(self) end)", "",
    "-- Returns the panel at the row and column,", "-- nil past the board's edge", "---@param row integer",
    "function Board:getPanel(row, column) end", "", "-- Clears the board", "local function clear() end", "",
    "-- Draws the board's panels,", "-- then its cursor,", "-- then its garbage", "function Board:draw() end", "",
    "-- One comment", "-- over", "-- four", "-- lines", "function Board:update() end",
  ]);
  const unjudged = findUnjudged(comments, new Map(), DEFAULT_SETTINGS);
  assert.equal(describe(unjudged.map((judgment) => judgment.comment)),
    "src/board.lua:18 -- One comment / -- over / -- four / -- lines");
  assert.equal(unjudged[0].problem, "tooLong");
  assert.equal(unjudged[0].comment.docType, "functionDoc");
  assert.equal(comments[0].docType, "classDoc");
  assert.ok(findKeepProblem(unjudged[0].comment, "outsideConstraint", "the engine calls update", DEFAULT_SETTINGS));
});

test("a doc's blank lines don't count toward its length", () => {
  const comments = findInFile("src/board.lua", ["-- Draws the board.", "--", "-- Panels first, then the cursor.",
    "function draw() end"]);
  assert.equal(comments[0].textLineCount, 2);
  assert.equal(describeUnjudged(comments), "");
});

test("a doc added above an unchanged function passes", () => {
  const file = ["local x = 1", "-- Returns x", "local function getX()", "  return x", "end"];
  const comments = findAdded(makeDiff("src/game.lua", "@@ -1,0 +2 @@", ["+-- Returns x"]), {"src/game.lua": file});
  assert.equal(describeUnjudged(comments), "");
});

test("comments that aren't docs are asked about", () => {
  const comments = findInFile("src/game.lua", [
    "-- the gap under the title", "local GAP = 12", "local y = 1 -- the top row", "-- Draws the board", "",
    "function draw() end",
  ]);
  assert.equal(findUnjudged(comments, new Map(), DEFAULT_SETTINGS).length, 3);
});

test("a comment changed in part is judged whole", () => {
  const file = ["-- Returns the panel at the row and column,", "-- nil past the board's edge", "local panel = 1"];
  const partly = findAdded(makeDiff("src/board.lua", "@@ -2 +2 @@", ["--- nil past the edge", `+${file[1]}`]),
    {"src/board.lua": file});
  const whole = findAdded(makeDiff("src/board.lua", "@@ -0,0 +1,2 @@", [`+${file[0]}`, `+${file[1]}`]),
    {"src/board.lua": file});
  assert.equal(describe(partly), describe(whole));
  assert.equal(partly[0].id, whole[0].id);
});

test("an annotation's continued lines are not comments", () => {
  const comments = findInFile("src/list.lua", [
    "---@field files string[] the paths,", "--- newest first", "---@field name string", "--- an ordinary doc line",
  ]);
  assert.equal(describe(comments), "");
});

test("a comment under an annotation's continued line is found", () => {
  const file = ["---@field files string[] the paths,", "--- newest first", "--- and then oldest", "-- a real comment",
    "local x = 1"];
  const comments = findAdded(makeDiff("src/list.lua", "@@ -2,0 +3,2 @@", ["+--- and then oldest", "+-- a real comment"]),
    {"src/list.lua": file});
  assert.equal(describe(comments), "src/list.lua:4 -- a real comment");
});

test("docs above continued annotations and assigned methods pass", () => {
  const comments = findInFile("src/browser.lua", [
    "-- Returns the menu of the folders", "---@param paths string[] the folders,", "--- newest first",
    "function Browser:makeMenu(paths) end", "", "-- A tap anywhere on the row flips its switch",
    "SwitchItem.activate = Item.activateControl",
  ]);
  assert.equal(describeUnjudged(comments), "");
});

test("a short doc above a module table passes", () => {
  const comments = findInFile("src/format.lua", [
    "-- Writes dates", "local DateFormat = {}", "", "-- the separator", "local separator = {}", "-- Loads mods",
    "local ModList = {mods = {}}", "-- Plays the music", "Music = {tracks = {}}", "-- the colors",
    "local COLORS = {red = 1}",
  ]);
  assert.equal(describeUnjudged(comments), "src/format.lua:4 -- the separator, src/format.lua:10 -- the colors");
});

test("Lua long strings spanning lines hold no comments", () => {
  const comments = findInFile("src/help.lua", [
    "local help = [[", "-- not a comment", "usage: run it", "]] -- a comment after it", "local x = 1",
    "local both = [[", "first", "]] .. [[", "-- in the second string", "-- before the closer ]]", "local y = 2",
  ]);
  assert.equal(describe(comments), "src/help.lua:4 -- a comment after it");
});

test("a line added inside a block comment judges the whole block", () => {
  const file = ["local x = 1", "--[[", "old text", "self:debugDraw()", "]]", "--[[", "local s = [[", "-- old", "]]",
    "return x"];
  const diff = makeDiff("src/game.lua", "@@ -3,0 +4,1 @@", ["+self:debugDraw()"])
    + makeDiff("src/game.lua", "@@ -7,0 +8,1 @@", ["+-- old"]);
  const comments = findAdded(diff, {"src/game.lua": file});
  assert.equal(describe(comments), "src/game.lua:2 --[[ / old text / self:debugDraw() / ]] (code), "
    + "src/game.lua:6 --[[ / local s = [[ / -- old / ]]");
});

test("code inside a block comment is commented-out code", () => {
  const comments = findAdded(makeDiff("src/game.lua", "@@ -0,0 +1,4 @@", [
    "+--[[", "+self:addOverlay()", "+]]", "+local x = 1",
  ]));
  assert.equal(describe(comments), "src/game.lua:1 --[[ / self:addOverlay() / ]] (code)");
});

test("a Lua string starting like a block comment holds no comment", () => {
  const comments = findInFile("src/game.lua", ["local brackets = {\"--[[\", \"]]\"} -- the openers and closers",
    "local x = 1"]);
  assert.equal(describe(comments), "src/game.lua:1 -- the openers and closers");
});

test("a file header may come under a #! line and a license directive", () => {
  const comments = findInFile("tools/run.lua", ["#!/usr/bin/env lua", "-- SPDX-License-Identifier: MIT", "",
    "-- Runs the tools", "local x = 1"]);
  assert.equal(describe(comments), "tools/run.lua:4 -- Runs the tools");
  assert.equal(comments[0].type, "fileHeader");
});
