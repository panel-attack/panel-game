local class = require("common.lib.class")

local FRAMES_PER_SECOND = 60
local MODES_PLAYED_AGAINST_OPPONENTS = {VS = true, ["2p_timeattack"] = true, freeForAll = true}
local MODES_PLAYED_AT_A_LEVEL = {endless = true, timeattack = true, vsSelf = true}

-- A player a filter finds: by their public id, or by name, in any case, when they have none
---@class ReplayPlayer
---@field name string
---@field publicId integer?
---@field key string? as ReplayEntry.getPlayerKey gives it

---@class ReplayFilterParts
---@field players ReplayPlayer[]? players who each played the replay, in any of its slots
---@field level integer? the level a player the replay is about played at
---@field mode string? the mode, as a replay's metadata names it
---@field minLengthSeconds number?
---@field maxLengthSeconds number?
---@field minActionsPerMinute number? the swaps and moves a minute of a player the replay is about
---@field maxActionsPerMinute number?
---@field minGarbagePerMinute number? the garbage lines sent a minute by a player the replay is about
---@field maxGarbagePerMinute number?
---@field fromDay integer? the first day the replay may have started on in the player's time zone, as ReplayLibrary.getDayKey
---@field toDay integer? the last day, as fromDay
---@field folder string? the path of a folder the replay's file is in, or in a folder of

-- What a search matches replays by; a replay matches when it matches every part the filter has. The players a replay is about are
-- the player playing the game when they are in it, else every player.
---@class ReplayFilter : ReplayFilterParts
---@overload fun(parts: ReplayFilterParts): ReplayFilter
local ReplayFilter = class(
---@param self ReplayFilter
---@param parts ReplayFilterParts
function(self, parts)
  for key, value in pairs(parts) do
    self[key] = value
  end
end)

-- Returns the filter finding every replay like the replay: of its mode, played by the players it was played against, every player
-- when the player isn't in it, and at its level in a mode played at one
---@param entry ReplayEntry
---@param ownName string? the name of the player playing the game
---@return ReplayFilter
function ReplayFilter.createSimilar(entry, ownName)
  local mode = entry:getMode()
  local filter = ReplayFilter({mode = mode})
  if MODES_PLAYED_AGAINST_OPPONENTS[mode] then
    for _, index in ipairs(entry:getOpponentIndices(ownName)) do
      local name = entry:getPlayerName(index)
      if name then
        filter:addPlayer({name = name, publicId = entry:getPlayerPublicId(index)})
      end
    end
  elseif MODES_PLAYED_AT_A_LEVEL[mode] then
    filter.level = entry:getPlayerLevel(1)
  end
  return filter
end

-- Returns another filter of the same parts
---@return ReplayFilter
function ReplayFilter:copy()
  return ReplayFilter(self)
end

-- Returns whether two players are the same one: of the same public id, or without one and of the same name in any case
---@param a ReplayPlayer
---@param b ReplayPlayer
---@return boolean
local function isSamePlayer(a, b)
  if a.publicId or b.publicId then
    return a.publicId == b.publicId
  end
  return a.name:lower() == b.name:lower()
end

-- Returns whether the player is one the filter has
---@param player ReplayPlayer
---@return boolean
function ReplayFilter:hasPlayer(player)
  for _, filterPlayer in ipairs(self.players or {}) do
    if isSamePlayer(filterPlayer, player) then
      return true
    end
  end
  return false
end

-- Adds the player after the filter's others
---@param player ReplayPlayer
function ReplayFilter:addPlayer(player)
  local players = {}
  for i, filterPlayer in ipairs(self.players or {}) do
    players[i] = filterPlayer
  end
  players[#players + 1] = player
  self.players = players
end

---@param player ReplayPlayer
function ReplayFilter:removePlayer(player)
  local players = {}
  for _, filterPlayer in ipairs(self.players or {}) do
    if not isSamePlayer(filterPlayer, player) then
      players[#players + 1] = filterPlayer
    end
  end
  self.players = nil
  if #players > 0 then
    self.players = players
  end
end

-- Returns whether the replay's player is the filter's player
---@param entry ReplayEntry
---@param index integer
---@param player ReplayPlayer
---@return boolean
local function isPlayer(entry, index, player)
  if player.publicId then
    return entry:getPlayerPublicId(index) == player.publicId
  end
  local name = entry:getPlayerName(index)
  return name ~= nil and name:lower() == player.name:lower()
end

-- Returns whether the value is within the least and the most given
---@param value number?
---@param least number?
---@param most number?
---@return boolean
local function isWithin(value, least, most)
  if not least and not most then
    return true
  elseif not value then
    return false
  end
  return (not least or value >= least) and (not most or value <= most)
end

-- Returns whether the replay's file is in the filter's folder or a folder of it
---@param entry ReplayEntry
---@return boolean
function ReplayFilter:isFolderMatching(entry)
  local folder = entry:getFolder()
  return folder == self.folder or folder:sub(1, #self.folder + 1) == self.folder .. "/"
end

-- Returns whether each of the filter's players played the replay
---@param entry ReplayEntry
---@return boolean
function ReplayFilter:arePlayersMatching(entry)
  for _, player in ipairs(self.players) do
    local hasPlayed = false
    for index = 1, entry:getPlayerCount() do
      hasPlayed = hasPlayed or isPlayer(entry, index, player)
    end
    if not hasPlayed then
      return false
    end
  end
  return true
end

-- Returns whether a player the replay is about played at the filter's level
---@param entry ReplayEntry
---@param ownName string?
---@return boolean
function ReplayFilter:isLevelMatching(entry, ownName)
  for _, index in ipairs(entry:getFocusedPlayerIndices(ownName)) do
    if entry:getPlayerLevel(index) == self.level then
      return true
    end
  end
  return false
end

-- Returns whether a player the replay is about was as fast, and sent as much garbage, as the filter asks
---@param entry ReplayEntry
---@param ownName string?
---@return boolean
function ReplayFilter:areRatesMatching(entry, ownName)
  for _, index in ipairs(entry:getFocusedPlayerIndices(ownName)) do
    if isWithin(entry:getPlayerActionsPerMinute(index), self.minActionsPerMinute, self.maxActionsPerMinute)
      and isWithin(entry:getPlayerGarbagePerMinute(index), self.minGarbagePerMinute, self.maxGarbagePerMinute) then
      return true
    end
  end
  return false
end

-- Returns whether the replay matches every part of the filter
---@param entry ReplayEntry
---@param dayKey integer? the day it was played on, as ReplayLibrary.getDayKey
---@param ownName string? the name of the player playing the game
---@return boolean
function ReplayFilter:isMatching(entry, dayKey, ownName)
  local duration = entry:getDurationFrames()
  local seconds = duration and duration / FRAMES_PER_SECOND
  local hasActionsRange = self.minActionsPerMinute or self.maxActionsPerMinute
  local hasGarbageRange = self.minGarbagePerMinute or self.maxGarbagePerMinute
  local hasRates = hasActionsRange or hasGarbageRange
  return not entry:getProblem()
    and (not self.mode or entry:getMode() == self.mode)
    and (not self.folder or self:isFolderMatching(entry))
    and (not self.players or self:arePlayersMatching(entry))
    and (not self.level or self:isLevelMatching(entry, ownName))
    and isWithin(seconds, self.minLengthSeconds, self.maxLengthSeconds)
    and isWithin(dayKey, self.fromDay, self.toDay)
    and (not hasRates or self:areRatesMatching(entry, ownName))
end

return ReplayFilter
