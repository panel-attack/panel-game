-- Run from the repository's root: luajit tools/lint/ClassCastLintTests.lua
package.path = "tools/lint/?.lua;" .. package.path
local ClassCastLint = require("ClassCastLint")

-- The numbers of the lines the lint finds in a diff that adds them to one file
---@param lines string[]
---@return string
local function findLines(lines)
  local diff = "diff --git a/client/src/Game.lua b/client/src/Game.lua\n--- a/client/src/Game.lua\n+++ b/client/src/Game.lua\n"
    .. "@@ -0,0 +1," .. #lines .. " @@\n+" .. table.concat(lines, "\n+") .. "\n"
  local found = {}
  for _, problem in ipairs(ClassCastLint.findProblems(diff)) do
    found[#found + 1] = problem.line
  end
  return table.concat(found, ", ")
end

local function testACastToAClassIsFound()
  local found = findLines({
    "  ---@cast scene GameBaseScene",
    "  local menu = stack:getActiveScene() --[[@as MenuScene]]",
    "  test(stack:getActiveScene() --[[@as MenuScene]], counts)",
    "  local rows = menu.rows --[[@as MenuRow[] ]]",
    "  --[[@cast scene MenuScene?]]",
  })
  assert(found == "1, 2, 3, 4, 5", found)
end

local function testAClassInsideACastTypeIsFound()
  local found = findLines({
    "  ---@cast scene nil|MenuScene",
    "  local rows = data --[[@as table<string, MenuRow>]]",
    "  local image = drawable --[[@as love.Image]]",
    "  add(count --[[@as integer]], scene --[[@as MenuScene]])",
  })
  assert(found == "1, 2, 3, 4", found)
end

local function testACastToAPlainTypePasses()
  local found = findLines({
    "  local text = json.encode(data) --[[@as string]]",
    "  ---@cast value integer",
    "  ---@cast value table<string, integer>",
  })
  assert(found == "", found)
end

local function testAddingOrRemovingATypePasses()
  local found = findLines({
    "  ---@cast scene +MenuScene",
    "  ---@cast rows +table<string, MenuRow>",
    "  ---@cast value -string",
  })
  assert(found == "", found)
end

local function testAnnotationsInStringsAndProsePass()
  local found = findLines({
    "local line = \"---@cast scene MenuScene\"",
    "-- a cast such as ---@cast scene MenuScene hides where the class was lost",
  })
  assert(found == "", found)
end

local tests = {
  testACastToAClassIsFound,
  testAClassInsideACastTypeIsFound,
  testACastToAPlainTypePasses,
  testAddingOrRemovingATypePasses,
  testAnnotationsInStringsAndProsePass,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " class cast lint tests passed\n")
