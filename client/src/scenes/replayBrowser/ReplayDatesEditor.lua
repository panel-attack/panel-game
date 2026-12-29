local class = require("common.lib.class")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayDayPicker = require("client.src.scenes.replayBrowser.ReplayDayPicker")
local ReplayFilterEditor = require("client.src.scenes.replayBrowser.ReplayFilterEditor")
local ReplayLibrary = require("client.src.ReplayLibrary")
local Time = require("common.lib.Time")

-- Returns the key of the day the days ago was, today for 0, in the player's time zone
---@param daysAgo integer
---@return integer
local function getDayKeyDaysAgo(daysAgo)
  local today = Time.getDate("*t")
  local date = Time.getDate("*t", os.time({year = today.year, month = today.month, day = today.day - daysAgo, hour = 12}))
  return ReplayLibrary.getDayKey(date.year, date.month, date.day)
end

---@return integer
local function getFirstDayOfYear()
  local firstDay = ReplayDateGroup.createContaining("year", getDayKeyDaysAgo(0)):getDays()
  return assert(firstDay, "this year has a first day")
end

---@type {title: string, getFirstDay: fun(): integer}[]
local LATEST_DAYS = {
  {title = "rp_today", getFirstDay = function() return getDayKeyDaysAgo(0) end},
  {title = "rp_last_7_days", getFirstDay = function() return getDayKeyDaysAgo(6) end},
  {title = "rp_last_30_days", getFirstDay = function() return getDayKeyDaysAgo(29) end},
  {title = "rp_this_year", getFirstDay = getFirstDayOfYear},
}

-- Sets the dates of a search's filter: the latest days, or the first and the last day
---@class ReplayDatesEditor : ReplayFilterEditor
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayDatesEditor
local ReplayDatesEditor = class(
---@param self ReplayDatesEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
end, ReplayFilterEditor)

-- Sets the first or the last day, nil for any, moving the other to it when it is past it
---@param key "fromDay"|"toDay"
---@param dayKey integer?
function ReplayDatesEditor:setBound(key, dayKey)
  self:set(function(filter)
    filter[key] = dayKey
    if filter.fromDay and filter.toDay and filter.fromDay > filter.toDay then
      filter.fromDay, filter.toDay = dayKey, dayKey
    end
  end)
end

-- Returns the row opening the picker of the first or the last day
---@param key "fromDay"|"toDay"
---@param title string localization key
---@return ReplayBrowserRow
function ReplayDatesEditor:getBoundRow(key, title)
  local row = self:getOpeningRow(key, loc(title), function()
    return ReplayDayPicker(self.browser, {query = self.query, editor = self, key = key, title = title})
  end)
  local dayKey = self.query.filter[key]
  row.badge = loc("rp_any")
  if dayKey then
    row.badge = ReplayDateGroup("day", dayKey):getTitle()
  end
  return row
end

---@param rows ReplayBrowserRow[]
function ReplayDatesEditor:addValueRows(rows)
  for _, latest in ipairs(LATEST_DAYS) do
    local row = self:getActionRow(latest.title, loc(latest.title), function()
      self:set(function(filter)
        filter.fromDay, filter.toDay = latest.getFirstDay(), nil
      end)
    end)
    row.isChecked = self.query.filter.fromDay == latest.getFirstDay() and self.query.filter.toDay == nil
    rows[#rows + 1] = row
  end
  rows[#rows + 1] = self:getBoundRow("fromDay", "rp_from")
  rows[#rows + 1] = self:getBoundRow("toDay", "rp_to")
end

return ReplayDatesEditor
