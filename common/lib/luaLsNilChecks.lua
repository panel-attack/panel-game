-- Extends the language server's need-check-nil, loaded by luaLsPlugin.lua into its process. It uses internal modules, so run
-- tools/lint/LuaLsNilChecksTests.lua before moving to another version of it.
local files = require("files")
local guide = require("parser.guide")
local vm = require("vm")
local await = require("await")
local workspace = require("workspace")

local FIELD_TYPES = {getfield = true, getindex = true, getmethod = true}
local TYPES_THAT_ERROR_ON_NIL = {"getfield", "getmethod", "getindex", "setfield", "setmethod", "setindex", "call"}

-- Returns the file and line a declaration is on, such as "client/src/Game.lua:85", nil when it is in a library
---@param declaration table
---@return string?
local function describePlace(declaration)
  local path, isInWorkspace = workspace.getRelativePath(guide.getUri(declaration))
  if not isInWorkspace then
    return nil
  end
  return path .. ":" .. (guide.rowColOf(declaration.start) + 1)
end

-- Returns what a local was last given where it is declared, and any other expression as it is
---@param expression table
---@return table
local function findOrigin(expression)
  local value = expression.type == "getlocal" and expression.node.value
  if not value then
    return expression
  end
  if value.type == "select" then
    return value.vararg
  end
  return value
end

-- Returns the place of the field's annotation that allows nil, or of the function's definition, nil when neither is found
---@param expression table
---@param declarationType "doc.field" | "function"
---@return string?
local function findDeclarationPlace(expression, declarationType)
  for _, declaration in ipairs(vm.getDefs(expression)) do
    if declaration.type == declarationType and (declarationType == "function" or vm.compileNode(declaration):hasFalsy()) then
      return describePlace(declaration)
    end
  end
end

-- Says where the nil comes from and how to fix it there
---@param expression table what is used while it can be nil
---@return string
local function describeFix(expression)
  local origin = findOrigin(expression)
  if FIELD_TYPES[origin.type] then
    local place = findDeclarationPlace(origin, "doc.field")
    return "`" .. tostring(guide.getKeyName(origin)) .. "`" .. (place and " (" .. place .. ")" or "") .. " can be nil. If it must be "
      .. "set here, drop the `?` and set it in the constructor or have the caller pass it. If nil is normal, copy it to a local "
      .. "and check that with `if`."
  elseif origin.type == "call" then
    local place = findDeclarationPlace(origin.node, "function")
    return "`" .. tostring(guide.getKeyName(origin.node)) .. "`" .. (place and " (" .. place .. ")" or "") .. " can return nil. If "
      .. "it can't here, have the caller pass the value or make the function always return one. If nil is normal, keep the "
      .. "result in a local and check that with `if`."
  end
  return "This can be nil. If it must be set here, set it where it is declared. If nil is normal, check it with `if`."
end

-- Reports each use of a field or a call's result that can be nil
---@param uri string
---@param ast table
---@param report fun(problem: table)
local function findUncheckedFields(uri, ast, report)
  for _, useType in ipairs(TYPES_THAT_ERROR_ON_NIL) do
    guide.eachSourceType(ast, useType, function(use)
      await.delay()
      local used = use.node
      if not used or not (FIELD_TYPES[used.type] or used.type == "call") then
        return
      end
      if vm.compileNode(used):hasFalsy() and not vm.getInfer(used):hasType(uri, "any") then
        report({start = used.start, finish = used.finish, message = describeFix(used)})
      end
    end)
  end
end

-- The language server's own need-check-nil only looks at locals. This adds fields and calls' results to it, rather than
-- being a check with its own name, because the language server drops all of .luarc.json's check settings for a name it doesn't know.
local findUncheckedLocals = require("core.diagnostics.need-check-nil")
package.loaded["core.diagnostics.need-check-nil"] = function(uri, report)
  local state = files.getState(uri)
  if not state then
    return
  end
  findUncheckedLocals(uri, function(problem)
    guide.eachSourceContain(state.ast, problem.start, function(source)
      if source.type == "getlocal" and source.start == problem.start then
        problem.message = describeFix(source)
      end
    end)
    report(problem)
  end)
  findUncheckedFields(uri, state.ast, report)
end
