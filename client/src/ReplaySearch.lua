local class = require("common.lib.class")
local ReplayCounts = require("client.src.ReplayCounts")
local ReplayList = require("client.src.ReplayList")

local ENTRIES_BETWEEN_TIME_CHECKS = 256

-- The replays matching a filter among those the library read, found a part at a time, and then among the ones it reads after
---@class ReplaySearch : ReplayList
---@field library ReplayLibrary
---@field filter ReplayFilter
---@field checkedCount integer how many of the library's entries, in the order they were read, were checked against the filter
---@field firstEntries ReplayEntry[]? the replays read when the search began, oldest first, which it checks first to start sorted;
--- nil before it began and once it checked them all
---@field checkedFirstCount integer how many of firstEntries it checked
---@field hasBegun boolean
---@field counts ReplayCounts of the replays matching
---@overload fun(library: ReplayLibrary, filter: ReplayFilter): ReplaySearch
local ReplaySearch = class(
---@param self ReplaySearch
---@param library ReplayLibrary
---@param filter ReplayFilter
function(self, library, filter)
  self.library = library
  self.filter = filter
  self.checkedCount = 0
  self.checkedFirstCount = 0
  self.hasBegun = false
  self.counts = ReplayCounts(library)
end, ReplayList)

-- Adds the replay to the matches and counts it when it matches the filter
---@param entry ReplayEntry
function ReplaySearch:check(entry)
  if self.filter:isMatching(entry, self.library:getDayKeyOf(entry), self.library.ownName) then
    self:add(entry)
    self.counts:add(entry)
  end
end

-- Keeps the replays read so far, oldest first, to check first
function ReplaySearch:begin()
  self.hasBegun = true
  local firstEntries = {}
  for i, entry in ipairs(self.library.all:getSortedEntries()) do
    firstEntries[i] = entry
  end
  self.firstEntries = firstEntries
  self.checkedCount = #self.library.entries
end

-- Checks the replays the library read that weren't checked yet, for at most the time given
---@param mostSeconds number? no limit when nil
function ReplaySearch:continueSearching(mostSeconds)
  local endTime = love.timer.getTime() + (mostSeconds or math.huge)
  if not self.hasBegun then
    self:begin()
  end
  local firstEntries = self.firstEntries
  if firstEntries then
    local index = self.checkedFirstCount
    while index < #firstEntries do
      index = index + 1
      self:check(firstEntries[index])
      if index % ENTRIES_BETWEEN_TIME_CHECKS == 0 and love.timer.getTime() > endTime then
        break
      end
    end
    self.checkedFirstCount = index
    self.sortedCount = #self.entries
    if index < #firstEntries then
      return
    end
    self.firstEntries = nil
    self.changeCount = self.changeCount + 1
  end
  local entries = self.library.entries
  for i = self.checkedCount + 1, #entries do
    self:check(entries[i])
  end
  self.checkedCount = #entries
end

-- Returns whether every replay the library read was checked
---@return boolean
function ReplaySearch:isCaughtUp()
  return self.hasBegun and not self.firstEntries and self.checkedCount == #self.library.entries
end

return ReplaySearch
