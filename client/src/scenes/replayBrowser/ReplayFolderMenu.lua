local class = require("common.lib.class")
local ReplayLibrary = require("client.src.ReplayLibrary")
local ReplayListMenu = require("client.src.scenes.replayBrowser.ReplayListMenu")
local ReplaySearchMenu = require("client.src.scenes.replayBrowser.ReplaySearchMenu")

---@class ReplayFolderMenuOptions
---@field path string

-- A folder: a row searching it, its folders by name, then the replays right in it
---@class ReplayFolderMenu : ReplayListMenu
---@field path string
---@field list ReplayList the replays right in it, read while the menu is shown
---@overload fun(browser: ReplayBrowserScene, options: ReplayFolderMenuOptions): ReplayFolderMenu
local ReplayFolderMenu = class(
---@param self ReplayFolderMenu
---@param browser ReplayBrowserScene
---@param options ReplayFolderMenuOptions
function(self, browser, options)
  self.path = options.path
  self.list = self.library:getFolder(self.path)
  self.library:readFolder(self.path)
  self:startHoldingReplays()
end, ReplayListMenu)

---@return string
function ReplayFolderMenu:getTitle()
  return self.path:match("[^/]*$")
end

---@return ReplayEntry[]
function ReplayFolderMenu:getEntries()
  return self.list:getSortedEntries()
end

---@return integer?
function ReplayFolderMenu:getFileCount()
  local listing = self.library:getFolderListing(self.path)
  return listing and listing.fileCount
end

---@return integer? oldestDay
---@return integer? newestDay
function ReplayFolderMenu:getDaysSpannedByNames()
  local listing = self.library:getFolderListing(self.path)
  if not (listing and listing.oldestFileName and listing.newestFileName) then
    return nil
  end
  return ReplayLibrary.getFileDayKey(listing.oldestFileName), ReplayLibrary.getFileDayKey(listing.newestFileName)
end

-- Returns whether the folder is known to have no replays and no folders
---@return boolean
function ReplayFolderMenu:isKnownEmpty()
  return self:getFileCount() == 0
end

-- The rows above the folder's own: the one searching it
---@return ReplayBrowserRow[]
function ReplayFolderMenu:createRowsAboveFolders()
  return {self:getOpeningRow("search", loc("rp_search"), function()
    return ReplaySearchMenu(self.browser, {filter = {folder = self.path}})
  end)}
end

-- Returns the key of the row of the folder of the name in the folder
---@param name string
---@return string
local function getFolderRowKey(name)
  return "folder:" .. name
end

-- Returns whether the folder's row opens it, rather than other rows showing what it holds
---@param name string
---@return boolean
function ReplayFolderMenu:isFolderListed(name)
  return true
end

-- Adds a row for each folder in the folder
---@param rows ReplayBrowserRow[]
function ReplayFolderMenu:addFolderRows(rows)
  local listing = self.library:getFolderListing(self.path)
  for _, name in ipairs(listing and listing.folders or {}) do
    if self:isFolderListed(name) then
      rows[#rows + 1] = self:getOpeningRow(getFolderRowKey(name), name, function()
        return self.browser:createFolderMenu(self.path .. "/" .. name)
      end)
    end
  end
end

---@return ReplayBrowserRow[]
function ReplayFolderMenu:createRows()
  local rows = self:createRowsAboveFolders()
  local rowCountAbove = #rows
  self:addFolderRows(rows)
  if self:isHoldingReplays() then
    return rows
  end
  self:addReplayRows(rows)
  if #rows == rowCountAbove and self:isKnownEmpty() then
    local none = self:getCachedRow("none", function()
      return {}
    end)
    none.title = loc("rp_none")
    rows[#rows + 1] = none
  end
  return rows
end

---@return integer
function ReplayFolderMenu:getChangeCount()
  local changeCount = self.list.changeCount + self.library.readingChangeCount
  return self:isHoldingReplays() and changeCount or changeCount + 1
end

---@param entry ReplayEntry
---@return ReplayBrowserRow?
function ReplayFolderMenu:getRowTowards(entry)
  self.library:listFolderNow(self.path)
  self:refresh()
  local name = entry:getFolder():sub(#self.path + 2):match("^[^/]+")
  return name and self.rowCache[getFolderRowKey(name)]
end

return ReplayFolderMenu
