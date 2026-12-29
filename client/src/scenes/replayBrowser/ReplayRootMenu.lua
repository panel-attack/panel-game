local class = require("common.lib.class")
local ui = require("client.src.ui")
local ReplayFolderMenu = require("client.src.scenes.replayBrowser.ReplayFolderMenu")

-- The browser's first menu, the replays folder, which also goes to the latest replay and switches revealing the results
---@class ReplayRootMenu : ReplayFolderMenu
---@overload fun(browser: ReplayBrowserScene, options: ReplayFolderMenuOptions): ReplayRootMenu
local ReplayRootMenu = class(
---@param self ReplayRootMenu
---@param browser ReplayBrowserScene
---@param options ReplayFolderMenuOptions
function(self, browser, options)
  self.followsLastRow = false
end, ReplayFolderMenu)

---@return string
function ReplayRootMenu:getTitle()
  return loc("menu_replays")
end

---@return ReplayBrowserRow?
function ReplayRootMenu:getStartingRow()
  return self.rowCache.latest
end

---@return ReplayBrowserRow[]
function ReplayRootMenu:createRowsAboveFolders()
  local rows = ReplayFolderMenu.createRowsAboveFolders(self)
  local latest = self:getActionRow("latest", loc("rp_go_to_latest"), function()
    self.browser:openLatestReplay()
  end)
  latest.isSetBack = self.browser.latestReplayPath == nil
  rows[#rows + 1] = latest
  rows[#rows + 1] = self:getCachedRow("results", function()
    local row = ui.SettingRows.createConfigSwitchRow("rp_show_results", "show_replay_results", function()
      self:refresh()
    end)
    return {title = row.title, translate = true, createItem = row.createItem}
  end)
  return rows
end

return ReplayRootMenu
