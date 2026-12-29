-- Checks a small workspace with lua-language-server and the plugin of .luarc.json. Run from the repository's root, with the
-- language server's path when it isn't on the PATH: luajit tools/lint/LuaLsNilChecksTests.lua [path]
package.path = "common/lib/?.lua;" .. package.path
local json = require("dkjson")

local languageServer = arg[1] or "lua-language-server"

---@param command string
---@return string output
local function runCommand(command)
  local pipe = assert(io.popen(command))
  local output = pipe:read("*a")
  pipe:close()
  return output
end

---@param path string
---@param text string
local function writeFile(path, text)
  local file = assert(io.open(path, "w"))
  file:write(text)
  file:close()
end

local SOURCE = [[
---@class Size
---@field width number

---@class Picture
---@field size Size?
---@field frame Size
local Picture = {}

---@return Size?
function Picture:findSize()
  return self.size
end

function Picture:getWidthOfField()
  return self.size.width
end

function Picture:getWidthOfResult()
  return self:findSize().width
end

function Picture:getWidthOfLocal()
  local size = self.size
  return size.width
end

function Picture:getWidthOfCheckedLocal()
  local size = self.size
  if size then
    return size.width
  end
end

function Picture:getWidthOfFrame()
  return self.frame.width
end
]]

-- Returns what the language server says about the source by line number, and the source's lines
---@return table<integer, {code: string, message: string}> found
---@return string[] lines
local function checkSource()
  local root = runCommand("pwd"):gsub("%s+$", "")
  local folder = runCommand("mktemp -d"):gsub("%s+$", "")
  writeFile(folder .. "/Picture.lua", SOURCE)
  writeFile(folder .. "/.luarc.json", json.encode({
    ["runtime.plugin"] = root .. "/common/lib/luaLsPlugin.lua",
    ["diagnostics.neededFileStatus"] = {["need-check-nil"] = "Any"},
  }))
  runCommand("\"" .. languageServer .. "\" --check " .. folder .. " --checklevel Hint --check_format json --check_out_path "
    .. folder .. "/check.json --logpath " .. folder .. "/log 2>&1")
  local lines = {}
  for line in SOURCE:gmatch("([^\n]*)\n") do
    lines[#lines + 1] = line
  end
  local file = assert(io.open(folder .. "/check.json"), "the language server wrote no results")
  local results = json.decode(file:read("*a"))
  file:close()
  runCommand("rm -r " .. folder)
  local found = {}
  for _, problems in pairs(results) do
    for _, problem in ipairs(problems) do
      found[problem.range.start.line + 1] = problem
    end
  end
  return found, lines
end

local found, lines = checkSource()

---@param functionName string
---@return {code: string, message: string}?
local function findProblemIn(functionName)
  for number, line in ipairs(lines) do
    if line:find("function Picture:" .. functionName .. "(", 1, true) then
      for inside = number + 1, #lines do
        if found[inside] then
          return found[inside]
        elseif lines[inside] == "end" then
          return nil
        end
      end
    end
  end
  error("no function " .. functionName)
end

---@param functionName string
---@param text string what the message names
local function assertProblem(functionName, text)
  local problem = findProblemIn(functionName)
  assert(problem, functionName .. " has no problem")
  assert(problem.code == "need-check-nil", functionName .. " has " .. problem.code)
  assert(problem.message:find(text, 1, true), problem.message)
end

local function testAFieldThatCanBeNilIsFoundWithoutALocal()
  assertProblem("getWidthOfField", "`size` (Picture.lua:5) can be nil")
end

local function testAResultThatCanBeNilIsFoundWithoutALocal()
  assertProblem("getWidthOfResult", "`findSize` (Picture.lua:10) can return nil")
end

local function testAnUncheckedLocalNamesTheFieldItCameFrom()
  assertProblem("getWidthOfLocal", "`size` (Picture.lua:5) can be nil")
end

local function testACheckedLocalPasses()
  assert(not findProblemIn("getWidthOfCheckedLocal"))
end

local function testAFieldThatIsAlwaysSetPasses()
  assert(not findProblemIn("getWidthOfFrame"))
end

local tests = {
  testAFieldThatCanBeNilIsFoundWithoutALocal,
  testAResultThatCanBeNilIsFoundWithoutALocal,
  testAnUncheckedLocalNamesTheFieldItCameFrom,
  testACheckedLocalPasses,
  testAFieldThatIsAlwaysSetPasses,
}
for _, test in ipairs(tests) do
  test()
end
io.stdout:write(#tests .. " language server nil check tests passed\n")
