-- Finds the class descriptions a diff adds below their ---@class line, where they are easily missed after the fields or read as
-- part of one. A description goes above the ---@class line.
local DiffLines = require("DiffLines")

local ClassDescriptionLint = {}

local MESSAGE = "describes a class below its ---@class line; move the description above that line"

-- Returns the descriptions the diff adds below a ---@class line it adds, by their first line, in the diff's order
---@param diff string the output of git diff -U0
---@return LintProblem[]
function ClassDescriptionLint.findProblems(diff)
  local problems = {}
  local isInClass = false
  local previousPath, previousLine, previousText
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local path = diffLine.path
    if diffLine.isAdded and path and path:find("%.lua$") then
      local text = diffLine.text
      local isNextLine = path == previousPath and diffLine.line == previousLine + 1
      if text:find("^%s*%-%-%-@class%s") then
        isInClass = true
      elseif not isNextLine or not text:find("^%s*%-%-") then
        isInClass = false
      elseif isInClass then
        -- with three dashes, only the line right below the class describes it; further down it goes on with a field
        local isBelowClassLine = previousText:find("^%s*%-%-%-@class%s") and not text:find("^%s*%-%-%-%s*[@|]")
        if isBelowClassLine or not text:find("^%s*%-%-%-") then
          problems[#problems + 1] = {path = path, line = diffLine.line, message = MESSAGE}
          isInClass = false
        end
      end
      previousPath, previousLine, previousText = path, diffLine.line, text
    end
  end
  return problems
end

return ClassDescriptionLint
