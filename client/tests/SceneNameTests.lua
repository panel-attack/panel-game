local Scene = require("client.src.scenes.Scene")
local logger = require("common.lib.logger")

local SCENES_FOLDER = "client/src/scenes"

---@param class table
---@return boolean
local function isSceneClass(class)
  local parent = rawget(class, "super")
  while parent do
    if parent == Scene then
      return true
    end
    parent = rawget(parent, "super")
  end
  return false
end

-- Every Lua file under the folder and its subfolders, as {path, fileName} with the file name lacking ".lua"
---@param folder string
---@param files {path: string, fileName: string}[]?
---@return {path: string, fileName: string}[]
local function luaFilesIn(folder, files)
  files = files or {}
  for _, item in ipairs(love.filesystem.getDirectoryItems(folder)) do
    local path = folder .. "/" .. item
    if love.filesystem.getInfo(path, "directory") then
      luaFilesIn(path, files)
    else
      local fileName = item:match("^(.+)%.lua$")
      if fileName then
        files[#files + 1] = {path = path, fileName = fileName}
      end
    end
  end
  return files
end

-- Each scene names itself after its file, ending in Scene, so a scene's name and its module always say the same thing
local function testEverySceneIsNamedAfterItsFileEndingInScene()
  local misnamed = {}
  local sceneCount = 0
  for _, file in ipairs(luaFilesIn(SCENES_FOLDER)) do
    local modulePath = file.path:gsub("%.lua$", ""):gsub("/", ".")
    local class = require(modulePath)
    if type(class) == "table" and isSceneClass(class) then
      sceneCount = sceneCount + 1
      local name = rawget(class, "name")
      if name ~= file.fileName or not name:find("Scene$") then
        misnamed[#misnamed + 1] = file.path .. " is named " .. tostring(name)
      end
    end
  end
  table.sort(misnamed)
  assert(sceneCount > 0, "no scenes were found under " .. SCENES_FOLDER)
  assert(#misnamed == 0, #misnamed .. " scenes are not named after their file ending in Scene:\n" .. table.concat(misnamed, "\n"))
  logger.trace("passed test testEverySceneIsNamedAfterItsFileEndingInScene")
end

testEverySceneIsNamedAfterItsFileEndingInScene()
