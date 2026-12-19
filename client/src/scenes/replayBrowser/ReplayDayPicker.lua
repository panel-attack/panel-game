local class = require("common.lib.class")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplayFilterMenu = require("client.src.scenes.replayBrowser.ReplayFilterMenu")

---@class ReplayDayPickerOptions : ReplayFilterMenuOptions
---@field editor ReplayDatesEditor
---@field key "fromDay"|"toDay"
---@field title string localization key
---@field group ReplayDateGroup? the year or month whose months or days it lists, nil for the years

-- Picks the first or the last day of a search's dates, by the years, then the months, then the days replays were played in
---@class ReplayDayPicker : ReplayFilterMenu
---@field editor ReplayDatesEditor
---@field key "fromDay"|"toDay"
---@field title string localization key
---@field group ReplayDateGroup?
---@overload fun(browser: ReplayBrowserScene, options: ReplayDayPickerOptions): ReplayDayPicker
local ReplayDayPicker
ReplayDayPicker = class(
---@param self ReplayDayPicker
---@param browser ReplayBrowserScene
---@param options ReplayDayPickerOptions
function(self, browser, options)
  self.editor = options.editor
  self.key = options.key
  self.title = options.title
  self.group = options.group
end, ReplayFilterMenu)

---@return string
function ReplayDayPicker:getTitle()
  return self.group and self.group:getTitle() or loc(self.title)
end

-- Returns the years, months or days the picker lists
---@return ReplayDateGroup[]
function ReplayDayPicker:getGroups()
  local dayKeys = self.query:getInFolder().counts:getDayKeys()
  if not self.group then
    return ReplayDateGroup.createAllContaining("year", dayKeys)
  end
  local daysWithin = {}
  for _, dayKey in ipairs(dayKeys) do
    if self.group:contains(dayKey) then
      daysWithin[#daysWithin + 1] = dayKey
    end
  end
  return ReplayDateGroup.createAllContaining(self.group:getLevelWithin(), daysWithin)
end

-- Returns the row picking the day, or opening the months or days of the year or month
---@param group ReplayDateGroup
---@return ReplayBrowserRow
function ReplayDayPicker:getGroupRow(group)
  if group.level == "day" then
    local row = self:getActionRow(group.key, group:getTitle(), function()
      self.editor:setBound(self.key, group.key)
    end)
    row.isChecked = self.query.filter[self.key] == group.key
    return row
  end
  return self:getDateGroupRow(group, function()
    return ReplayDayPicker(self.browser, {query = self.query, editor = self.editor, key = self.key, title = self.title,
                                          group = group})
  end)
end

---@return ReplayBrowserRow[]
function ReplayDayPicker:createRows()
  local rows = {}
  if not self.group then
    rows[1] = self:getActionRow("any", loc("rp_any"), function()
      self.editor:setBound(self.key, nil)
    end)
    rows[1].isChecked = self.query.filter[self.key] == nil
  end
  local counts = self.query:getFoundWithout(ReplayFilterKind.DATES).counts
  for _, group in ipairs(self:getGroups()) do
    local row = self:getGroupRow(group)
    row.badge = tostring(counts:countReplaysIn(group))
    rows[#rows + 1] = row
  end
  return rows
end

return ReplayDayPicker
