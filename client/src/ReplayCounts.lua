local class = require("common.lib.class")

-- How many replays each player played, were played in each mode, on each day and at each level
---@class ReplayCounts
---@field library ReplayLibrary
---@field players table<string, integer> by the player's ReplayEntry.getPlayerKey
---@field playerNames table<string, table<string, integer>> how many replays each player played under each name, by their key
---@field modes table<string, integer> by the mode as a replay's metadata names it
---@field days table<integer, integer> by the day's ReplayLibrary.getDayKey
---@field levels table<integer, integer> by the level the players the replay is about played at
---@overload fun(library: ReplayLibrary): ReplayCounts
local ReplayCounts = class(
---@param self ReplayCounts
---@param library ReplayLibrary
function(self, library)
  self.library = library
  self.players = {}
  self.playerNames = {}
  self.modes = {}
  self.days = {}
  self.levels = {}
end)

---@param counts table<any, integer>
---@param key any
local function countOne(counts, key)
  counts[key] = (counts[key] or 0) + 1
end

-- Counts the replay: its mode, its day, its players and the names they played under, and the levels they played at
---@param entry ReplayEntry
function ReplayCounts:add(entry)
  local mode, dayKey = entry:getMode(), self.library:getDayKeyOf(entry)
  if mode then
    countOne(self.modes, mode)
  end
  if dayKey then
    countOne(self.days, dayKey)
  end
  local countedPlayers = {}
  for index = 1, entry:getPlayerCount() do
    local key = entry:getPlayerKey(index)
    if key and not countedPlayers[key] then
      countedPlayers[key] = true
      countOne(self.players, key)
      local name = entry:getPlayerName(index)
      if name then
        self.playerNames[key] = self.playerNames[key] or {}
        countOne(self.playerNames[key], name)
      end
    end
  end
  local countedLevels = {}
  for _, index in ipairs(entry:getFocusedPlayerIndices(self.library.ownName)) do
    local level = entry:getPlayerLevel(index)
    if level and not countedLevels[level] then
      countedLevels[level] = true
      countOne(self.levels, level)
    end
  end
end

---@param counts table<any, integer>
---@return any[] # what was counted, in order
local function getSortedKeys(counts)
  local keys = {}
  for key in pairs(counts) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  return keys
end

-- Returns the days the replays were played on, as ReplayLibrary.getDayKey, oldest first
---@return integer[]
function ReplayCounts:getDayKeys()
  return getSortedKeys(self.days)
end

-- Returns how many of the replays were played in the year, month or day
---@param group ReplayDateGroup
---@return integer
function ReplayCounts:countReplaysIn(group)
  local count = 0
  for dayKey, dayCount in pairs(self.days) do
    if group:contains(dayKey) then
      count = count + dayCount
    end
  end
  return count
end

-- Returns the levels the replays were played at, lowest first
---@return integer[]
function ReplayCounts:getLevels()
  return getSortedKeys(self.levels)
end

-- Returns the modes the replays were played in, the most played first
---@return string[]
function ReplayCounts:getModes()
  local modes = getSortedKeys(self.modes)
  table.sort(modes, function(a, b)
    if self.modes[a] ~= self.modes[b] then
      return self.modes[a] > self.modes[b]
    end
    return a < b
  end)
  return modes
end

-- Returns whether the name starts with the text, or has a word starting with it, in any case
---@param name string
---@param text string
---@return boolean
function ReplayCounts.hasWordStartingWith(name, text)
  local lowerName, lowerText = name:lower(), text:lower()
  if lowerName:sub(1, #lowerText) == lowerText then
    return true
  end
  return lowerName:find("[_%s%-]" .. lowerText:gsub("%p", "%%%0")) ~= nil
end

-- Returns the players who played under a name starting with the text, or with a word starting with it, in any case, the most played
-- first, then by name. Each is named by the name found they played under most; a name without a public id is left out once a player
-- with one played under it, as a filter of the name finds that player.
---@param text string
---@return ReplayPlayer[]
function ReplayCounts:findPlayers(text)
  local players = {}
  for key, names in pairs(self.playerNames) do
    local publicId
    if key:sub(1, 1) == "#" then
      publicId = tonumber(key:sub(2))
    end
    local mostPlayedName
    for name, count in pairs(names) do
      local isMorePlayed = not mostPlayedName or count > names[mostPlayedName]
                           or (count == names[mostPlayedName] and name < mostPlayedName)
      if isMorePlayed and ReplayCounts.hasWordStartingWith(name, text) then
        mostPlayedName = name
      end
    end
    if mostPlayedName and (publicId or not self.library.namesWithPublicIds[mostPlayedName:lower()]) then
      players[#players + 1] = {name = mostPlayedName, publicId = publicId, key = key}
    end
  end
  table.sort(players, function(a, b)
    local countA, countB = self.players[a.key], self.players[b.key]
    if countA ~= countB then
      return countA > countB
    elseif a.name:lower() ~= b.name:lower() then
      return a.name:lower() < b.name:lower()
    end
    return a.key < b.key
  end)
  return players
end

return ReplayCounts
