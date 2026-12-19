-- Finds the assignments a diff adds that chain more than one and or or, such as `x = a and b or c`: a reader has to
-- work out which operator binds first and what each value falls back to. Only added lines are checked.
local DiffLines = require("DiffLines")

local LogicChainLint = {}

local MESSAGE = "chains more than one and or or in an assignment; use an if or name the parts with locals"

---@class LintProblem
---@field path string the file, from the repository's root
---@field line integer the line in the file after the change
---@field message string what is wrong and what to do

-- Returns the line's code with its strings, long strings included, blanked and its comment cut off
---@param text string a line of Lua
---@return string
local function readCode(text)
  local code = {}
  local i = 1
  while i <= #text do
    local character = text:sub(i, i)
    if character == "\"" or character == "'" then
      local stringStart = i
      i = i + 1
      while i <= #text and text:sub(i, i) ~= character do
        if text:sub(i, i) == "\\" then
          i = i + 2
        else
          i = i + 1
        end
      end
      code[#code + 1] = string.rep(" ", math.min(i, #text) - stringStart + 1)
    elseif text:find("^%[=*%[", i) then
      local _, closeEnd = text:find("]" .. text:match("^%[(=*)%[", i) .. "]", i, true)
      if not closeEnd then
        break
      end
      code[#code + 1] = string.rep(" ", closeEnd - i + 1)
      i = closeEnd
    elseif text:sub(i, i + 1) == "--" then
      break
    else
      code[#code + 1] = character
    end
    i = i + 1
  end
  return table.concat(code)
end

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
    if diffLine.isAdded and path and path:find("%.lua$") and DiffLines.isWrittenHere(path) then
      local code = readCode(diffLine.text)
      if isAssignment(code) and countAndOr(code) > 1 then
        problems[#problems + 1] = {path = path, line = diffLine.line, message = MESSAGE}
      end
    end
  end
  return problems
end

return LogicChainLint
