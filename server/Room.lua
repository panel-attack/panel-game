local class = require("common.lib.class")
local logger = require("common.lib.logger")
local ServerProtocol = require("common.network.ServerProtocol")
local GameModes = require("common.data.GameModes")
local ModeRating = require("common.data.ModeRating")
local tableUtils = require("common.lib.tableUtils")
local Signal = require("common.lib.signal")
local ServerGame = require("server.Game")
local EveryoneReadyMatchStartRule = require("server.EveryoneReadyMatchStartRule")
local ChosenLevelRule = require("server.ChosenLevelRule")

---@alias roomNumber integer

-- Decides when a room's matches start and who plays them.
---@class MatchStartRule
---@field roomState PlayerState what players are in who aren't part of a match, and what the lobby shows about a room without one
---@field hasJoinedMatches fun(self: MatchStartRule, player: ServerPlayer): boolean if the player plays or watches the room's
--- matches, otherwise they are still picking their settings
---@field onPlayersChanged fun(self: MatchStartRule, room: Room) called when a player enters or leaves the room or its matches
---@field getNextMatchTime fun(self: MatchStartRule, room: Room): number a time of the clock, which has passed if a match starts now,
--- math.huge if none starts by itself
---@field takeMatchPlayers fun(self: MatchStartRule, room: Room): ServerPlayer[] who plays the match that starts now
---@field onMatchEnded fun(self: MatchStartRule, room: Room) called after a match with or without a result

-- Decides the level data the players of a room play with.
---@class LevelRule
---@field isLevelChosen boolean if players play the level they chose
---@field createLevelData fun(self: LevelRule, player: ServerPlayer): LevelData
---@field getShownLevel fun(self: LevelRule, player: ServerPlayer): integer
---@field getBoost fun(self: LevelRule, player: ServerPlayer): Boost? the one in their level data, nil without boosts
---@field onMatchEnded fun(self: LevelRule, game: ServerGame)

---@class RoomSetup
---@field name string
---@field matchStartRule MatchStartRule
---@field levelRule LevelRule
---@field hasTaunts boolean if the players can taunt during the matches

-- A session of matches. Players challenged each other to it and it closes when one of them leaves, or it is open and players join
-- and leave as they like. Its match start rule and level rule decide what else differs between rooms.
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
---@field isOpen boolean if players can join and leave, which closes a room otherwise
---@field matchStartRule MatchStartRule
---@field levelRule LevelRule
---@field hasTaunts boolean if the players can taunt during the matches
---@field package matchFollowers table<ServerPlayer, boolean> the players who play or watch the room's matches
---@field package clock fun(): number
---@overload fun(roomNumber: integer, players: ServerPlayer[], gameMode: GameMode, leaderboard: Leaderboard?, clock: (fun(): number), openSetup: RoomSetup?): Room
local Room = class(
---@param self Room
---@param roomNumber integer
---@param players ServerPlayer[]
---@param gameMode table -- only the data portion of the game mode
---@param leaderboard Leaderboard?
---@param clock fun(): number the current time in seconds
---@param openSetup RoomSetup? what an open room does its own way, nil for players who challenged each other
function(self, roomNumber, players, gameMode, leaderboard, clock, openSetup)
  self.players = {}
  self.leaderboard = leaderboard
  self.clock = clock
  self.roomNumber = roomNumber
  self.isOpen = openSetup ~= nil
  local setup = openSetup or {
    name = table.concat(tableUtils.map(players, function(p) return p.name end), " vs "),
    matchStartRule = EveryoneReadyMatchStartRule(),
    levelRule = ChosenLevelRule(),
    hasTaunts = true,
  }
  self.name = setup.name
  self.matchStartRule = setup.matchStartRule
  self.levelRule = setup.levelRule
  self.hasTaunts = setup.hasTaunts
  self.matchFollowers = {}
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

  self:onPlayersChanged()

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
  self.matchFollowers[player] = self.matchStartRule:hasJoinedMatches(player)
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

-- Adds a player to the open room
---@param player ServerPlayer
function Room:addPlayer(player)
  self:insertPlayer(player)
  logger.info(player.name .. " entered " .. self.name .. ", which has " .. #self.players .. " players now")
  self:onPlayersChanged()
end

-- Takes the player out of the open room, giving up for them if they are in the running match
---@param player ServerPlayer
---@param reason string?
function Room:removePlayer(player, reason)
  local index = tableUtils.indexOf(self.players, player)
  assert(index, player.name .. " isn't in room " .. self.name)
  local game = self.game
  if game then
    game:removePlayer(player)
  end
  table.remove(self.players, index)
  table.remove(self.win_counts, index)
  table.remove(self.ratings, index)
  self.matchFollowers[player] = nil
  self.disconnectSignal(player, "settingsUpdated", self)
  player:removeFromRoom(self, reason)
  for i, otherPlayer in ipairs(self.players) do
    otherPlayer.player_number = i
  end
  logger.info(player.name .. " left " .. self.name .. ", which has " .. #self.players .. " players now")
  self:onPlayersChanged()
end

-- Tells everyone who is in the room now, after its rule heard that somebody entered or left it or its matches
function Room:onPlayersChanged()
  self.matchStartRule:onPlayersChanged(self)
  self:broadcastUpdate()
end

-- Sends everyone what they have to know about the room
function Room:broadcastUpdate()
  local updateForPlayers = ServerProtocol.sendRoomUpdate(self, false)
  for _, player in ipairs(self.players) do
    player:sendJson(updateForPlayers)
  end
  self:sendJsonToSpectators(ServerProtocol.sendRoomUpdate(self, true))
end

-- Returns how long the countdown to the next match still runs
---@return number? # nil if there is none
function Room:getSecondsUntilMatch()
  local secondsUntilMatch = self.matchStartRule:getNextMatchTime(self) - self.clock()
  if math.abs(secondsUntilMatch) < math.huge then
    return secondsUntilMatch
  end
end

-- Returns the player's settings with the level they play in this room
---@param player ServerPlayer
---@return ServerOutgoingPlayerSettings
function Room:getPlayerSettings(player)
  local settings = player:getSettings()
  settings.level = self.levelRule:getShownLevel(player)
  settings.levelData = self.levelRule:createLevelData(player)
  return settings
end

-- Starts the match if it waited for the player, tells the others about their settings otherwise
---@param player ServerPlayer
function Room:onPlayerSettingsUpdate(player)
  local hasJoinedOrLeftMatches = self:updateMatchFollower(player)
  if hasJoinedOrLeftMatches then
    self:onPlayersChanged()
  end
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
  elseif not hasJoinedOrLeftMatches then
    self:broadcastJson(ServerProtocol.settingsUpdate(player, self:getPlayerSettings(player)), player)
  end
end

-- Has the player follow the room's matches once they are ready, a running one right away, or no more. Who follows a running match
-- does so until it ends.
---@param player ServerPlayer
---@return boolean # if that changed
function Room:updateMatchFollower(player)
  local wasFollowing = self.matchFollowers[player]
  local isFollowing = self.matchStartRule:hasJoinedMatches(player)
  local game = self.game
  local leavesRunningMatch = game and wasFollowing
  if isFollowing == wasFollowing or leavesRunningMatch then
    return false
  end
  if game then
    -- the load message has every input that was sent until now
    game:sendDueMessagesToRoom(self)
    player:sendJson(game:createLoadMessage(self.roomNumber))
  end
  self.matchFollowers[player] = isFollowing
  return true
end

-- Returns who gets the messages of the room's matches
---@return ServerPlayer[] # the players who play or watch them and the spectators
function Room:getMatchFollowers()
  local followers = tableUtils.filter(self.players, function(player) return self.matchFollowers[player] end)
  for _, spectator in ipairs(self.spectators) do
    followers[#followers + 1] = spectator
  end
  return followers
end

-- Starts a match of the players the rule chooses and makes everyone who follows the matches load it
function Room:start_match()
  self.matchCount = self.matchCount + 1
  logger.info("Starting match " .. self.matchCount .. " for " .. self.roomNumber .. " " .. self.name)

  local matchPlayers = self.matchStartRule:takeMatchPlayers(self)
  local stageId = tableUtils.getRandomElement(matchPlayers).stage
  local isRanked = self:rating_adjustment_approved()
  local gameMode = self:getMatchGameMode(#matchPlayers)
  local game = ServerGame(matchPlayers, self.matchCount, gameMode, stageId, isRanked, self.clock())
  for i, player in ipairs(matchPlayers) do
    local winCount = self.win_counts[tableUtils.indexOf(self.players, player)]
    local levelRule = self.levelRule
    game:addStackToReplay(i, levelRule:createLevelData(player), levelRule:getShownLevel(player), winCount, levelRule:getBoost(player))
  end
  self.game = game
  local loadMessage = game:createLoadMessage(self.roomNumber)
  for _, follower in ipairs(self:getMatchFollowers()) do
    follower:sendJson(loadMessage)
  end

  for _, player in ipairs(matchPlayers) do
    player:setState("playing")
  end

  self:emitSignal("matchStart")
end

-- Returns the room's game mode for a match of that many players, with a team for each of them in a free for all
---@param playerCount integer
---@return table # only the data portion of the game mode
function Room:getMatchGameMode(playerCount)
  if GameModes.nameToGameModeId[self.gameMode.name] ~= GameModes.IDs.FREE_FOR_ALL then
    return self.gameMode
  end
  return GameModes.getJSONData(GameModes.createFreeForAll(playerCount))
end

-- Returns what the lobby shows about the room
---@return string # "playing" or "paused" during a match, "closed", or what the room does between matches
function Room:getState()
  if #self.players == 0 and not self.isOpen then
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

  self.levelRule:onMatchEnded(game)
  self:broadcastJson(ServerProtocol.gameResult(game, self))
  self:returnFromMatch()
end

-- Has everyone get ready for the next match
function Room:returnFromMatch()
  for _, player in ipairs(self.players) do
    player:setState(self.matchStartRule.roomState)
    self:updateMatchFollower(player)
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
  return self.matchStartRule:getNextMatchTime(self)
end

-- Moves the running match on, or starts the next one when its time has come
function Room:update()
  local now = self.clock()
  if self.game then
    self:updateGame(self.game, now)
  elseif now >= self.matchStartRule:getNextMatchTime(self) then
    self:start_match()
  end
end

-- Moves the match on and ends it when it is over. A player who doesn't load in time or falls too far behind is out of it.
-- With only one opponent that voids it instead, so that a bad connection decides no match.
---@param game ServerGame
---@param now number
function Room:updateGame(game, now)
  game:updateClock(now)
  local latePlayers = game:findPlayersOutOfStep()
  if #latePlayers > 0 then
    if #game.players <= 2 then
      self:voidMatchOfLatePlayer(latePlayers[1])
      return
    end
    for _, player in ipairs(latePlayers) do
      logger.info(player:describeForLog() .. " gives up match " .. game.matchNumber .. " in room " .. self.roomNumber
                  .. ", their inputs don't arrive in time")
      game:giveUpForPlayer(player)
    end
    game:updateClock(now)
  end

  game:sendDueMessagesToRoom(self)
  if game:isOver(now) then
    self:endMatch(game)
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