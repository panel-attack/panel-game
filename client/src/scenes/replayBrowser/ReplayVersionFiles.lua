local class = require("common.lib.class")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayLibrary = require("client.src.ReplayLibrary")
local ReplayList = require("client.src.ReplayList")

-- The replay files the game saved in the folders of days under one engine version's folder, dated by their names until read
---@class ReplayVersionFiles
---@field library ReplayLibrary
---@field path string the version's folder
---@overload fun(library: ReplayLibrary, path: string): ReplayVersionFiles
local ReplayVersionFiles = class(
---@param self ReplayVersionFiles
---@param library ReplayLibrary
---@param path string
function(self, library, path)
  self.library = library
  self.path = path
end)

-- Returns the files played in the year, month or day, oldest first by their names; all of them when nil
---@param group ReplayDateGroup?
---@return ReplayNamedFile[]
function ReplayVersionFiles:getFiles(group)
  local files = {}
  for _, file in ipairs(self.library:getNamedFiles(self.path) or {}) do
    if file.dayFolder and (not group or group:contains(self.library:getDayKeyOfFile(file))) then
      files[#files + 1] = file
    end
  end
  return files
end

-- Returns the years, months or days the files of a year or month were played in, or all the files, oldest first
---@param level ReplayDateLevel
---@param within ReplayDateGroup?
---@return ReplayDateGroup[]
function ReplayVersionFiles:getDateGroups(level, within)
  local dayKeys = {}
  for i, file in ipairs(self:getFiles(within)) do
    dayKeys[i] = self.library:getDayKeyOfFile(file) or 0
  end
  return ReplayDateGroup.createAllContaining(level, dayKeys)
end

-- Returns the files of the day that are in the folder of the name in the folder of their day
---@param day ReplayDateGroup
---@param folderName string "" for those right in the folder of their day
---@return ReplayNamedFile[]
function ReplayVersionFiles:getFilesInDayFolder(day, folderName)
  local files = {}
  for _, file in ipairs(self:getFiles(day)) do
    if file.dayFolder == folderName then
      files[#files + 1] = file
    end
  end
  return files
end

-- Returns the names of the folders the day's files are in under the folder of their day, in order
---@param day ReplayDateGroup
---@return string[]
function ReplayVersionFiles:getDayFolderNames(day)
  local names, hasName = {}, {}
  for _, file in ipairs(self:getFiles(day)) do
    if file.dayFolder ~= "" and not hasName[file.dayFolder] then
      hasName[file.dayFolder] = true
      names[#names + 1] = file.dayFolder
    end
  end
  table.sort(names)
  return names
end

-- Returns the replays of the files read so far, oldest first
---@param files ReplayNamedFile[]
---@return ReplayEntry[]
function ReplayVersionFiles:getEntries(files)
  local entries = {}
  for _, file in ipairs(files) do
    entries[#entries + 1] = self.library:getEntry(file.path)
  end
  table.sort(entries, ReplayList.isOlder)
  return entries
end

-- Returns the day the version's replay was played on: as it says, else as its file's name says
---@param entry ReplayEntry
---@return integer?
function ReplayVersionFiles:getDayKeyOf(entry)
  return self.library:getDayKeyOf(entry) or ReplayLibrary.getFileDayKey(entry:getFileName())
end

-- Asks for the files to be read before the others
---@param files ReplayNamedFile[]
function ReplayVersionFiles:read(files)
  local paths = {}
  for i, file in ipairs(files) do
    paths[i] = file.path
  end
  self.library:readFiles(paths)
end

return ReplayVersionFiles
