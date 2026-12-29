local class = require("common.lib.class")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplaySearch = require("client.src.ReplaySearch")

-- A filter the search's menus change, with what they show of it: the replays it finds, and the counts its editors list, found a
-- part each frame
---@class ReplayQuery
---@field library ReplayLibrary
---@field filter ReplayFilter changed by change only
---@field found ReplaySearch? the replays matching the filter, made when asked for after a change
---@field foundWithout table<ReplayFilterKind, ReplaySearch> the replays matching the filter but for a kind in use, which that
--- kind's editor counts
---@field inFolder ReplaySearch? every replay the filter's folder holds, whose values are offered even when the rest of the filter finds
--- none of them
---@field droppedChangeCount integer the change counts of the searches dropped, so getChangeCount only grows
---@overload fun(library: ReplayLibrary, filter: ReplayFilter): ReplayQuery
local ReplayQuery = class(
---@param self ReplayQuery
---@param library ReplayLibrary
---@param filter ReplayFilter
function(self, library, filter)
  self.library = library
  self.filter = filter
  self.foundWithout = {}
  self.droppedChangeCount = 0
end)

ReplayQuery.MOST_SECONDS_SEARCHING_A_FRAME = 0.003

-- Returns a query of the same filter, changed apart from this one
---@return ReplayQuery
function ReplayQuery:copy()
  local query = ReplayQuery(self.library, self.filter:copy())
  query.inFolder = self.inFolder
  return query
end

-- Changes the filter with the function, so the replays are found again
---@param changeFilter fun(filter: ReplayFilter)
function ReplayQuery:change(changeFilter)
  changeFilter(self.filter)
  self.droppedChangeCount = self.droppedChangeCount + 1
  local found = self.found
  if found then
    self.droppedChangeCount = self.droppedChangeCount + found.changeCount
  end
  for _, search in pairs(self.foundWithout) do
    self.droppedChangeCount = self.droppedChangeCount + search.changeCount
  end
  self.found = nil
  self.foundWithout = {}
end

---@param filter ReplayFilter
---@return ReplaySearch # having looked for as long as a frame may take
function ReplayQuery:startSearch(filter)
  local search = ReplaySearch(self.library, filter)
  search:continueSearching(ReplayQuery.MOST_SECONDS_SEARCHING_A_FRAME)
  return search
end

-- Returns the replays matching the filter
---@return ReplaySearch
function ReplayQuery:getFound()
  self.found = self.found or self:startSearch(self.filter:copy())
  return self.found
end

-- Returns the replays matching the filter but for the kind, so its editor counts what else there is
---@param kind ReplayFilterKind
---@return ReplaySearch
function ReplayQuery:getFoundWithout(kind)
  if not kind:isInUse(self.filter) then
    return self:getFound()
  end
  if not self.foundWithout[kind] then
    local filter = self.filter:copy()
    kind:clear(filter)
    self.foundWithout[kind] = self:startSearch(filter)
  end
  return self.foundWithout[kind]
end

-- Returns every replay in the filter's folder
---@return ReplaySearch
function ReplayQuery:getInFolder()
  if not self.inFolder then
    local filter = self.filter:copy()
    for _, kind in ipairs(ReplayFilterKind.ALL) do
      kind:clear(filter)
    end
    self.inFolder = self:startSearch(filter)
  end
  return self.inFolder
end

-- Looks for more of the replays, for at most the time a frame may take
function ReplayQuery:continueSearching()
  local endTime = love.timer.getTime() + ReplayQuery.MOST_SECONDS_SEARCHING_A_FRAME
  self:getFound():continueSearching(ReplayQuery.MOST_SECONDS_SEARCHING_A_FRAME)
  local secondsLeft = endTime - love.timer.getTime()
  if secondsLeft > 0 then
    self:getInFolder():continueSearching(secondsLeft)
  end
  for _, search in pairs(self.foundWithout) do
    secondsLeft = endTime - love.timer.getTime()
    if secondsLeft > 0 then
      search:continueSearching(secondsLeft)
    end
  end
end

-- Returns whether there may be more replays to find: the folder isn't all read, or the replays read aren't all checked
---@return boolean
function ReplayQuery:isSearching()
  return not self.library:isWalked(self.filter.folder) or not self:getFound():isCaughtUp()
end

-- Returns a count that changes when anything the query found changed
---@return integer
function ReplayQuery:getChangeCount()
  local count = self.droppedChangeCount + self.library.changeCount + self.library.readingChangeCount
  local found = self.found
  if found then
    count = count + found.changeCount
  end
  local inFolder = self.inFolder
  if inFolder then
    count = count + inFolder.changeCount
  end
  for _, search in pairs(self.foundWithout) do
    count = count + search.changeCount
  end
  return count
end

-- Returns the values ordered by their counts, the most first, keeping the values' order between equal counts; a value without a
-- count counts 0
---@generic T
---@param values T[]
---@param getCount fun(value: T): integer?
---@return T[]
local function sortByCount(values, getCount)
  local positions, sorted = {}, {}
  for i, value in ipairs(values) do
    positions[value] = i
    sorted[i] = value
  end
  table.sort(sorted, function(a, b)
    local countA = getCount(a) or 0
    local countB = getCount(b) or 0
    if countA ~= countB then
      return countA > countB
    end
    return positions[a] < positions[b]
  end)
  return sorted
end

-- Returns the players in the folder with a name starting so, the most found by the filter first
---@param text string
---@return ReplayPlayer[]
function ReplayQuery:findPlayers(text)
  local foundCounts = self:getFound().counts
  return sortByCount(self:getInFolder().counts:findPlayers(text), function(player)
    return foundCounts.players[player.key]
  end)
end

-- Returns the modes of the folder's replays, the most found by the rest of the filter first
---@return string[]
function ReplayQuery:getModes()
  local counts = self:getFoundWithout(ReplayFilterKind.MODE).counts
  return sortByCount(self:getInFolder().counts:getModes(), function(mode)
    return counts.modes[mode]
  end)
end

return ReplayQuery
