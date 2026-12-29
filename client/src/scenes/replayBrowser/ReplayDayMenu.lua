local class = require("common.lib.class")
local ReplayLibrary = require("client.src.ReplayLibrary")
local ReplayListMenu = require("client.src.scenes.replayBrowser.ReplayListMenu")
local ReplaySearchMenu = require("client.src.scenes.replayBrowser.ReplaySearchMenu")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

---@class ReplayDayMenuOptions
---@field files ReplayVersionFiles
---@field day ReplayDateGroup
---@field folderName string? the folder of their day its replays are in, nil for the menu of the whole day

-- A day of an engine version's replays, or those that don't say when: a row searching the day, the folders the replays are in, then
-- those right in the day's folder; or one of those folders
---@class ReplayDayMenu : ReplayListMenu
---@field files ReplayVersionFiles
---@field day ReplayDateGroup
---@field folderName string?
---@overload fun(browser: ReplayBrowserScene, options: ReplayDayMenuOptions): ReplayDayMenu
local ReplayDayMenu = class(
---@param self ReplayDayMenu
---@param browser ReplayBrowserScene
---@param options ReplayDayMenuOptions
function(self, browser, options)
  self.files = options.files
  self.day = options.day
  self.folderName = options.folderName
  if self.folderName then
    self.folderFacts = ReplayTextFormatter.getDayFolderFacts(self.folderName)
  end
  self.files:read(self:getOwnFiles())
  self:startHoldingReplays()
end, ReplayListMenu)

---@return string
function ReplayDayMenu:getTitle()
  if self.folderName then
    return ReplayTextFormatter.getDayFolderTitle(self.folderName)
  end
  return self.day:getTitle()
end

-- Returns the files the menu lists the replays of
---@return ReplayNamedFile[]
function ReplayDayMenu:getOwnFiles()
  return self.files:getFilesInDayFolder(self.day, self.folderName or "")
end

---@return ReplayEntry[]
function ReplayDayMenu:getEntries()
  return self.files:getEntries(self:getOwnFiles())
end

---@return integer?
function ReplayDayMenu:getFileCount()
  return #self:getOwnFiles()
end

---@return boolean
function ReplayDayMenu:isOfOneDay()
  return not self.day:isUnknown()
end

---@param name string
---@return string
local function getDayFolderRowKey(name)
  return "dayFolder:" .. name
end

---@return ReplayBrowserRow[]
function ReplayDayMenu:createRows()
  local rows = {}
  if not self.day:isUnknown() then
    rows[1] = self:getSearchRow(function()
      return ReplaySearchMenu.createForDates(self.browser, self.files, self.day)
    end)
  end
  if not self.folderName then
    for _, name in ipairs(self.files:getDayFolderNames(self.day)) do
      rows[#rows + 1] = self:getOpeningRow(getDayFolderRowKey(name), ReplayTextFormatter.getDayFolderTitle(name), function()
        return ReplayDayMenu(self.browser, {files = self.files, day = self.day, folderName = name})
      end)
    end
  end
  if not self:isHoldingReplays() then
    self:addReplayRows(rows)
  end
  return rows
end

---@return integer
function ReplayDayMenu:getChangeCount()
  local changeCount = ReplayListMenu.getChangeCount(self)
  return self:isHoldingReplays() and changeCount or changeCount + 1
end

---@param entry ReplayEntry
---@return ReplayOpeningRow?
function ReplayDayMenu:getRowTowards(entry)
  if self.folderName then
    return nil
  end
  local name = ReplayLibrary.getDayFolder(entry:getFolder():sub(#self.files.path + 2))
  return name and self.openingRows[getDayFolderRowKey(name)]
end

return ReplayDayMenu
