-- Run from the repository's root: luajit tools/lint/CommentLintTests.lua
package.path = "tools/lint/?.lua;" .. package.path
local CommentLint = require("CommentLint")
local DiffLines = require("DiffLines")

-- Finds the comments the diff adds, in the files the reader reads, or else in files of only the added lines, with
-- blank lines between them
---@param diff string
---@param readFileLines (fun(path: string): string[]?)?
---@return AddedComment[]
local function findAddedComments(diff, readFileLines)
  if readFileLines then
    return CommentLint.findAddedComments(diff, readFileLines)
  end
  local addedLinesByPath = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    if diffLine.isAdded and diffLine.path then
      addedLinesByPath[diffLine.path] = addedLinesByPath[diffLine.path] or {}
      addedLinesByPath[diffLine.path][diffLine.line] = diffLine.text
    end
  end
  return CommentLint.findAddedComments(diff, function(path)
    local fileLines = {}
    for line, text in pairs(addedLinesByPath[path] or {}) do
      for blank = #fileLines + 1, line - 1 do
        fileLines[blank] = ""
      end
      fileLines[line] = text
    end
    return fileLines
  end)
end

-- A diff of one file as git diff -U0 writes it, with the lines given as they follow the hunk header
---@param path string
---@param hunkHeader string
---@param lines string[]
---@return string
local function makeDiff(path, hunkHeader, lines)
  return table.concat({
    "diff --git a/" .. path .. " b/" .. path,
    "--- a/" .. path,
    "+++ b/" .. path,
    hunkHeader,
    table.concat(lines, "\n"),
  }, "\n") .. "\n"
end

---@param comments AddedComment[]
---@return string
local function describeComments(comments)
  local descriptions = {}
  for _, comment in ipairs(comments) do
    local codeMark = ""
    if comment.isCode then
      codeMark = " (code)"
    end
    descriptions[#descriptions + 1] = comment.path .. ":" .. comment.line .. " " .. table.concat(comment.lines, " / ")
      .. codeMark
  end
  return table.concat(descriptions, ", ")
end

local function testEachRunOfCommentLinesIsOneComment()
  local diff = makeDiff("client/src/scenes/GameBaseScene.lua", "@@ -40,0 +41,5 @@", {
    "+  -- after the mode's own elements,",
    "+  -- so the pause menu draws over them",
    "+  self:createPauseMenu()",
    "+  -- a second one",
    "+  self:customLoad()",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "client/src/scenes/GameBaseScene.lua:41 -- after the mode's own elements, / "
    .. "-- so the pause menu draws over them, client/src/scenes/GameBaseScene.lua:44 -- a second one",
    describeComments(comments))
end

local function testACommentAfterCodeIsFoundButNotTwoDashesInAString()
  local diff = makeDiff("client/src/Game.lua", "@@ -1,0 +1,3 @@", {
    "+local x = 1 -- one more than none",
    "+local separator = \"--\" .. '--'",
    "+local path = \"a\\\"--b\"",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "client/src/Game.lua:1 -- one more than none", describeComments(comments))
end

local function testAnnotationsAreNotComments()
  local diff = makeDiff("client/src/Game.lua", "@@ -1,0 +1,4 @@", {
    "+---@param scene Scene",
    "+---@return boolean",
    "+local value = DebugSettings.get(key) --[[@as boolean]]",
    "+---@diagnostic disable-next-line: undefined-global",
  })
  local comments = findAddedComments(diff)
  assert(#comments == 0, describeComments(comments))
end

local function testCommentedOutCodeIsMarked()
  local diff = makeDiff("client/src/Game.lua", "@@ -1,0 +1,8 @@", {
    "+  -- self:createPauseMenu()",
    "+  x = 1",
    "+  -- if isPaused then",
    "+  x = 2",
    "+  -- local scene = GAME.navigationStack:getActiveScene()",
    "+  x = 3",
    "+  -- return the scene, or nil when none is open",
    "+  x = 4",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "client/src/Game.lua:1 -- self:createPauseMenu() (code), "
    .. "client/src/Game.lua:3 -- if isPaused then (code), "
    .. "client/src/Game.lua:5 -- local scene = GAME.navigationStack:getActiveScene() (code), "
    .. "client/src/Game.lua:7 -- return the scene, or nil when none is open", describeComments(comments))
end

local function testABlockCommentOverSeveralLinesIsOneComment()
  local diff = makeDiff("client/src/Game.lua", "@@ -1,0 +1,4 @@", {
    "+--[[ the first line",
    "+the second line",
    "+]]",
    "+local x = 1",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "client/src/Game.lua:1 --[[ the first line / the second line / ]]",
    describeComments(comments))
end

local function testLibrariesAreLeftAloneButTestsAreChecked()
  local diff = makeDiff("client/lib/flux/flux.lua", "@@ -1,0 +1,1 @@", {
    "+-- tweens",
  }) .. makeDiff("client/tests/MenuTests.lua", "@@ -1,0 +1,1 @@", {
    "+-- the menu opens on the first row",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "client/tests/MenuTests.lua:1 -- the menu opens on the first row",
    describeComments(comments))
end

local function testACommentKeepsItsIdWhenItMovesButNotWhenItsWordsChange()
  local before = findAddedComments(makeDiff("client/src/Game.lua", "@@ -1,0 +1,1 @@", {
    "+-- LÖVE calls this before the first frame",
  }))[1]
  local moved = findAddedComments(makeDiff("client/src/Game.lua", "@@ -80,0 +81,1 @@", {
    "+    -- LÖVE calls this before the first frame",
  }))[1]
  local reworded = findAddedComments(makeDiff("client/src/Game.lua", "@@ -1,0 +1,1 @@", {
    "+-- LÖVE calls this before the first draw",
  }))[1]
  local otherFile = findAddedComments(makeDiff("client/src/Other.lua", "@@ -1,0 +1,1 @@", {
    "+-- LÖVE calls this before the first frame",
  }))[1]
  assert(before.id == moved.id)
  assert(before.id ~= reworded.id)
  assert(before.id ~= otherFile.id)
end

local function testOnlyCommentsWithoutAVerdictAreUnjudged()
  local comments = findAddedComments(makeDiff("client/src/Game.lua", "@@ -1,0 +1,3 @@", {
    "+-- LÖVE calls this before the first frame",
    "+x = 1",
    "+-- after the mode's own elements, so the pause menu draws over them",
  }))
  local verdicts = CommentLint.readVerdicts(CommentLint.formatVerdict(comments[1], "outsideConstraint",
    "LÖVE's call order isn't in our code"))
  local unjudged = CommentLint.findUnjudged(comments, verdicts)
  assert(describeComments(unjudged) == "client/src/Game.lua:3 -- after the mode's own elements, so the pause menu draws "
    .. "over them", describeComments(unjudged))
end

local function testCommentedOutCodeCantBeKept()
  local comments = findAddedComments(makeDiff("testLauncher.lua", "@@ -1,0 +1,2 @@", {
    "+-- uncommented to profile with LuaJIT's profiler",
    "+--require(\"jit.p\").start(\"vFi1m1\", \"profiling/jitProfile.log\")",
  }))
  assert(comments[1].isCode)
  assert(CommentLint.findKeepProblem(comments[1], "outsideConstraint", "LuaJIT's profiler is turned on in code"))
end

local function testAKeptCommentIsAFileHeaderOrOutsideConstraintWithAReason()
  local comments = findAddedComments(makeDiff("client/src/Game.lua", "@@ -1,0 +5 @@", {
    "+-- LÖVE calls this before the first frame",
  }))
  local reason = "LÖVE's call order isn't in our code"
  assert(CommentLint.findKeepProblem(comments[1], "useful", reason))
  assert(CommentLint.findKeepProblem(comments[1], "classDoc", reason))
  assert(CommentLint.findKeepProblem(comments[1], "functionDoc", reason))
  assert(CommentLint.findKeepProblem(comments[1], "outsideConstraint"))
  assert(CommentLint.findKeepProblem(comments[1], "outsideConstraint", " "))
  assert(CommentLint.findKeepProblem(comments[1], "outsideConstraint", reason) == nil)
  local verdict = CommentLint.formatVerdict(comments[1], "outsideConstraint", reason)
  assert(#CommentLint.findUnjudged(comments, CommentLint.readVerdicts(verdict)) == 0, verdict)
  local verdictWithoutClass = comments[1].id .. "\tclient/src/Game.lua\t" .. reason .. "\n"
  assert(#CommentLint.findUnjudged(comments, CommentLint.readVerdicts(verdictWithoutClass)) == 1)
  local verdictAsADoc = comments[1].id .. "\tclient/src/Game.lua\tfunctionDoc\t" .. reason .. "\n"
  assert(#CommentLint.findUnjudged(comments, CommentLint.readVerdicts(verdictAsADoc)) == 1)
  local verdictWithoutReason = comments[1].id .. "\tclient/src/Game.lua\toutsideConstraint\t\n"
  assert(#CommentLint.findUnjudged(comments, CommentLint.readVerdicts(verdictWithoutReason)) == 1)
end

local function testAFileHeaderStartsOnTheFilesFirstLine()
  local diff = makeDiff("client/src/Game.lua", "@@ -0,0 +1,3 @@", {"+-- Runs the game", "+local x = 1", "+-- the x"})
  local comments = findAddedComments(diff)
  assert(CommentLint.findKeepProblem(comments[1], "fileHeader", "how to run it") == nil)
  assert(CommentLint.findKeepProblem(comments[2], "fileHeader", "how to run it"))
end

local function testRemovedCommentsAreNotNewComments()
  local diff = makeDiff("client/src/Game.lua", "@@ -3,2 +3,2 @@", {
    "--- the old words",
    "-local x = 1",
    "+-- the new words",
    "+local x = 2",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "client/src/Game.lua:3 -- the new words", describeComments(comments))
end

-- Returns the lines of a diff that adds each line of the file
---@param file string[]
---@return string[]
local function addEachLine(file)
  local lines = {}
  for i, text in ipairs(file) do
    lines[i] = "+" .. text
  end
  return lines
end

-- Returns a reader of the files a check sees, from their lines by path
---@param files table<string, string[]>
---@return fun(path: string): string[]?
local function makeFileReader(files)
  return function(path)
    return files[path]
  end
end

local function testClassAndFunctionDocsOfThreeLinesOrFewerAreNotAsked()
  local file = {
    "-- Draws the board",
    "---@class Board",
    "local Board = class(function(self) end)",
    "",
    "-- Returns the panel at the row and column,",
    "-- nil past the board's edge",
    "---@param row integer",
    "function Board:getPanel(row, column) end",
    "",
    "-- Clears the board",
    "local function clear() end",
    "",
    "-- Draws the board's panels,",
    "-- then its cursor,",
    "-- then its garbage",
    "function Board:draw() end",
    "",
    "-- One comment",
    "-- over",
    "-- three",
    "-- lines",
    "function Board:update() end",
  }
  local diff = makeDiff("client/src/Board.lua", "@@ -0,0 +1,22 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/Board.lua"] = file}))
  local unjudged = CommentLint.findUnjudged(comments, {})
  assert(describeComments(unjudged) == "client/src/Board.lua:18 -- One comment / -- over / -- three / -- lines",
    describeComments(unjudged))
  assert(unjudged[1].isDoc)
  assert(CommentLint.findKeepProblem(unjudged[1], "outsideConstraint", "LÖVE calls update"))
end

local function testADocAddedAboveAnUnchangedFunctionIsNotAsked()
  local file = {"local x = 1", "-- Returns x", "local function getX()", "  return x", "end"}
  local diff = makeDiff("client/src/Game.lua", "@@ -1,0 +2 @@", {"+-- Returns x"})
  local comments = findAddedComments(diff, makeFileReader({["client/src/Game.lua"] = file}))
  assert(#CommentLint.findUnjudged(comments, {}) == 0, describeComments(comments))
end

local function testCommentsThatArentDocsAreAsked()
  local file = {
    "-- the gap under the title",
    "local GAP = 12",
    "local y = 1 -- the top row",
    "-- Draws the board",
    "",
    "function draw() end",
  }
  local diff = makeDiff("client/src/Game.lua", "@@ -0,0 +1,6 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/Game.lua"] = file}))
  assert(#CommentLint.findUnjudged(comments, {}) == 3, describeComments(CommentLint.findUnjudged(comments, {})))
end

local function testACommentChangedInPartIsJudgedWhole()
  local file = {"-- Returns the panel at the row and column,", "-- nil past the board's edge", "local panel = 1"}
  local diff = makeDiff("client/src/Board.lua", "@@ -2 +2 @@", {"--- nil past the edge", "+-- nil past the board's edge"})
  local partly = findAddedComments(diff, makeFileReader({["client/src/Board.lua"] = file}))
  local whole = findAddedComments(makeDiff("client/src/Board.lua", "@@ -0,0 +1,2 @@",
    {"+" .. file[1], "+" .. file[2]}), makeFileReader({["client/src/Board.lua"] = file}))
  assert(describeComments(partly) == describeComments(whole), describeComments(partly))
  assert(partly[1].id == whole[1].id)
end

local function testAnAnnotationsContinuedLinesAreNotComments()
  local file = {
    "---@field files string[] the paths of the replays,",
    "--- newest first",
    "---@field name string",
    "--- an ordinary doc line",
  }
  local diff = makeDiff("client/src/Replays.lua", "@@ -0,0 +1,4 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/Replays.lua"] = file}))
  assert(#comments == 0, describeComments(comments))
end

local function testDocsAboveContinuedAnnotationsAndAssignedMethodsAreNotAsked()
  local file = {
    "-- Returns the menu of the folders",
    "---@param paths string[] the folders,",
    "--- newest first",
    "function Browser:makeMenu(paths) end",
    "",
    "-- A tap anywhere on the row flips its switch",
    "SwitchMenuItem.activate = MenuItem.activateControl",
  }
  local diff = makeDiff("client/src/Browser.lua", "@@ -0,0 +1,7 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/Browser.lua"] = file}))
  local unjudged = CommentLint.findUnjudged(comments, {})
  assert(#unjudged == 0, describeComments(unjudged))
end

local function testAShortDocAboveAModuleTableIsNotAsked()
  local file = {"-- Writes dates in the game's language", "local DateFormat = {}", "", "-- the separator", "local separator = {}",
    "-- Loads mods", "local ModController = {mods = {}}", "-- Plays the music", "SoundController = {music = {}}",
    "-- the colors", "local COLORS = {red = 1}"}
  local diff = makeDiff("client/src/DateFormat.lua", "@@ -0,0 +1,11 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/DateFormat.lua"] = file}))
  local unjudged = CommentLint.findUnjudged(comments, {})
  assert(describeComments(unjudged) == "client/src/DateFormat.lua:4 -- the separator, client/src/DateFormat.lua:10 -- the "
    .. "colors", describeComments(unjudged))
end

local function testShellCommentsAreFoundButNotHashesInWordsOrDirectives()
  local diff = makeDiff("tools/hooks/check.sh", "@@ -0,0 +1,8 @@", {
    "+#!/bin/sh",
    "+# Checks the staged files",
    "+echo \"# not this\" '# nor this' \\# ${#files} $# a#b",
    "+count=0 # the files seen",
    "+# shellcheck disable=SC2086",
    "+for file in $files; do",
    "+  # each file once",
    "+done",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == "tools/hooks/check.sh:2 # Checks the staged files, "
    .. "tools/hooks/check.sh:4 # the files seen, tools/hooks/check.sh:7 # each file once", describeComments(comments))
end

local function testPythonCommentsAreFoundButNotHashesInStringsOrDirectives()
  local diff = makeDiff(".claude/hooks/deny.py", "@@ -0,0 +1,6 @@", {
    "+#!/usr/bin/env python3",
    "+# Refuses a command",
    "+pattern = r\"#[^\\n]*\" + '#' + \"\\\"#\"",
    "+import re  # noqa: F401",
    "+command = input()  # the whole command",
    "+# -*- coding: utf-8 -*-",
  })
  local comments = findAddedComments(diff)
  assert(describeComments(comments) == ".claude/hooks/deny.py:2 # Refuses a command, "
    .. ".claude/hooks/deny.py:5 # the whole command", describeComments(comments))
end

local function testCommentedOutShellAndPythonCodeIsMarked()
  local shell = findAddedComments(makeDiff("build.sh", "@@ -0,0 +1,7 @@", {
    "+# count=0",
    "+x=1",
    "+# if [ -z \"$x\" ]; then",
    "+x=2",
    "+# fi",
    "+x=3",
    "+# if the build fails, run it again",
  }))
  assert(describeComments(shell) == "build.sh:1 # count=0 (code), build.sh:3 # if [ -z \"$x\" ]; then (code), "
    .. "build.sh:5 # fi (code), build.sh:7 # if the build fails, run it again", describeComments(shell))
  local python = findAddedComments(makeDiff("tools/deny.py", "@@ -0,0 +1,9 @@", {
    "+# import json",
    "+x = 1",
    "+# print(command)",
    "+x = 2",
    "+# if match:",
    "+x = 3",
    "+# from the start of the command",
    "+x = 4",
    "+# def deny(command):",
  }))
  assert(describeComments(python) == "tools/deny.py:1 # import json (code), tools/deny.py:3 # print(command) (code), "
    .. "tools/deny.py:5 # if match: (code), tools/deny.py:7 # from the start of the command, "
    .. "tools/deny.py:9 # def deny(command): (code)", describeComments(python))
end

local function testShortDocsAboveShellAndPythonFunctionsAreNotAsked()
  local shell = {
    "# Writes the diff of the commit",
    "diffCommit() {",
    "}",
    "# Sets the step",
    "function setStep {",
    "}",
    "# the hooks folder",
    "hooks=.git/hooks",
  }
  local python = {
    "# Returns the command without its quoted text",
    "def strip(command):",
    "    pass",
    "# Draws the garbage",
    "@cache",
    "def draw():",
    "    pass",
    "# Holds the replays",
    "class Replays:",
    "    pass",
    "# the pattern",
    "PATTERN = 1",
  }
  local diff = makeDiff("tools/setup.sh", "@@ -0,0 +1,8 @@", addEachLine(shell))
    .. makeDiff("tools/deny.py", "@@ -0,0 +1,12 @@", addEachLine(python))
  local files = makeFileReader({["tools/setup.sh"] = shell, ["tools/deny.py"] = python})
  local comments = findAddedComments(diff, files)
  local unjudged = CommentLint.findUnjudged(comments, {})
  assert(describeComments(unjudged) == "tools/setup.sh:7 # the hooks folder, tools/deny.py:11 # the pattern",
    describeComments(unjudged))
end

local function testAShellOrPythonFileHeaderStartsUnderTheShebang()
  local shell = {"#!/bin/sh", "# Sets up a clone", "set -e", "# the hooks"}
  local python = {"#!/usr/bin/env python3", "# Refuses a command", "import re"}
  local diff = makeDiff("tools/setup.sh", "@@ -0,0 +1,4 @@", addEachLine(shell))
    .. makeDiff("tools/deny.py", "@@ -1,0 +2 @@", {"+" .. python[2]})
  local files = makeFileReader({["tools/setup.sh"] = shell, ["tools/deny.py"] = python})
  local comments = findAddedComments(diff, files)
  assert(describeComments(comments) == "tools/setup.sh:2 # Sets up a clone, tools/setup.sh:4 # the hooks, "
    .. "tools/deny.py:2 # Refuses a command", describeComments(comments))
  assert(CommentLint.findKeepProblem(comments[1], "fileHeader", "how to run it") == nil)
  assert(CommentLint.findKeepProblem(comments[2], "fileHeader", "how to run it"))
  assert(CommentLint.findKeepProblem(comments[3], "fileHeader", "how to run it") == nil)
end

local function testPythonDocstringsAreJudgedLikeComments()
  local file = {
    "#!/usr/bin/env python3",
    "\"\"\"Refuses a command.\"\"\"",
    "import re",
    "PATTERN = \"\"\"",
    "# not a comment",
    "\"\"\"",
    "def deny(command):",
    "    \"\"\"Returns whether the command starts love.\"\"\"",
    "    return True",
    "def explain(",
    "    command,",
    "):",
    "    r\"\"\"One",
    "    two",
    "    three",
    "    four\"\"\"",
    "class Thing:",
    "    \'\'\'Holds things.\'\'\'",
    "x = 1",
    "\"\"\"a bare string\"\"\"",
  }
  local diff = makeDiff("tools/deny.py", "@@ -0,0 +1,20 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["tools/deny.py"] = file}))
  local unjudged = CommentLint.findUnjudged(comments, {})
  assert(describeComments(unjudged) == "tools/deny.py:2 \"\"\"Refuses a command.\"\"\", "
    .. "tools/deny.py:13 r\"\"\"One / two / three / four\"\"\", tools/deny.py:20 \"\"\"a bare string\"\"\"",
    describeComments(unjudged))
  assert(CommentLint.findKeepProblem(unjudged[1], "fileHeader", "how to run it") == nil)
  assert(unjudged[2].isDoc)
  assert(CommentLint.findKeepProblem(unjudged[3], "fileHeader", "how to run it"))
end

local function testADocstringChangedInPartIsJudgedWhole()
  local file = {"\"\"\"Refuses a command", "that starts love.", "\"\"\"", "import re"}
  local files = makeFileReader({["tools/deny.py"] = file})
  local partly = findAddedComments(makeDiff("tools/deny.py", "@@ -2 +2 @@", {"-that runs love.",
    "+that starts love."}), files)
  local whole = findAddedComments(makeDiff("tools/deny.py", "@@ -0,0 +1,4 @@", addEachLine(file)), files)
  assert(describeComments(partly) == "tools/deny.py:1 \"\"\"Refuses a command / that starts love. / \"\"\"",
    describeComments(partly))
  assert(partly[1].id == whole[1].id)
end

local function testStringsAndHeredocsSpanningLinesHoldNoComments()
  local python = {"call(", "    \"\"\"an argument\"\"\",", "    \"\"\"another\"\"\"", ")", "x = (1 +", "  2)",
    "\"\"\"a bare string\"\"\"", "y = \"\"\"# not a comment", "\"\"\" # a comment after it"}
  local shell = {"cat > hook <<'EOF'", "#!/bin/sh", "# inside the heredoc", "EOF", "cat <<<x # a here-string's comment"}
  local diff = makeDiff("tools/deny.py", "@@ -0,0 +1,9 @@", addEachLine(python))
    .. makeDiff("tools/setup.sh", "@@ -0,0 +1,5 @@", addEachLine(shell))
  local files = makeFileReader({["tools/deny.py"] = python, ["tools/setup.sh"] = shell})
  local comments = findAddedComments(diff, files)
  assert(describeComments(comments) == "tools/deny.py:7 \"\"\"a bare string\"\"\", "
    .. "tools/deny.py:9 # a comment after it, tools/setup.sh:5 # a here-string's comment", describeComments(comments))
end

local function testACommentUnderAnAnnotationsContinuedLineIsFound()
  local file = {"---@field files string[] the paths,", "--- newest first", "--- and then oldest", "-- a real comment",
    "local x = 1"}
  local diff = makeDiff("client/src/Replays.lua", "@@ -2,0 +3,2 @@", {"+--- and then oldest", "+-- a real comment"})
  local comments = findAddedComments(diff, makeFileReader({["client/src/Replays.lua"] = file}))
  assert(describeComments(comments) == "client/src/Replays.lua:4 -- a real comment", describeComments(comments))
end

local function testOnlyRealHeredocsHideLines()
  local file = {"echo \"use <<EOF here\"", "# after a quoted marker", "y=$((1 << n))", "# after a shift", "x=1",
    "(( n > 1 )) && cat <<EOF", "# heredoc text", "EOF", "# after the heredoc"}
  local diff = makeDiff("tools/build.sh", "@@ -0,0 +1,9 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["tools/build.sh"] = file}))
  assert(describeComments(comments) == "tools/build.sh:2 # after a quoted marker, tools/build.sh:4 # after a shift, "
    .. "tools/build.sh:9 # after the heredoc", describeComments(comments))
end

local function testLuaLongStringsSpanningLinesHoldNoComments()
  local file = {"local help = [[", "-- not a comment", "usage: run it", "]] -- a comment after it", "local x = 1",
    "local both = [[", "first", "]] .. [[", "-- in the second string", "-- before the closer ]]", "local y = 2"}
  local diff = makeDiff("client/src/Help.lua", "@@ -0,0 +1,11 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/Help.lua"] = file}))
  assert(describeComments(comments) == "client/src/Help.lua:4 -- a comment after it", describeComments(comments))
end

local function testALineAddedInsideABlockCommentJudgesTheWholeBlock()
  local file = {"local x = 1", "--[[", "old text", "self:debugDraw()", "]]", "--[[", "local s = [[", "-- old", "]]",
    "return x"}
  local diff = makeDiff("client/src/Game.lua", "@@ -3,0 +4,1 @@", {"+self:debugDraw()"})
    .. makeDiff("client/src/Game.lua", "@@ -7,0 +8,1 @@", {"+-- old"})
  local comments = findAddedComments(diff, makeFileReader({["client/src/Game.lua"] = file}))
  assert(describeComments(comments) == "client/src/Game.lua:2 --[[ / old text / self:debugDraw() / ]] (code), "
    .. "client/src/Game.lua:6 --[[ / local s = [[ / -- old / ]]", describeComments(comments))
end

local function testCodeInsideABlockCommentIsCommentedOutCode()
  local comments = findAddedComments(makeDiff("client/src/Game.lua", "@@ -0,0 +1,4 @@", {
    "+--[[",
    "+self:createPauseMenu()",
    "+]]",
    "+local x = 1",
  }))
  assert(describeComments(comments) == "client/src/Game.lua:1 --[[ / self:createPauseMenu() / ]] (code)",
    describeComments(comments))
end

local function testPythonProseWithAnEqualsSignIsNotCode()
  local comments = findAddedComments(makeDiff("tools/deny.py", "@@ -0,0 +1,4 @@", {
    "+# total = the widths of every column",
    "+x = 1",
    "+# total = sum(widths)",
    "+y = 2",
  }))
  assert(describeComments(comments) == "tools/deny.py:1 # total = the widths of every column, "
    .. "tools/deny.py:3 # total = sum(widths) (code)", describeComments(comments))
end

local function testDocstringsUnderBracketsInStringsOrContinuedLines()
  local file = {"def f(x=\")\"):", "    \"\"\"Returns x.\"\"\"", "    return x", "y = \\", "    \"\"\"a value\"\"\"", "z = 1"}
  local diff = makeDiff("tools/deny.py", "@@ -0,0 +1,6 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["tools/deny.py"] = file}))
  assert(#CommentLint.findUnjudged(comments, {}) == 0, describeComments(CommentLint.findUnjudged(comments, {})))
end

local function testOtherFilesAreLeftAlone()
  local diff = makeDiff(".github/workflows/pr-checks.yml", "@@ -0,0 +1 @@", {"+# the checks"})
    .. makeDiff("client/lib/tool.sh", "@@ -0,0 +1 @@", {"+# a library's script"})
  local comments = findAddedComments(diff)
  assert(#comments == 0, describeComments(comments))
end

local function testShellHeredocsAndAnsiCStringsHoldNoComments()
  local file = {"cat <<\\EOF", "# inside an escaped heredoc", "EOF", "cat <<-\"END\"", "\t# inside a quoted heredoc",
    "\tEND", "cat <<EOF", "EOF", "# after an empty heredoc", "x=$'it\\'s # not a comment' # a comment after it"}
  local diff = makeDiff("tools/build.sh", "@@ -0,0 +1,10 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["tools/build.sh"] = file}))
  assert(describeComments(comments) == "tools/build.sh:9 # after an empty heredoc, "
    .. "tools/build.sh:10 # a comment after it", describeComments(comments))
end

local function testPythonPrefixedAndNestedStringsHoldNoComments()
  local file = {"x = f\"{\"#\"}\" # after an f-string", "y = rb'#' # after a raw byte string",
    "z = f\"{d[\"#\"]}\" # after a nested quote"}
  local diff = makeDiff("tools/deny.py", "@@ -0,0 +1,3 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["tools/deny.py"] = file}))
  assert(describeComments(comments) == "tools/deny.py:1 # after an f-string, "
    .. "tools/deny.py:2 # after a raw byte string, tools/deny.py:3 # after a nested quote", describeComments(comments))
end

local function testALuaStringStartingLikeABlockCommentHoldsNoComment()
  local file = {"local brackets = {\"--[[\", \"]]\"} -- the openers and closers", "local x = 1"}
  local diff = makeDiff("client/src/Game.lua", "@@ -0,0 +1,2 @@", addEachLine(file))
  local comments = findAddedComments(diff, makeFileReader({["client/src/Game.lua"] = file}))
  assert(describeComments(comments) == "client/src/Game.lua:1 -- the openers and closers", describeComments(comments))
end

local tests = {
  testShellHeredocsAndAnsiCStringsHoldNoComments,
  testPythonPrefixedAndNestedStringsHoldNoComments,
  testALuaStringStartingLikeABlockCommentHoldsNoComment,
  testShellCommentsAreFoundButNotHashesInWordsOrDirectives,
  testPythonCommentsAreFoundButNotHashesInStringsOrDirectives,
  testCommentedOutShellAndPythonCodeIsMarked,
  testShortDocsAboveShellAndPythonFunctionsAreNotAsked,
  testAShellOrPythonFileHeaderStartsUnderTheShebang,
  testOtherFilesAreLeftAlone,
  testStringsAndHeredocsSpanningLinesHoldNoComments,
  testOnlyRealHeredocsHideLines,
  testLuaLongStringsSpanningLinesHoldNoComments,
  testCodeInsideABlockCommentIsCommentedOutCode,
  testALineAddedInsideABlockCommentJudgesTheWholeBlock,
  testPythonProseWithAnEqualsSignIsNotCode,
  testDocstringsUnderBracketsInStringsOrContinuedLines,
  testPythonDocstringsAreJudgedLikeComments,
  testADocstringChangedInPartIsJudgedWhole,
  testEachRunOfCommentLinesIsOneComment,
  testACommentAfterCodeIsFoundButNotTwoDashesInAString,
  testAnnotationsAreNotComments,
  testCommentedOutCodeIsMarked,
  testABlockCommentOverSeveralLinesIsOneComment,
  testLibrariesAreLeftAloneButTestsAreChecked,
  testACommentKeepsItsIdWhenItMovesButNotWhenItsWordsChange,
  testOnlyCommentsWithoutAVerdictAreUnjudged,
  testCommentedOutCodeCantBeKept,
  testAKeptCommentIsAFileHeaderOrOutsideConstraintWithAReason,
  testAFileHeaderStartsOnTheFilesFirstLine,
  testRemovedCommentsAreNotNewComments,
  testClassAndFunctionDocsOfThreeLinesOrFewerAreNotAsked,
  testADocAddedAboveAnUnchangedFunctionIsNotAsked,
  testCommentsThatArentDocsAreAsked,
  testACommentChangedInPartIsJudgedWhole,
  testAnAnnotationsContinuedLinesAreNotComments,
  testACommentUnderAnAnnotationsContinuedLineIsFound,
  testDocsAboveContinuedAnnotationsAndAssignedMethodsAreNotAsked,
  testAShortDocAboveAModuleTableIsNotAsked,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " comment lint tests passed\n")
