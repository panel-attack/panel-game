-- Run from the repository's root: luajit tools/lint/LogicChainLintTests.lua
package.path = "tools/lint/?.lua;" .. package.path
local LogicChainLint = require("LogicChainLint")

-- A diff that adds the lines to the start of one file, as git diff -U0 writes it
---@param path string
---@param lines string[]
---@return string
local function makeDiff(path, lines)
  local added = {}
  for i, line in ipairs(lines) do
    added[i] = "+" .. line
  end
  return table.concat({
    "diff --git a/" .. path .. " b/" .. path,
    "--- a/" .. path,
    "+++ b/" .. path,
    "@@ -0,0 +1," .. #lines .. " @@",
    table.concat(added, "\n"),
  }, "\n") .. "\n"
end

---@param problems LintProblem[]
---@return string
local function describeLines(problems)
  local lines = {}
  for _, problem in ipairs(problems) do
    lines[#lines + 1] = problem.path .. ":" .. problem.line
  end
  return table.concat(lines, ", ")
end

local function testAnAssignmentWithAndThenOrIsFound()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/CustomRun.lua", {
    "local vsync = isPaced and 1 or 0",
    "  displayKeepsUp = not flags.refreshrate or flags.refreshrate == 0 or flags.refreshrate >= 59",
    "  settings[key] = value and true or false",
  }))
  local found = describeLines(problems)
  assert(found == "client/src/CustomRun.lua:1, client/src/CustomRun.lua:2, client/src/CustomRun.lua:3", found)
end

local function testOneAndOrOneOrPasses()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/Game.lua", {
    "local isReady = isLoaded and isFocused",
    "local name = options.name or \"default\"",
    "local isOff = not isOn",
  }))
  assert(#problems == 0, describeLines(problems))
end

local function testAReturnWithMoreThanOneIsFound()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/Game.lua", {
    "  return a and b or c",
    "  return a and b",
    "  return a and b and c",
    "  table.sort(values, function(a, b) return a.x < b.x or a.x == b.x and a.y < b.y end)",
    "  if a and b then return c or d end",
  }))
  local found = describeLines(problems)
  assert(found == "client/src/Game.lua:1, client/src/Game.lua:3, client/src/Game.lua:4", found)
end

local function testAConditionThatMixesAndWithOrIsFound()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/Game.lua", {
    "  if a and b or c then",
    "  elseif x == y and (z ~= w or v <= u) then",
    "  while a and (b or c) do",
    "  until a or b and c",
  }))
  assert(#problems == 4, describeLines(problems))
end

local function testAConditionOfOnlyAndsOrOnlyOrsPasses()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/Game.lua", {
    "  if a and b and c then",
    "  elseif a or b or c then",
    "  if a and b then d(e or f) end",
    "  notify = a or b",
  }))
  assert(#problems == 0, describeLines(problems))
end

local function testWordsInStringsAndCommentsAreNotCounted()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/Game.lua", {
    "local label = \"this and that or those\" -- and or",
    "local other = 'x == y and z' .. order .. android .. ore",
  }))
  assert(#problems == 0, describeLines(problems))
end

local function testARemovedCommentDoesNotEndTheFile()
  local diff = table.concat({
    "diff --git a/client/src/Game.lua b/client/src/Game.lua",
    "--- a/client/src/Game.lua",
    "+++ b/client/src/Game.lua",
    "@@ -3,1 +3,0 @@",
    "--- an old comment",
    "@@ -9,0 +9,1 @@",
    "+local x = a and b or c",
  }, "\n") .. "\n"
  local found = describeLines(LogicChainLint.findProblems(diff))
  assert(found == "client/src/Game.lua:9", found)
end

local function testDashesInALongStringDoNotEndTheCode()
  local problems = LogicChainLint.findProblems(makeDiff("client/src/Help.lua", {"local x = [[--]] and a or b"}))
  assert(describeLines(problems) == "client/src/Help.lua:1", describeLines(problems))
end

local tests = {
  testDashesInALongStringDoNotEndTheCode,
  testAnAssignmentWithAndThenOrIsFound,
  testOneAndOrOneOrPasses,
  testAReturnWithMoreThanOneIsFound,
  testAConditionThatMixesAndWithOrIsFound,
  testAConditionOfOnlyAndsOrOnlyOrsPasses,
  testWordsInStringsAndCommentsAreNotCounted,
  testARemovedCommentDoesNotEndTheFile,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " logic chain lint tests passed\n")
