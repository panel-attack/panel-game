-- Run from the repository's root: luajit tools/lint/ClassDescriptionLintTests.lua
package.path = "tools/lint/?.lua;" .. package.path
local ClassDescriptionLint = require("ClassDescriptionLint")

-- The numbers of the lines the lint finds in a diff that adds them to one file
---@param lines string[]
---@return string
local function findLines(lines)
  local diff = "diff --git a/client/src/Game.lua b/client/src/Game.lua\n--- a/client/src/Game.lua\n+++ b/client/src/Game.lua\n"
    .. "@@ -0,0 +1," .. #lines .. " @@\n+" .. table.concat(lines, "\n+") .. "\n"
  local found = {}
  for _, problem in ipairs(ClassDescriptionLint.findProblems(diff)) do
    found[#found + 1] = problem.line
  end
  return table.concat(found, ", ")
end

local function testADescriptionBelowTheFieldsIsFoundOnce()
  local found = findLines({
    "---@class Match",
    "---@field clock integer",
    "-- Runs the stacks of a game",
    "-- until it has ended.",
    "local Match = class()",
  })
  assert(found == "3", found)
end

local function testADescriptionRightBelowTheClassIsFound()
  local found = findLines({"---@class Match", "--- Runs the stacks of a game", "---@field clock integer"})
  assert(found == "2", found)
end

local function testADescriptionAboveTheClassPasses()
  local found = findLines({
    "-- Runs the stacks of a game.",
    "---@class Match : Signal",
    "---@field clock integer the highest of any stack,",
    "--- in frames",
    "---@field ended boolean",
    "local Match = class(",
    "-- Another comment",
    "---@param self Match",
  })
  assert(found == "", found)
end

local function testTheDescriptionOfTheNextClassPasses()
  local found = findLines({"---@class Landing", "---@field frame integer", "", "-- Hands out garbage.", "---@class Router"})
  assert(found == "", found)
end

local tests = {
  testADescriptionBelowTheFieldsIsFoundOnce,
  testADescriptionRightBelowTheClassIsFound,
  testADescriptionAboveTheClassPasses,
  testTheDescriptionOfTheNextClassPasses,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " class description lint tests passed\n")
