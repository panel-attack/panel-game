local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ServerPlayer = require("server.Player")

-- Starts a match of everyone in the room as soon as they are all ready.
---@class EveryoneReadyMatchStartRule : MatchStartRule
---@overload fun(): EveryoneReadyMatchStartRule
local EveryoneReadyMatchStartRule = class(function(self) end)

EveryoneReadyMatchStartRule.roomState = "character select"

-- Returns true, as everyone plays every match
---@return boolean
function EveryoneReadyMatchStartRule:hasJoinedMatches()
  return true
end

-- Does nothing, as a room with this rule closes when a player leaves
function EveryoneReadyMatchStartRule:onPlayersChanged()
end

-- Returns a time that has passed if everyone is ready
---@param room Room
---@return number # math.huge if the match waits for somebody
function EveryoneReadyMatchStartRule:getNextMatchTime(room)
  if tableUtils.trueForAll(room.players, ServerPlayer.isReady) then
    return -math.huge
  end
  return math.huge
end

-- Returns everyone in the room, who have to get ready again for the match after this one
---@param room Room
---@return ServerPlayer[]
function EveryoneReadyMatchStartRule:takeMatchPlayers(room)
  for _, player in ipairs(room.players) do
    player.wantsReady = false
  end
  return room.players
end

-- Has everyone get ready again, as their client is still loading for the match that ended
---@param room Room
function EveryoneReadyMatchStartRule:onMatchEnded(room)
  for _, player in ipairs(room.players) do
    player.ready = false
  end
end

return EveryoneReadyMatchStartRule
