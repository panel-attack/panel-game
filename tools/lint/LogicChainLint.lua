-- Finds the assignments and returns a diff adds that chain more than one and or or, such as `x = a and b or c`, and the
-- conditions that mix and with or: a reader has to work out which operator binds first and what each value falls back to.
-- Only added lines are checked.
local DiffLines = require("DiffLines")
local LuaLine = require("LuaLine")

local LogicChainLint = {}

local CHAIN_MESSAGE = "chains more than one and or or in an assignment or return; use an if or name the parts with locals"
local MIX_MESSAGE = "mixes and with or in a condition; name the parts with locals"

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
---@param word string
---@return integer
local function countWord(code, word)
  local _, count = code:gsub("%f[%w_]" .. word .. "%f[^%w_]", "")
  return count
end

---@param code string a line's code with its strings blanked and its comment cut off
---@return boolean # whether the line's condition, up to its then or do, has both an and and an or
local function hasMixedCondition(code)
  for _, keyword in ipairs({"if", "elseif", "while", "until"}) do
    local condition = code:match("%f[%w_]" .. keyword .. "%f[^%w_](.*)")
    if condition then
      condition = condition:gsub("%f[%w_]then%f[^%w_].*", ""):gsub("%f[%w_]do%f[^%w_].*", "")
      return countWord(condition, "and") > 0 and countWord(condition, "or") > 0
    end
  end
  return false
end

---@param code string a line's code with its strings blanked and its comment cut off
---@return string? # what is wrong with the line, nil if nothing is
local function findProblem(code)
  local returned = code:match("%f[%w_]return%f[^%w_](.*)")
  local chained = returned
  if not returned and isAssignment(code) then
    chained = code
  end
  if chained and countWord(chained, "and") + countWord(chained, "or") > 1 then
    return CHAIN_MESSAGE
  elseif hasMixedCondition(code) then
    return MIX_MESSAGE
  end
end

-- Returns the lines the diff adds that chain or mix and and or, in the diff's order
---@param diff string the output of git diff -U0
---@return LintProblem[]
function LogicChainLint.findProblems(diff)
  local problems = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local path = diffLine.path
    if diffLine.isAdded and path and path:find("%.lua$") then
      local message = findProblem((LuaLine.split(diffLine.text)))
      if message then
        problems[#problems + 1] = {path = path, line = diffLine.line, message = message}
      end
    end
  end
  return problems
end

return LogicChainLint
