local class = require("common.lib.class")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")
require("common.lib.util")

local FRAMES_PER_SECOND = 60

---@class ReplayFilterKindOptions
---@field title string localization key of its name
---@field keys string[] the filter's parts it sets
---@field describe fun(filter: ReplayFilter): string writes its value in a filter it is in use in

-- One kind of filter a search can have, such as the mode: the parts of a ReplayFilter it sets, and how the browser writes them
---@class ReplayFilterKind
---@field title string localization key of its name
---@field keys string[]
---@field describe fun(filter: ReplayFilter): string
---@overload fun(options: ReplayFilterKindOptions): ReplayFilterKind
local ReplayFilterKind = class(
---@param self ReplayFilterKind
---@param options ReplayFilterKindOptions
function(self, options)
  self.title = options.title
  self.keys = options.keys
  self.describe = options.describe
end)

-- Returns whether the filter has any of the kind's parts
---@param filter ReplayFilter
---@return boolean
function ReplayFilterKind:isInUse(filter)
  for _, key in ipairs(self.keys) do
    if filter[key] ~= nil then
      return true
    end
  end
  return false
end

---@param filter ReplayFilter
function ReplayFilterKind:clear(filter)
  for _, key in ipairs(self.keys) do
    filter[key] = nil
  end
end

-- Sets the kind's parts of the filter to the other filter's
---@param from ReplayFilter
---@param to ReplayFilter
function ReplayFilterKind:copyParts(from, to)
  for _, key in ipairs(self.keys) do
    to[key] = from[key]
  end
end

---@class ReplayRangeFilterKindOptions
---@field title string localization key of its name
---@field minKey string the filter's part holding the least value
---@field maxKey string the filter's part holding the most value
---@field range {min: number, max: number, tickAmount: number} the sliders' values; an end means no bound
---@field formatValue fun(value: number): string
---@field note string? localization key of a note over its sliders

-- A kind of filter setting the least and the most of a number
---@class ReplayRangeFilterKind : ReplayFilterKind
---@field minKey string
---@field maxKey string
---@field range {min: number, max: number, tickAmount: number}
---@field formatValue fun(value: number): string
---@field note string?
---@overload fun(options: ReplayRangeFilterKindOptions): ReplayRangeFilterKind
local ReplayRangeFilterKind = class(
---@param self ReplayRangeFilterKind
---@param options ReplayRangeFilterKindOptions
function(self, options)
  self.minKey = options.minKey
  self.maxKey = options.maxKey
  self.range = options.range
  self.formatValue = options.formatValue
  self.note = options.note
  self.keys = {options.minKey, options.maxKey}
  self.describe = function(filter)
    return self:describeRange(filter[self.minKey], filter[self.maxKey])
  end
end, ReplayFilterKind)

-- Returns the range as "60 – 120", "60" when both ends are, with one end "60 or more", or "Any" with none
---@param least number?
---@param most number?
---@return string
function ReplayRangeFilterKind:describeRange(least, most)
  if least and least == most then
    return self.formatValue(least)
  elseif least and most then
    return self.formatValue(least) .. " – " .. self.formatValue(most)
  elseif least then
    return loc("rp_at_least", self.formatValue(least))
  elseif most then
    return loc("rp_at_most", self.formatValue(most))
  end
  return loc("rp_any")
end

---@param filter ReplayFilter
---@return string
local function describePlayers(filter)
  local names = {}
  for i, player in ipairs(filter.players) do
    names[i] = player.name
  end
  return table.concat(names, ", ")
end

---@param dayKey integer
---@return string
local function formatDay(dayKey)
  return ReplayDateGroup("day", dayKey):getTitle()
end

-- Returns the dates as "2025", "November 2026" or a day when they are exactly one, else their first and last day
---@param filter ReplayFilter
---@return string
local function describeDates(filter)
  local group = ReplayDateGroup.findExact(filter.fromDay, filter.toDay)
  if group then
    return group:getTitle()
  elseif filter.fromDay and filter.toDay then
    return formatDay(filter.fromDay) .. " – " .. formatDay(filter.toDay)
  elseif filter.fromDay then
    return loc("rp_from_day", formatDay(filter.fromDay))
  end
  return loc("rp_until_day", formatDay(filter.toDay))
end

---@param seconds number
---@return string
local function formatSeconds(seconds)
  return frames_to_time_string(seconds * FRAMES_PER_SECOND, false)
end

ReplayFilterKind.PLAYER = ReplayFilterKind({title = "rp_filter_player", keys = {"players"}, describe = describePlayers})
ReplayFilterKind.MODE = ReplayFilterKind({title = "rp_filter_mode", keys = {"mode"}, describe = function(filter)
  return ReplayTextFormatter.getNameOfMode(filter.mode)
end})
ReplayFilterKind.LEVEL = ReplayFilterKind({title = "rp_filter_level", keys = {"level"}, describe = function(filter)
  return tostring(filter.level)
end})
ReplayFilterKind.LENGTH = ReplayRangeFilterKind({title = "rp_filter_length", minKey = "minLengthSeconds",
                                                 maxKey = "maxLengthSeconds", range = {min = 0, max = 600, tickAmount = 10},
                                                 formatValue = formatSeconds})
ReplayFilterKind.ACTIONS = ReplayRangeFilterKind({title = "rp_filter_apm", minKey = "minActionsPerMinute",
                                                  maxKey = "maxActionsPerMinute", range = {min = 0, max = 800, tickAmount = 10},
                                                  formatValue = tostring, note = "rp_apm_recorded"})
ReplayFilterKind.GARBAGE = ReplayRangeFilterKind({title = "rp_filter_gpm", minKey = "minGarbagePerMinute",
                                                  maxKey = "maxGarbagePerMinute", range = {min = 0, max = 40, tickAmount = 1},
                                                  formatValue = tostring, note = "rp_gpm_recorded"})
ReplayFilterKind.DATES = ReplayFilterKind({title = "rp_filter_dates", keys = {"fromDay", "toDay"}, describe = describeDates})

---@type ReplayFilterKind[]
ReplayFilterKind.ALL = {ReplayFilterKind.PLAYER, ReplayFilterKind.MODE, ReplayFilterKind.LEVEL, ReplayFilterKind.LENGTH,
                        ReplayFilterKind.ACTIONS, ReplayFilterKind.GARBAGE, ReplayFilterKind.DATES}

-- Returns whether the filter has any kind of filter in use
---@param filter ReplayFilter
---@return boolean
function ReplayFilterKind.isAnyInUse(filter)
  for _, kind in ipairs(ReplayFilterKind.ALL) do
    if kind:isInUse(filter) then
      return true
    end
  end
  return false
end

return ReplayFilterKind
