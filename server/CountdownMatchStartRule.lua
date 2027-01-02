local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")

-- Starts a room's matches some time after the last one ended, as long as at least two players are ready. They stay ready until
-- they take it back. With more of them than a match takes, everyone takes turns at watching.
---@class CountdownMatchStartRule : MatchStartRule
---@field package playersPerMatch integer how many play at once at most, the other players who are ready watch
---@field package lastTurnNumbers table<ServerPlayer, integer> counts up with everyone who gets to play, 0 for who hasn't yet
---@field package turnCount integer
---@field package nextMatchTime number? nil during a match and without enough players
---@field package clock fun(): number
---@overload fun(playersPerMatch: integer, clock: (fun(): number)): CountdownMatchStartRule
local CountdownMatchStartRule = class(
---@param self CountdownMatchStartRule
---@param playersPerMatch integer
---@param clock fun(): number the current time in seconds
function(self, playersPerMatch, clock)
  self.playersPerMatch = playersPerMatch
  self.clock = clock
  self.lastTurnNumbers = {}
  self.turnCount = 0
end)

CountdownMatchStartRule.roomState = "waiting"
CountdownMatchStartRule.SECONDS_BEFORE_FIRST_MATCH = 15
CountdownMatchStartRule.SECONDS_BETWEEN_MATCHES = 15

-- Returns if the player is ready, as who still picks a character takes no part in the matches
---@param player ServerPlayer
---@return boolean
function CountdownMatchStartRule:hasJoinedMatches(player)
  return player.wantsReady == true
end

-- Starts or stops the countdown if enough or too few players are ready now
---@param room Room
function CountdownMatchStartRule:onPlayersChanged(room)
  local lastTurnNumbers = {}
  for _, player in ipairs(room.players) do
    lastTurnNumbers[player] = self.lastTurnNumbers[player] or 0
  end
  self.lastTurnNumbers = lastTurnNumbers
  self:updateNextMatchTime(room, self.SECONDS_BEFORE_FIRST_MATCH)
end

-- Sets when the next match starts if one can start and none is set, or takes the time back if none can start
---@param room Room
---@param secondsUntilMatch number
function CountdownMatchStartRule:updateNextMatchTime(room, secondsUntilMatch)
  if room.game or #self:getJoinedPlayers(room) < 2 then
    self.nextMatchTime = nil
  elseif not self.nextMatchTime then
    self.nextMatchTime = self.clock() + secondsUntilMatch
  end
end

-- Returns the players who are ready, in the order they entered the room
---@param room Room
---@return ServerPlayer[]
function CountdownMatchStartRule:getJoinedPlayers(room)
  return tableUtils.filter(room.players, function(player) return self:hasJoinedMatches(player) end)
end

-- Returns when the next match starts
---@return number # math.huge while none is set
function CountdownMatchStartRule:getNextMatchTime()
  return self.nextMatchTime or math.huge
end

-- Returns the ready players whose last turn is the longest ago, whose turn it is now. Who had none yet goes first, in the order
-- they entered the room.
---@param room Room
---@return ServerPlayer[]
function CountdownMatchStartRule:takeMatchPlayers(room)
  self.nextMatchTime = nil
  local matchPlayers = self:getJoinedPlayers(room)
  table.sort(matchPlayers, function(a, b)
    if self.lastTurnNumbers[a] ~= self.lastTurnNumbers[b] then
      return self.lastTurnNumbers[a] < self.lastTurnNumbers[b]
    end
    return tableUtils.indexOf(room.players, a) < tableUtils.indexOf(room.players, b)
  end)
  for i = #matchPlayers, self.playersPerMatch + 1, -1 do
    matchPlayers[i] = nil
  end
  for _, player in ipairs(matchPlayers) do
    self.turnCount = self.turnCount + 1
    self.lastTurnNumbers[player] = self.turnCount
  end
  return matchPlayers
end

-- Starts the countdown to the next match
---@param room Room
function CountdownMatchStartRule:onMatchEnded(room)
  self:updateNextMatchTime(room, self.SECONDS_BETWEEN_MATCHES)
end

return CountdownMatchStartRule
