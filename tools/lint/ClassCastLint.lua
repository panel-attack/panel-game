-- Finds the annotations a diff adds that cast a value to a class, such as a scene to MenuScene: the class was lost where the value
-- was stored or returned, and that is the place to fix.
local DiffLines = require("DiffLines")
local LuaLine = require("LuaLine")

local ClassCastLint = {}

local FIX = "; keep the object you created, declare the type where the value comes from, or tell the object what to do and let its "
  .. "class decide, see Casting to a class in CONTRIBUTING.md"

-- Returns the annotations a comment holds, such as "cast scene MenuScene", none when it is prose
---@param comment string from its dashes to the end of the line, code after a block comment included
---@return string[]
local function listAnnotations(comment)
  local annotations = {}
  if comment:find("^%-%-%[=*%[") then
    for annotation in comment:gmatch("%-%-%[=*%[%s*@(.-)%]=*%]") do
      annotations[#annotations + 1] = annotation
    end
  else
    annotations[1] = comment:match("^%-%-%-%s*@(.*)")
  end
  return annotations
end

-- Returns the first class an annotation casts to, on its own or in a union, list or table; nil when it casts to none. Class names
-- start with a capital, LÖVE's after love. A type the cast only adds with + or takes away with - doesn't count.
---@param annotation string
---@return string?
local function findCastClass(annotation)
  local types = annotation:match("^cast%s+%S+%s+(.*)") or annotation:match("^as%s+(.*)")
  if not types then
    return nil
  end
  types = types:gsub("[+-]%s*[%w_%.]+%b<>", ""):gsub("[+-]%s*[%w_%.]+", "")
  for name in types:gmatch("[%a_][%w_%.]*") do
    if name:find("^%u") or name:find("^love%.%u") then
      return name
    end
  end
end

-- Returns the casts to a class the diff adds, in the diff's order
---@param diff string the output of git diff -U0
---@return LintProblem[]
function ClassCastLint.findProblems(diff)
  local problems = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local path = diffLine.path
    if diffLine.isAdded and path and path:find("%.lua$") then
      local _, comment = LuaLine.split(diffLine.text)
      for _, annotation in ipairs(listAnnotations(comment)) do
        local className = findCastClass(annotation)
        if className then
          problems[#problems + 1] = {path = path, line = diffLine.line, message = "casts a value to " .. className .. FIX}
        end
      end
    end
  end
  return problems
end

return ClassCastLint
