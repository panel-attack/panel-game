local class = require("common.lib.class")
local DateFormat = require("client.src.DateFormat")

---@alias ReplayDateLevel "year"|"month"|"day"

---@type table<ReplayDateLevel, integer>
local KEY_DIVISORS = {year = 10000, month = 100, day = 1}
---@type table<ReplayDateLevel, ReplayDateLevel>
local LEVELS_WITHIN = {year = "month", month = "day"}

-- The replays of one year, month or day, or those that don't say when they were played
---@class ReplayDateGroup
---@field level ReplayDateLevel
---@field key integer the year, the year and month or the day as ReplayLibrary.getDayKey writes it, 0 for what it leaves out; 0 for
--- the replays that don't say when
---@overload fun(level: ReplayDateLevel, key: integer): ReplayDateGroup
local ReplayDateGroup = class(
---@param self ReplayDateGroup
---@param level ReplayDateLevel
---@param key integer
function(self, level, key)
  self.level = level
  self.key = key
end)

-- Returns the key of the group of the level the day is in
---@param level ReplayDateLevel
---@param dayKey integer? nil for a replay that doesn't say when it was played
---@return integer
local function getGroupKey(level, dayKey)
  local divisor = KEY_DIVISORS[level]
  return math.floor((dayKey or 0) / divisor) * divisor
end

-- Returns the group of the level the day is in
---@param level ReplayDateLevel
---@param dayKey integer? nil for a replay that doesn't say when it was played
---@return ReplayDateGroup
function ReplayDateGroup.createContaining(level, dayKey)
  return ReplayDateGroup(level, getGroupKey(level, dayKey))
end

---@param dayKey integer? nil for a replay that doesn't say when it was played
---@return boolean
function ReplayDateGroup:contains(dayKey)
  return getGroupKey(self.level, dayKey) == self.key
end

-- Returns whether the group is the replays that don't say when they were played
---@return boolean
function ReplayDateGroup:isUnknown()
  return self.key == 0
end

-- Returns the level of the groups within the group, nil for a day
---@return ReplayDateLevel?
function ReplayDateGroup:getLevelWithin()
  return LEVELS_WITHIN[self.level]
end

---@return string # already translated, as "2026", "November 2026" or "Nov 15th 2026"
function ReplayDateGroup:getTitle()
  if self:isUnknown() then
    return loc("rp_unknown_date")
  end
  local year, month, day = math.floor(self.key / 10000), math.floor(self.key / 100) % 100, self.key % 100
  if self.level == "year" then
    return tostring(year)
  elseif self.level == "month" then
    return DateFormat.formatMonth(year, month)
  end
  return DateFormat.formatDayWithYear(year, month, day)
end

-- Returns the keys of the group's first and last day, nothing for the replays that don't say when
---@return integer? firstDay
---@return integer? lastDay
function ReplayDateGroup:getDays()
  if self:isUnknown() then
    return nil
  elseif self.level == "year" then
    return self.key + 101, self.key + 1231
  elseif self.level == "month" then
    local year, month = math.floor(self.key / 10000), math.floor(self.key / 100) % 100
    local lastDay = os.date("*t", os.time({year = year, month = month + 1, day = 0, hour = 12})).day
    return self.key + 1, self.key + lastDay
  end
  return self.key, self.key
end

-- Returns the group that is exactly the days from the first to the last, nil when no year, month or day is
---@param firstDay integer?
---@param lastDay integer?
---@return ReplayDateGroup?
function ReplayDateGroup.findExact(firstDay, lastDay)
  if not firstDay or not lastDay then
    return nil
  end
  for _, level in ipairs({"year", "month", "day"}) do
    local group = ReplayDateGroup.createContaining(level, firstDay)
    local first, last = group:getDays()
    if first == firstDay and last == lastDay then
      return group
    end
  end
end

-- Returns the level the replays played from one day to another split at: years when they span more than one, else months, else
-- days; nil when they are all of one day
---@param oldestDay integer? nil for a replay that doesn't say when it was played
---@param newestDay integer?
---@return ReplayDateLevel?
function ReplayDateGroup.findSplitLevel(oldestDay, newestDay)
  for _, level in ipairs({"year", "month", "day"}) do
    if getGroupKey(level, oldestDay) ~= getGroupKey(level, newestDay) then
      return level
    end
  end
end

-- Returns the groups of the level the days are in, oldest first
---@param level ReplayDateLevel
---@param dayKeys integer[] in any order, 0 for a replay that doesn't say when it was played
---@return ReplayDateGroup[]
function ReplayDateGroup.createAllContaining(level, dayKeys)
  local groups, hasKey = {}, {}
  for _, dayKey in ipairs(dayKeys) do
    local key = getGroupKey(level, dayKey)
    if not hasKey[key] then
      hasKey[key] = true
      groups[#groups + 1] = ReplayDateGroup(level, key)
    end
  end
  table.sort(groups, function(a, b)
    return a.key < b.key
  end)
  return groups
end

-- Splits the replays into their groups of the level. Each group's end is found by a binary search, as the replays are sorted.
---@param level ReplayDateLevel
---@param entries ReplayEntry[] oldest first
---@param library ReplayLibrary the library the replays are of
---@return ReplayDateGroup[] groups oldest first
---@return integer[] counts how many replays each group has
function ReplayDateGroup.split(level, entries, library)
  local groups, counts = {}, {}
  local first = 1
  while first <= #entries do
    local group = ReplayDateGroup.createContaining(level, library:getDayKeyOf(entries[first]))
    local low, high = first + 1, #entries
    while low <= high do
      local middle = math.floor((low + high) / 2)
      if group:contains(library:getDayKeyOf(entries[middle])) then
        low = middle + 1
      else
        high = middle - 1
      end
    end
    groups[#groups + 1] = group
    counts[#counts + 1] = low - first
    first = low
  end
  return groups, counts
end

return ReplayDateGroup
