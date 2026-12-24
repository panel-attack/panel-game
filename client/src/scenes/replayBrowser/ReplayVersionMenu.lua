local class = require("common.lib.class")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayDateMenu = require("client.src.scenes.replayBrowser.ReplayDateMenu")
local ReplayFolderMenu = require("client.src.scenes.replayBrowser.ReplayFolderMenu")
local ReplayVersionFiles = require("client.src.scenes.replayBrowser.ReplayVersionFiles")

-- The folder of an engine version's replays, whose years, by the player's own time, are in place of its folders of years
---@class ReplayVersionMenu : ReplayFolderMenu
---@field files ReplayVersionFiles
---@overload fun(browser: ReplayBrowserScene, options: ReplayFolderMenuOptions): ReplayVersionMenu
local ReplayVersionMenu = class(
---@param self ReplayVersionMenu
---@param browser ReplayBrowserScene
---@param options ReplayFolderMenuOptions
function(self, browser, options)
  self.files = ReplayVersionFiles(self.library, self.path)
  self.library:listNames(self.path)
end, ReplayFolderMenu)

---@param name string
---@return boolean
function ReplayVersionMenu:isFolderListed(name)
  return not name:match("^%d%d%d%d$")
end

---@param rows ReplayBrowserRow[]
function ReplayVersionMenu:addFolderRows(rows)
  ReplayFolderMenu.addFolderRows(self, rows)
  for _, year in ipairs(self.files:getDateGroups("year")) do
    rows[#rows + 1] = self:getDateGroupRow(year, function()
      return ReplayDateMenu.createFor(self.browser, self.files, year)
    end)
  end
end

---@return boolean
function ReplayVersionMenu:isKnownEmpty()
  return ReplayFolderMenu.isKnownEmpty(self) and self.library:getNamedFiles(self.path) ~= nil
end

---@return integer
function ReplayVersionMenu:getChangeCount()
  return ReplayFolderMenu.getChangeCount(self) + self.library.changeCount
end

---@param entry ReplayEntry
---@return ReplayOpeningRow?
function ReplayVersionMenu:getRowTowards(entry)
  self.library:listNamesNow(self.path)
  local folderRow = ReplayFolderMenu.getRowTowards(self, entry)
  if folderRow or entry:getFolder() == self.path then
    return folderRow
  end
  return self:getRowOfDateGroup(ReplayDateGroup.createContaining("year", self.files:getDayKeyOf(entry)))
end

return ReplayVersionMenu
