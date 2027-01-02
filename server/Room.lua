local class = require("common.lib.class")
local logger = require("common.lib.logger")
local ServerProtocol = require("common.network.ServerProtocol")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local ModeRating = require("common.data.ModeRating")
local tableUtils = require("common.lib.tableUtils")
local Signal = require("common.lib.signal")
local ServerGame = require("server.Game")
local EveryoneReadyMatchStartRule = require("server.EveryoneReadyMatchStartRule")

---@alias roomNumber integer

-- Decides when a room's matches start and who plays them.
---@class MatchStartRule
---@field roomState PlayerState what players are in between matches, and what the lobby shows about a room without one
---@field getNextMatchTime fun(self: MatchStartRule, room: Room): number a time of the clock, which has passed if a match starts now,
--- math.huge if none starts by itself
---@field takeMatchPlayers fun(self: MatchStartRule, room: Room): ServerPlayer[] who plays the match that starts now
---@field onMatchEnded fun(self: MatchStartRule, room: Room) called after a match with or without a result

-- A session of matches of players who challenged each other, which closes when one of them leaves. Its match start rule decides
-- when the matches start.
---@class Room : Signal
---@field players ServerPlayer[]
---@field leaderboard Leaderboard?
---@field name string
---@field roomNumber roomNumber
---@field spectators ServerPlayer[] array of spectator connection objects
---@field win_counts integer[] win counts by player number
---@field ratings table[] ratings by player number
---@field matchCount integer
---@field game ServerGame?
---@field gameMode table -- only the data portion of the game mode
---@field gameModeId GameModeID
---@field ranked boolean if the next match is anticipated to be ranked 
---@field rankedReasons string[]
---@field matchStartRule MatchStartRule
---@field package clock fun(): number
---@overload fun(roomNumber: integer, players: ServerPlayer[], gameMode: GameMode, leaderboard: Leaderboard?, clock: (fun(): number)): Room
local Room = class(
---@param self Room
---@param roomNumber integer
---@param players ServerPlayer[]
---@param gameMode table -- only the data portion of the game mode
---@param leaderboard Leaderboard?
---@param clock fun(): number the current time in seconds
function(self, roomNumber, players, gameMode, leaderboard, clock)
  self.players = {}
  self.leaderboard = leaderboard
  self.clock = clock
  self.roomNumber = roomNumber
  self.name = table.concat(tableUtils.map(players, function(p) return p.name end), " vs ")
  self.matchStartRule = EveryoneReadyMatchStartRule()
  self.spectators = {}
  self.win_counts = {}
  self.ratings = {}
  self.matchCount = 0
  self.gameMode = GameModes.getJSONData(gameMode)

  for _, player in ipairs(players) do
    self:insertPlayer(player)
  end

  if self.leaderboard then
    self.ranked, self.rankedReasons = self:rating_adjustment_approved()
  else
    self.ranked = false
    self.rankedReasons = {}
  end

  self:broadcastUpdate()

  Signal.turnIntoEmitter(self)
  self:createSignal("matchStart")
  self:createSignal("matchEnd")
  self:createSignal("pauseToggled")
end
)

-- Puts the player into the room, without wins and with their rating in a room that counts for one
---@param player ServerPlayer
function Room:insertPlayer(player)
  self.players[#self.players + 1] = player
  local index = #self.players
  player.player_number = index
  player:connectSignal("settingsUpdated", self, self.onPlayerSettingsUpdate)
  player:addToRoom(self)
  player:setState(self.matchStartRule.roomState)
  self.win_counts[index] = 0
  local leaderboard = self.leaderboard
  if leaderboard then
    local rating = ModeRating.getShownRating(leaderboard:getRating(player) or 0)
    local placementProgress = leaderboard:getPlacementProgress(player)
    self.ratings[index] = {
      old = rating,
      new = rating,
      difference = 0,
      placement_match_progress = placementProgress
    }
    if placementProgress then
      self.ratings[index].league = leaderboard:getLeagueName(nil)
    else
      self.ratings[index].league = leaderboard:getLeagueName(rating)
    end
  end
end

-- Sends everyone what they have to know about the room
function Room:broadcastUpdate()
  local updateForPlayers = ServerProtocol.sendRoomUpdate(self, false)
  for _, player in ipairs(self.players) do
    player:sendJson(updateForPlayers)
  end
  self:sendJsonToSpectators(ServerProtocol.sendRoomUpdate(self, true))
end

-- Starts the match if it waited for the player, tells the others about their settings otherwise
---@param player ServerPlayer
function Room:onPlayerSettingsUpdate(player)
  if self.game then
    return
  end
  if self.leaderboard then
    logger.debug("about to check for rating_adjustment_approval for " .. player.name)
    self.ranked, self.rankedReasons = self:rating_adjustment_approved()
    self:broadcastJson(ServerProtocol.updateRankedStatus(self.roomNumber, self.ranked, self.rankedReasons))
  end

  if self.clock() >= self.matchStartRule:getNextMatchTime(self) then
    self:start_match()
  else
    self:broadcastJson(ServerProtocol.settingsUpdate(player, player:getSettings()), player)
  end
end

-- Starts a match of the players the rule chooses and makes everyone in the room load it
function Room:start_match()
  self.matchCount = self.matchCount + 1
  logger.info("Starting match " .. self.matchCount .. " for " .. self.roomNumber .. " " .. self.name)

  local matchPlayers = self.matchStartRule:takeMatchPlayers(self)
  local stageId = tableUtils.getRandomElement(matchPlayers).stage
  local isRanked = self:rating_adjustment_approved()
  local game = ServerGame(matchPlayers, self.matchCount, self.gameMode, stageId, isRanked, self.clock())
  for i, player in ipairs(matchPlayers) do
    game:addStackToReplay(i, player.levelData or LevelPresets.getModern(player.level), player.level, self.win_counts[i])
  end
  self.game = game
  self:broadcastJson(game:createLoadMessage(self.roomNumber))

  for _, player in ipairs(matchPlayers) do
    player:setState("playing")
  end

  self:emitSignal("matchStart")
end

-- Returns what the lobby shows about the room
---@return string # "playing" or "paused" during a match, "closed", or what the room does between matches
function Room:getState()
  if #self.players == 0 then
    return "closed"
  elseif not self.game then
    return self.matchStartRule.roomState
  elseif #self.players == 1 and self.players[1].state == "paused" then
    return "paused"
  end
  return "playing"
end

-- Adds the spectator, who gets a running match's inputs until now with its replay, so everyone else gets them first
---@param newSpectator ServerPlayer
function Room:add_spectator(newSpectator)
  local game = self.game
  if game then
    game:sendDueMessagesToRoom(self)
  end

  newSpectator.state = "spectating"
  newSpectator:addToRoom(self)
  self.spectators[#self.spectators + 1] = newSpectator
  logger.debug(newSpectator.name .. " joined " .. self.name .. " as a spectator")

  newSpectator:sendJson(ServerProtocol.sendRoomUpdate(self, true))
  if game then
    newSpectator:sendJson(game:createLoadMessage(self.roomNumber))
  end
  local spectatorList = self:spectator_names()
  logger.debug("sending spectator list: " .. json.encode(spectatorList))
  self:broadcastJson(ServerProtocol.updateSpectators(self.roomNumber, spectatorList))
end

---@return string[]
function Room:spectator_names()
  local list = {}
  for i, spectator in ipairs(self.spectators) do
    list[i] = spectator.name
  end
  return list
end

---@param spectator ServerPlayer
function Room:remove_spectator(spectator)
  local lobbyChanged = false
  for i, v in ipairs(self.spectators) do
    if v.name == spectator.name then
      self.spectators[i].state = "lobby"
      logger.debug(spectator.name .. " left " .. self.name .. " as a spectator")
      table.remove(self.spectators, i)
      spectator:removeFromRoom(self)
      lobbyChanged = true
      break
    end
  end

  if lobbyChanged then
    local spectatorList = self:spectator_names()
    logger.debug("sending spectator list: " .. json.encode(spectatorList))
    self:broadcastJson(ServerProtocol.updateSpectators(self.roomNumber, spectatorList))
  end

  return lobbyChanged
end

function Room:close(reason)
  logger.info("Closing room " .. self.roomNumber .. " " .. self.name)

  for i = #self.players, 1, -1 do
    local player = self.players[i]
    self.disconnectSignal(player, "settingsUpdated", self)
    player:removeFromRoom(self, reason)
    self.players[i] = nil
  end

  for i = #self.spectators, 1, -1 do
    local spectator = self.spectators[i]
    if spectator.room then
      spectator.state = "lobby"
      spectator:removeFromRoom(self, reason)
      self.spectators[i] = nil
    end
  end

  self.signalSubscriptions = nil
end

function Room:sendJsonToSpectators(message)
  for _, spectator in ipairs(self.spectators) do
    spectator:sendJson(message)
  end
end

-- Sends a message to everyone in the room, spectators too
---@param message string encoded already
function Room:broadcastMessage(message)
  for _, player in ipairs(self.players) do
    player:send(message)
  end
  for _, spectator in ipairs(self.spectators) do
    spectator:send(message)
  end
end

-- broadcasts the message to everyone in the room
-- if an optional sender is specified, they are excluded from the broadcast
function Room:broadcastJson(message, sender)
  for _, player in ipairs(self.players) do
    if player ~= sender then
      player:sendJson(message)
    end
  end

  self:sendJsonToSpectators(message)
end

---@return boolean # if the players may play ranked
---@return string[] reasons why or why not they may play ranked or what caveats apply to playing ranked
function Room:rating_adjustment_approved()
  local leaderboard = self.leaderboard
  if not leaderboard then
    return false, {"Room has no leaderboard"}
  end

  for _, player in ipairs(self.players) do
    if not player.wants_ranked_match then
      return false, {player.name .. " doesn't want ranked"}
    end
  end

  return leaderboard:rating_adjustment_approved(self.players)
end

---@return string
function Room:toString()
  local info = self.name
  info = info .. "\nRoom number:" .. self.roomNumber
  info = info .. "\nWin Counts" .. table_to_string(self.win_counts)
  for _, player in ipairs(self.players) do
    info = info .. "\n" .. player.name .. " settings:"
    info = info .. "\n" .. table_to_string(player:getSettings())
  end

  return info
end

---@param message table
---@param sender ServerPlayer
function Room:handleTaunt(message, sender)
  local msg = ServerProtocol.taunt(sender, message.type, message.index)
  self:broadcastJson(msg, sender)
end

-- Ends the match with the result the clients reported
---@param game ServerGame
function Room:endMatch(game)
  game:finish()
  logger.info(self.roomNumber .. " " .. self.name .. " match " .. self.matchCount .. " ended with winner " .. (game.winnerIndex or ""))
  self.game = nil
  self:emitSignal("matchEnd", game)

  local leaderboard = self.leaderboard
  if leaderboard and game.ranked and game.winnerId then
    local ratingUpdates = leaderboard:processGameResult(game)
    if #ratingUpdates > 0 then
      for _, ratingUpdate in ipairs(ratingUpdates) do
        ratingUpdate.userId = nil
      end
      self.ratings = ratingUpdates
    end
  end
  self:updateWinCounts(game)

  logger.debug("*******************************")
  for i, player in ipairs(self.players) do
    logger.debug("***" .. player.name .. " " .. self.win_counts[i] .. "***")
  end
  logger.debug("*******************************\n")

  self:broadcastJson(ServerProtocol.gameResult(game, self))
  self:returnFromMatch()
end

-- Has everyone get ready for the next match
function Room:returnFromMatch()
  for _, player in ipairs(self.players) do
    player:setState(self.matchStartRule.roomState)
  end
  self.matchStartRule:onMatchEnded(self)
  self:broadcastUpdate()
end

-- Counts the match for every winner who is still in the room
---@param game ServerGame
function Room:updateWinCounts(game)
  local winners = game:getWinners()
  for _, winner in ipairs(winners) do
    local index = tableUtils.indexOf(self.players, winner)
    if index then
      self.win_counts[index] = self.win_counts[index] + 1
    end
  end
  if #winners == 0 then
    logger.debug("tie.  Nobody scored")
  end
end

-- Returns when the room next has something to do if nothing else comes in
---@return number # a time of the clock, which has passed if it is due now, math.huge if the room only waits for its players
function Room:getNextUpdateTime()
  local game = self.game
  if game then
    return game:getNextUpdateTime()
  end
  return math.huge
end

-- Moves the match on and ends it when it is over. A player who doesn't load in time or falls too far behind voids it,
-- so that a bad connection changes nobody's rating.
function Room:update()
  local game = self.game
  if not game then
    return
  end

  local now = self.clock()
  game:updateClock(now)
  local latePlayer = game:findPlayersOutOfStep()[1]
  if latePlayer then
    self:voidMatchOfLatePlayer(latePlayer)
  else
    game:sendDueMessagesToRoom(self)
    if game:isOver(now) then
      self:endMatch(game)
    end
  end
end

-- Ends the match without a result because a player's inputs come too late, and tells everyone who it was
---@param latePlayer ServerPlayer whose inputs the others can't go on without
function Room:voidMatchOfLatePlayer(latePlayer)
  local descriptions = tableUtils.map(self.players, function(player) return player:describeForLog() end)
  logger.warn("Match voided in room " .. self.roomNumber .. ", the inputs of " .. latePlayer.name .. " don't arrive in time: "
              .. table.concat(descriptions, ", "))
  self:endAbortedGame(ServerProtocol.sendGameAbort(latePlayer, "latency_error"))
end

-- Ends the match if the sender is its only player. With two players the sender gives up, and nobody wins if both do.
---@param sender ServerPlayer
function Room:handleGameAbort(sender)
  local game = self.game
  if not game then
    logger.warn(self.roomNumber .. ": Ignored an abort from " .. sender.name .. ", as no game is running")
  elseif #game.players == 1 then
    logger.debug(sender.name .. " aborted the game")
    self:endAbortedGame(ServerProtocol.sendGameAbort(sender), sender)
  else
    -- aborts in multiplayer room are a bigger deal so we should log them as info
    logger.info(sender.name .. " aborted the game, which counts as a loss for them")
    game:removePlayer(sender)
  end
end

-- Gives up on the match after an error in it or while its result was saved, and tells everyone that it has no result
function Room:dropMatch()
  local abortMessage = ServerProtocol.sendGameAbort({name = "the server"}, "server_error")
  if self.game then
    self:endAbortedGame(abortMessage)
  else
    self:broadcastJson(abortMessage)
    self:returnFromMatch()
  end
end

-- Ends the running match without a result
---@param abortMessage table what everyone in the room but the sender may be told
---@param sender ServerPlayer?
function Room:endAbortedGame(abortMessage, sender)
  local game = self.game
  self.game = nil
  self:emitSignal("matchEnd", game)
  self:broadcastJson(abortMessage, sender)
  self:returnFromMatch()
end

function Room:togglePause(sender, paused)
  if #self.players == 1 and self.players[1] == sender and paused ~= (self:getState() == "paused") then
    self:broadcastJson(ServerProtocol.sendPauseNotification(self.roomNumber, sender, paused), sender)
    self:emitSignal("pauseToggled")

    for i, player in ipairs(self.players) do
      if paused then
        player:setState("paused")
      else
        player:setState("playing")
      end
    end
  end
end

return Room