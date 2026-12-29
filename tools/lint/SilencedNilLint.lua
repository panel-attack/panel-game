-- Finds the annotations a diff adds that hide a nil from the language server instead of fixing where it comes from.
local DiffLines = require("DiffLines")
local LuaLine = require("LuaLine")

local SilencedNilLint = {}

local NIL_CHECKS = {"need-check-nil", "undefined-field"}

local FIX = "; set the value where it is declared, or check a local with if when nil is normal"

-- Returns the annotation a comment holds, such as "cast name -nil", nil when it is prose
---@param comment string
---@return string?
local function findAnnotation(comment)
  return comment:match("^%-%-%-%s*@(.*)") or comment:match("^%-%-%[=*%[%s*@(.-)%]=*%]")
end

---@param annotation string
---@return boolean
local function isCastRemovingNil(annotation)
  local types = annotation:match("^cast%s+%S+%s+(.*)")
  return types ~= nil and (types:find("%-%s*nil%f[^%w_]") ~= nil or types:find("%-%s*%?") ~= nil)
end

-- Returns whether the annotation turns off a check that finds nils, by name or by turning off every check
---@param annotation string
---@return boolean
local function isDisablingNilCheck(annotation)
  local checks = annotation:match("^diagnostic%s+disable[%a%-]*(.*)")
  if not checks then
    return false
  end
  if not checks:find(":", 1, true) then
    return true
  end
  for _, name in ipairs(NIL_CHECKS) do
    if checks:find(name, 1, true) then
      return true
    end
  end
  return false
end

-- Returns the annotations the diff adds that hide a nil, in the diff's order
---@param diff string the output of git diff -U0
---@return LintProblem[]
function SilencedNilLint.findProblems(diff)
  local problems = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local path = diffLine.path
    if diffLine.isAdded and path and path:find("%.lua$") then
      local _, comment = LuaLine.split(diffLine.text)
      local annotation = findAnnotation(comment)
      if annotation and isCastRemovingNil(annotation) then
        problems[#problems + 1] = {path = path, line = diffLine.line, message = "casts a nil away" .. FIX}
      elseif annotation and isDisablingNilCheck(annotation) then
        problems[#problems + 1] = {path = path, line = diffLine.line, message = "turns off a check that finds nils" .. FIX}
      end
    end
  end
  return problems
end

return SilencedNilLint
