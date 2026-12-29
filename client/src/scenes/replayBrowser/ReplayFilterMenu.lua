local class = require("common.lib.class")
local ReplayMenu = require("client.src.scenes.replayBrowser.ReplayMenu")

---@class ReplayFilterMenuOptions
---@field query ReplayQuery

-- A menu over a search that shows or changes its filter, whose counts follow the search
---@class ReplayFilterMenu : ReplayMenu
---@field query ReplayQuery
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterMenuOptions): ReplayFilterMenu
local ReplayFilterMenu = class(
---@param self ReplayFilterMenu
---@param browser ReplayBrowserScene
---@param options ReplayFilterMenuOptions
function(self, browser, options)
  self.query = options.query
end, ReplayMenu)

---@return integer
function ReplayFilterMenu:getChangeCount()
  return self.query:getChangeCount()
end

-- Starts on the row picked, or else the first one past the row removing the filter, which is never selected by chance
---@return ReplayBrowserRow?
function ReplayFilterMenu:getStartingRow()
  local rows = self.page.shownRows
  for _, row in ipairs(rows) do
    if row.isChecked == true then
      return row --[[@as ReplayBrowserRow]]
    end
  end
  if rows[1] == self.rowCache.remove and rows[2] then
    return rows[2] --[[@as ReplayBrowserRow]]
  end
  return rows[1] --[[@as ReplayBrowserRow]]
end

function ReplayFilterMenu:update()
  self.query:continueSearching()
end

return ReplayFilterMenu
