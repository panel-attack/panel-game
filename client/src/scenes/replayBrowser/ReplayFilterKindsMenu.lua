local class = require("common.lib.class")
local ReplayFilterEditors = require("client.src.scenes.replayBrowser.ReplayFilterEditors")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplayFilterMenu = require("client.src.scenes.replayBrowser.ReplayFilterMenu")

---@class ReplayFilterKindsMenuOptions : ReplayFilterMenuOptions
---@field searchMenu ReplaySearchMenu

-- The kinds of filter a search can have, each opening its editor in the menu's place, so a back from the editor returns to the
-- search
---@class ReplayFilterKindsMenu : ReplayFilterMenu
---@field searchMenu ReplaySearchMenu
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterKindsMenuOptions): ReplayFilterKindsMenu
local ReplayFilterKindsMenu = class(
---@param self ReplayFilterKindsMenu
---@param browser ReplayBrowserScene
---@param options ReplayFilterKindsMenuOptions
function(self, browser, options)
  self.searchMenu = options.searchMenu
end, ReplayFilterMenu)

---@return string
function ReplayFilterKindsMenu:getTitle()
  return loc("rp_add_filter")
end

---@return ReplayBrowserRow[]
function ReplayFilterKindsMenu:createRows()
  local rows = {}
  for i, kind in ipairs(ReplayFilterKind.ALL) do
    rows[i] = self:getActionRow(kind, loc(kind.title), function()
      self.browser:replaceMenu(ReplayFilterEditors.create(self.searchMenu, kind))
    end)
    rows[i].badge = nil
    if kind:isInUse(self.query.filter) then
      rows[i].badge = kind.describe(self.query.filter)
    end
  end
  return rows
end

return ReplayFilterKindsMenu
