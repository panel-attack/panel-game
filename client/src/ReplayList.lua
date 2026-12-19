local class = require("common.lib.class")

-- A list of replays that grows as the library reads them, sorted oldest first when asked for
---@class ReplayList
---@field entries ReplayEntry[]
---@field sortedCount integer how many of the first entries are oldest first; the rest were added since
---@field changeCount integer how many times replays were added, so a menu showing them knows to show them again
---@overload fun(): ReplayList
local ReplayList = class(
---@param self ReplayList
function(self)
  self.entries = {}
  self.sortedCount = 0
  self.changeCount = 0
end)

-- Returns whether the replay comes before the other, as the earlier game or else the earlier file
---@param a ReplayEntry
---@param b ReplayEntry
---@return boolean
function ReplayList.isOlder(a, b)
  local timeA, timeB = a:getTimestamp(), b:getTimestamp()
  if timeA ~= timeB then
    if not timeA or not timeB then
      return timeA == nil
    end
    return timeA < timeB
  end
  return a:getPath() < b:getPath()
end

---@param entry ReplayEntry
function ReplayList:add(entry)
  self.entries[#self.entries + 1] = entry
  self.changeCount = self.changeCount + 1
end

-- Returns the list's replays, oldest first: those added since it was last sorted are sorted and merged in from the newest down,
-- each place found by a binary search, so a list growing while it is shown costs a pass over it rather than a sort of it all
---@return ReplayEntry[]
function ReplayList:getSortedEntries()
  local entries = self.entries
  local sortedCount = self.sortedCount
  if sortedCount == #entries then
    return entries
  end
  local added = {}
  for i = sortedCount + 1, #entries do
    added[#added + 1] = entries[i]
  end
  table.sort(added, ReplayList.isOlder)
  local sortedIndex, index = sortedCount, #entries
  for addedIndex = #added, 1, -1 do
    local addedEntry = added[addedIndex]
    local low, high = 1, sortedIndex
    while low <= high do
      local middle = math.floor((low + high) / 2)
      if ReplayList.isOlder(addedEntry, entries[middle]) then
        high = middle - 1
      else
        low = middle + 1
      end
    end
    for i = sortedIndex, low, -1 do
      entries[index] = entries[i]
      index = index - 1
    end
    sortedIndex = low - 1
    entries[index] = addedEntry
    index = index - 1
  end
  self.sortedCount = #entries
  return entries
end

return ReplayList
