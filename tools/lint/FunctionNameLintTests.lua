-- Run from the repository's root: luajit tools/lint/FunctionNameLintTests.lua
package.path = "tools/lint/?.lua;" .. package.path
local FunctionNameLint = require("FunctionNameLint")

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

---@param problems FunctionNameProblem[]
---@return string
local function describeProblems(problems)
  local descriptions = {}
  for _, problem in ipairs(problems) do
    descriptions[#descriptions + 1] = problem.path .. ":" .. problem.line .. " " .. problem.name
  end
  return table.concat(descriptions, ", ")
end

local function testANewFunctionNamedWithANounIsFound()
  local diff = makeDiff("client/src/ui/LayoutSolver.lua", "@@ -40,0 +41,2 @@", {
    "+local function sizing(rules, axis)",
    "+end",
  })
  local problems = FunctionNameLint.findProblems(diff)
  assert(describeProblems(problems) == "client/src/ui/LayoutSolver.lua:41 sizing", describeProblems(problems))
end

local function testANewMethodNamedWithAnAdjectiveIsFound()
  local diff = makeDiff("client/src/input/InputSource.lua", "@@ -9,0 +10,1 @@", {
    "+function InputSource:pressed(press)",
  })
  assert(#FunctionNameLint.findProblems(diff) == 1)
end

local function testNamesStartingWithAVerbOrAQuestionPass()
  local diff = makeDiff("client/src/ui/Button.lua", "@@ -1,0 +1,6 @@", {
    "+function Button:getSizingAlong(rules, axis)",
    "+function Button:isPressed(press)",
    "+local function evaluateGoal(goal)",
    "+function Button.onPressed()",
    "+function Button:__tostring()",
    "+function love.keypressed(key)",
  })
  local problems = FunctionNameLint.findProblems(diff)
  assert(#problems == 0, describeProblems(problems))
end

local function testAnUnderscoreInANameIsFound()
  local diff = makeDiff("client/src/ClientStack.lua", "@@ -1,0 +1,2 @@", {
    "+function ClientStack:get_score()",
    "+local function _drawCursor()",
  })
  local problems = FunctionNameLint.findProblems(diff)
  assert(#problems == 2, describeProblems(problems))
  assert(problems[1].message:find("_"), problems[1].message)
end

local function testAnExistingFunctionThatIsEditedOrMovedIsLeftAlone()
  local diff = makeDiff("client/src/ui/Menu.lua", "@@ -5,1 +5,1 @@", {
    "-function Menu:sizing(rules)",
    "+function Menu:sizing(rules, axis)",
  }) .. makeDiff("client/src/ui/Other.lua", "@@ -0,0 +1,1 @@", {
    "+local function game_ended()",
  }) .. makeDiff("client/src/ui/Old.lua", "@@ -3,1 +2,0 @@", {
    "-local function game_ended()",
  })
  local problems = FunctionNameLint.findProblems(diff)
  assert(#problems == 0, describeProblems(problems))
end

local function testTestsAndLibrariesAreLeftAlone()
  local diff = makeDiff("client/tests/MenuTests.lua", "@@ -1,0 +1,1 @@", {
    "+local function aMenuWithRows(rows)",
  }) .. makeDiff("client/lib/flux/flux.lua", "@@ -1,0 +1,1 @@", {
    "+function flux.to_tween()",
  })
  local problems = FunctionNameLint.findProblems(diff)
  assert(#problems == 0, describeProblems(problems))
end

local function testLineNumbersFollowEachHunk()
  local diff = makeDiff("common/engine/Stack.lua", "@@ -10,0 +11,3 @@", {
    "+-- a comment",
    "+",
    "+function Stack:garbageTarget()",
  }) .. "@@ -50,0 +54,1 @@\n+function Stack:chainSize()\n"
  local problems = FunctionNameLint.findProblems(diff)
  assert(describeProblems(problems) == "common/engine/Stack.lua:13 garbageTarget, common/engine/Stack.lua:54 chainSize",
    describeProblems(problems))
end

local tests = {
  testANewFunctionNamedWithANounIsFound,
  testANewMethodNamedWithAnAdjectiveIsFound,
  testNamesStartingWithAVerbOrAQuestionPass,
  testAnUnderscoreInANameIsFound,
  testAnExistingFunctionThatIsEditedOrMovedIsLeftAlone,
  testTestsAndLibrariesAreLeftAlone,
  testLineNumbersFollowEachHunk,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " function name lint tests passed\n")
