-- Finds the assignments a diff adds that chain more than one and or or, such as `x = a and b or c`: a reader has to
-- work out which operator binds first and what each value falls back to. Only added lines are checked.
local DiffLines = require("DiffLines")
local LuaLine = require("LuaLine")

local LogicChainLint = {}

local MESSAGE = "chains more than one and or or in an assignment; use an if or name the parts with locals"

---@class LintProblem
---@field path string the file, from the repository's root
---@field line integer the line in the file after the change
---@field message string what is wrong and what to do

---@param code string a line's code with its strings blanked and its comment cut off
---@return boolean # whether the line assigns: it has an = that is not part of ==, ~=, <= or >=
local function isAssignment(code)
  return code:find("[^=~<>]=[^=]") ~= nil
end

---@param code string
---@return integer
local function countAndOr(code)
  local count = 0
  for _ in code:gmatch("%f[%w_]and%f[^%w_]") do
    count = count + 1
  end
  for _ in code:gmatch("%f[%w_]or%f[^%w_]") do
    count = count + 1
  end
  return count
end

-- Returns the assignments the diff adds that chain more than one and or or, in the diff's order
---@param diff string the output of git diff -U0
---@return LintProblem[]
function LogicChainLint.findProblems(diff)
  local problems = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local path = diffLine.path
    if diffLine.isAdded and path and path:find("%.lua$") then
      local code = LuaLine.split(diffLine.text)
      if isAssignment(code) and countAndOr(code) > 1 then
        problems[#problems + 1] = {path = path, line = diffLine.line, message = MESSAGE}
      end
    end
  end
  return problems
end

return LogicChainLint
