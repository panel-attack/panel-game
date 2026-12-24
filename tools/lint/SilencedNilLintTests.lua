-- Run from the repository's root: luajit tools/lint/SilencedNilLintTests.lua
package.path = "tools/lint/?.lua;" .. package.path
local SilencedNilLint = require("SilencedNilLint")

-- The numbers of the lines the lint finds in a diff that adds them to one file
---@param lines string[]
---@return string
local function findLines(lines)
  local diff = "diff --git a/client/src/Game.lua b/client/src/Game.lua\n--- a/client/src/Game.lua\n+++ b/client/src/Game.lua\n"
    .. "@@ -0,0 +1," .. #lines .. " @@\n+" .. table.concat(lines, "\n+") .. "\n"
  local found = {}
  for _, problem in ipairs(SilencedNilLint.findProblems(diff)) do
    found[#found + 1] = problem.line
  end
  return table.concat(found, ", ")
end

local function testACastThatRemovesNilIsFound()
  local found = findLines({
    "  ---@cast problem -nil",
    "  ---@cast tabs -?",
    "  --[[@cast name string, -nil]]",
  })
  assert(found == "1, 2, 3", found)
end

local function testACastThatKeepsNilPasses()
  local found = findLines({
    "  ---@cast value integer",
    "  ---@cast value +nil",
    "  ---@cast value -string",
  })
  assert(found == "", found)
end

local function testDisablingANilCheckIsFound()
  local found = findLines({
    "---@diagnostic disable-next-line: need-check-nil",
    "scene.match:deinit(\"end\") ---@diagnostic disable-line: undefined-field",
    "---@diagnostic disable: unused-local, need-check-nil",
    "---@diagnostic disable",
  })
  assert(found == "1, 2, 3, 4", found)
end

local function testDisablingAnotherCheckPasses()
  local found = findLines({
    "---@diagnostic disable-next-line: duplicate-set-field",
    "---@diagnostic enable: need-check-nil",
  })
  assert(found == "", found)
end

local function testAnnotationsInStringsAndProsePass()
  local found = findLines({
    "local line = \"---@cast problem -nil\"",
    "-- a cast such as ---@cast problem -nil hides the nil",
  })
  assert(found == "", found)
end

local tests = {
  testACastThatRemovesNilIsFound,
  testACastThatKeepsNilPasses,
  testDisablingANilCheckIsFound,
  testDisablingAnotherCheckPasses,
  testAnnotationsInStringsAndProsePass,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " silenced nil lint tests passed\n")
