local class = require("common.lib.class")
local ReplayEntry = require("client.src.ReplayEntry")
local ReplayListMenu = require("client.src.scenes.replayBrowser.ReplayListMenu")

---@class ReplayDroppedMenuOptions
---@field replay ReplayV3
---@field fileName string

-- A replay dropped on the game, named after its file, which isn't in the replays folder
---@class ReplayDroppedMenu : ReplayListMenu
---@field replay ReplayV3
---@field entries ReplayEntry[] the replay's only
---@overload fun(browser: ReplayBrowserScene, options: ReplayDroppedMenuOptions): ReplayDroppedMenu
local ReplayDroppedMenu = class(
---@param self ReplayDroppedMenu
---@param browser ReplayBrowserScene
---@param options ReplayDroppedMenuOptions
function(self, browser, options)
  self.replay = options.replay
  self.entries = {ReplayEntry.createFromReplay(options.fileName, options.replay)}
end, ReplayListMenu)

---@return string
function ReplayDroppedMenu:getTitle()
  return self.entries[1]:getFileName()
end

---@return integer
function ReplayDroppedMenu:getChangeCount()
  return 0
end

---@return ReplayEntry[]
function ReplayDroppedMenu:getEntries()
  return self.entries
end

-- Returns none, as the similar replays are searched for in the replays folder, which doesn't hold the dropped one
---@return ReplayEntry?
function ReplayDroppedMenu:getSelectedEntry()
  return nil
end

-- Returns the row of the dropped replay, which watches it without reading its file again
---@param entry ReplayEntry
---@param showsModeIcon boolean
---@return ReplayBrowserRow
function ReplayDroppedMenu:getReplayRow(entry, showsModeIcon)
  local row = ReplayListMenu.getReplayRow(self, entry, showsModeIcon)
  row.open = function()
    self.browser:playReplay(self.replay)
  end
  return row
end

return ReplayDroppedMenu
