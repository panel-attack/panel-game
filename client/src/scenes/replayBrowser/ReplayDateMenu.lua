local class = require("common.lib.class")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayDayMenu = require("client.src.scenes.replayBrowser.ReplayDayMenu")
local ReplayMenu = require("client.src.scenes.replayBrowser.ReplayMenu")
local ReplaySearchMenu = require("client.src.scenes.replayBrowser.ReplaySearchMenu")

---@class ReplayDateMenuOptions
---@field files ReplayVersionFiles
---@field group ReplayDateGroup

-- A year or a month of an engine version's replays: a row searching them, then the months or the days they were played in
---@class ReplayDateMenu : ReplayMenu
---@field files ReplayVersionFiles
---@field group ReplayDateGroup
---@overload fun(browser: ReplayBrowserScene, options: ReplayDateMenuOptions): ReplayDateMenu
local ReplayDateMenu = class(
---@param self ReplayDateMenu
---@param browser ReplayBrowserScene
---@param options ReplayDateMenuOptions
function(self, browser, options)
  self.files = options.files
  self.group = options.group
  self.followsLastRow = true
end, ReplayMenu)

-- Returns the menu of the version's replays of the year, month or day
---@param browser ReplayBrowserScene
---@param files ReplayVersionFiles
---@param group ReplayDateGroup
---@return ReplayMenu
function ReplayDateMenu.createFor(browser, files, group)
  if group.level == "day" or group:isUnknown() then
    return ReplayDayMenu(browser, {files = files, day = group})
  end
  return ReplayDateMenu(browser, {files = files, group = group})
end

---@return string
function ReplayDateMenu:getTitle()
  return self.group:getTitle()
end

---@return ReplayBrowserRow?
function ReplayDateMenu:getStartingRow()
  return self.page.shownRows[#self.page.shownRows] --[[@as ReplayBrowserRow?]]
end

---@return ReplayBrowserRow[]
function ReplayDateMenu:createRows()
  local rows = {self:getOpeningRow("search", loc("rp_search"), function()
    return ReplaySearchMenu.createForDates(self.browser, self.files, self.group)
  end)}
  for _, group in ipairs(self.files:getDateGroups(self.group:getLevelWithin(), self.group)) do
    rows[#rows + 1] = self:getDateGroupRow(group, function()
      return ReplayDateMenu.createFor(self.browser, self.files, group)
    end)
  end
  return rows
end

---@param entry ReplayEntry
---@return ReplayBrowserRow?
function ReplayDateMenu:getRowTowards(entry)
  return self:getRowOfDateGroup(ReplayDateGroup.createContaining(self.group:getLevelWithin(), self.files:getDayKeyOf(entry)))
end

return ReplayDateMenu
