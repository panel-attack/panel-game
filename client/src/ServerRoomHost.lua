local class = require("common.lib.class")
local LevelData = require("common.data.LevelData")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local Player = require("client.src.Player")

-- A player as a room update tells about them
---@class RoomUpdatePlayer
---@field name string
---@field publicId PublicPlayerID
---@field playerNumber integer
---@field winCount integer
---@field ratingInfo table? nil in a room without ratings
---@field settings table

-- Everything the server tells about a room
---@class RoomUpdate
---@field roomNumber integer
---@field gameMode table
---@field ranked boolean
---@field reasons string[]? why the next match is ranked or not
---@field isSpectating boolean if this client only watches
---@field isMatchRunning boolean
---@field players RoomUpdatePlayer[]

-- Has the server run a room: it says who is in it, starts the matches and scores them.
---@class ServerRoomHost : RoomHost
---@field package room BattleRoom
---@overload fun(room: BattleRoom): ServerRoomHost
local ServerRoomHost = class(
---@param self ServerRoomHost
---@param room BattleRoom
function(self, room)
  self.room = room
end)

-- Does nothing, as the server starts the matches
function ServerRoomHost:update()
end

-- Returns no settings, as the server sets the teams
---@return PlayerSettingName[]
function ServerRoomHost:listHostSettings()
  return {}
end

---@return boolean # always true, as the server makes the teams
function ServerRoomHost:areTeamsReady()
  return true
end

-- Takes over what the server says about the room
---@param update RoomUpdate
---@param leagueLadder LeagueLadder? the ladder that names the players' leagues, nil for a server that sent none
function ServerRoomHost:receiveUpdate(update, leagueLadder)
  local room = self.room
  local players, winCounts = {}, {}
  for i, playerInfo in ipairs(update.players) do
    local player = self:findPlayer(playerInfo) or self:createPlayer(playerInfo, leagueLadder)
    player.playerNumber = playerInfo.playerNumber
    if not player.isLocal then
      player:updateSettings(playerInfo.settings)
    end
    players[i] = player
    winCounts[playerInfo.playerNumber] = playerInfo.winCount
  end
  room:setPlayers(players)
  room:setWinCounts(winCounts)
  room:updateRankedStatus(update.ranked, table.concat(update.reasons or {}, "\n"))
end

---@param playerInfo RoomUpdatePlayer
---@return Player? # nil if they are new to the room
function ServerRoomHost:findPlayer(playerInfo)
  return tableUtils.first(self.room.players, function(player)
    return player.publicId == playerInfo.publicId and player.name == playerInfo.name
  end)
end

-- Returns the player who is new to the room, the local player if it is them. They are told by name, so that developers can play
-- against themselves.
---@param playerInfo RoomUpdatePlayer
---@param leagueLadder LeagueLadder?
---@return Player
function ServerRoomHost:createPlayer(playerInfo, leagueLadder)
  local player = GAME.localPlayer
  if self.room.spectating or playerInfo.name ~= player.name then
    player = Player(playerInfo.name, playerInfo.publicId, false)
  elseif player.publicId < 0 then
    player.publicId = playerInfo.publicId
  end
  if playerInfo.ratingInfo then
    player:setRatingInfo(playerInfo.ratingInfo, leagueLadder)
  end
  return player
end

-- Tells the server if a player here aborted the match, which would wait for them otherwise. An abort by the server never gets here.
---@param match ClientMatch
function ServerRoomHost:onMatchEnded(match)
  if match.engine.aborted and match:hasLocalPlayer() then
    GAME.netClient:sendMatchAbort()
  end
end

-- Gives the room's players their settings in the match the server started, which may have changed since this client last heard.
-- Mods aren't matched to the server's: they can only differ when a chosen mod is missing on this client.
---@param replay ReplayV3
---@return Player[] # who plays the match
function ServerRoomHost:prepareMatchPlayers(replay)
  for _, player in ipairs(self.room.players) do
    local stack = replay.stacks[player.playerNumber]
    local metadata = tableUtils.first(replay.metadata.stacks, function(s) return s.stackIndex == player.playerNumber end)
    if metadata and metadata.level then
      player:setLevel(metadata.level)
    end
    if LevelData.validate(stack.levelData) and not LevelData.__eq(stack.levelData, player.settings.levelData) then
      setmetatable(stack.levelData, LevelData)
      player:setLevelData(stack.levelData)
    end
    if player.isLocal then
      self:applyInputMethod(player, stack.inputMethod)
    else
      player:setInputMethod(stack.inputMethod)
    end
  end
  return self.room.players
end

-- Has the local player play with the input method the server started the match with, which they may have changed since. One who
-- lost their input configuration meanwhile gets one back that fits it.
---@param player Player
---@param inputMethod InputMethod
function ServerRoomHost:applyInputMethod(player, inputMethod)
  player:setInputMethod(inputMethod)
  local lastUsedInputConfiguration = player.lastUsedInputConfiguration
  if player.inputConfiguration then
    return
  elseif inputMethod == "touch" then
    player:restrictInputs(GAME.input.getTouchInputConfiguration())
  elseif lastUsedInputConfiguration then
    assert(lastUsedInputConfiguration.deviceType ~= "touch",
           "Player's input configuration does not match input method " .. inputMethod .. " sent by server.")
    player:restrictInputs(lastUsedInputConfiguration)
  end
  logger.debug("Restored the input configuration of player " .. player.playerNumber .. " for the match")
end

return ServerRoomHost
