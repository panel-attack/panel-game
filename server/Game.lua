local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local consts = require("common.engine.consts")
local BoostRule = require("common.data.BoostRule")
local logger = require("common.lib.logger")
local MatchRules = require("common.data.MatchRules")
local StackBehaviours = require("common.data.StackBehaviours")
local InputCompression = require("common.data.InputCompression")
local NetworkProtocol = require("common.network.NetworkProtocol")
local ReplayV3 = require("common.data.ReplayV3")
local ServerProtocol = require("common.network.ServerProtocol")
local tableUtils = require("common.lib.tableUtils")
local ServerMatchInputBroadcaster = require("server.ServerMatchInputBroadcaster")

---@class MatchResult
---@field places integer[] by player number
---@field performances StackPerformance[] by player number
---@field gameOverClock integer? the frame the match was decided on, nil if it ran out of time

-- What a client reports about a match, one of the optional fields each time
---@class MatchMessage
---@field matchNumber integer
---@field hasLoaded boolean?
---@field result MatchResult?

-- An online match on the server, which passes on the inputs, collects what every client reports and records the replay.
-- The server never simulates the match. Every client plays all of it from the same inputs, so they all get the same result.
---@class ServerGame
---@field id integer?
---@field matchNumber integer
---@field seed integer
---@field players ServerPlayer[]
---@field replay ReplayV3
---@field winnerId integer?
---@field winnerIndex integer?
---@field ranked boolean
---@field complete boolean
---@field creationTime integer
---@field package playerNumbers table<ServerPlayer, integer>
---@field package inputBroadcaster ServerMatchInputBroadcaster
---@field package loadingEndTime number when the match begins even if someone still loads
---@field package beginTime number? nil while players load
---@field package wasBeginSent boolean
---@field package isUpdateDue boolean true once something came in that may begin or end the match
---@field package playersWhoLoaded table<ServerPlayer, boolean>
---@field package playersWhoLeft table<ServerPlayer, boolean> stays true for who comes back, as they only watch
---@field package results table<ServerPlayer, MatchResult>
---@field package decidedTime number? when the server first knew that the match is decided
---@overload fun(players: ServerPlayer[], matchNumber: integer, gameMode: table, stageId: string, isRanked: boolean, now: number): ServerGame
local Game = class(
---@param self ServerGame
---@param players ServerPlayer[]
---@param matchNumber integer
---@param gameMode table only the data portion of the game mode
---@param stageId string
---@param isRanked boolean
---@param now number
function(self, players, matchNumber, gameMode, stageId, isRanked, now)
  self.seed = math.random(1, 9999999)
  self.matchNumber = matchNumber
  self.players = players
  self.ranked = isRanked
  self.complete = false
  self.creationTime = os.time()
  self.playerNumbers = {}
  local inputMethods = {}
  for i, player in ipairs(players) do
    self.playerNumbers[player] = i
    inputMethods[i] = player.inputMethod
  end
  self.inputBroadcaster = ServerMatchInputBroadcaster(inputMethods)
  self.loadingEndTime = now + self.MAX_LOAD_SECONDS
  self.wasBeginSent = false
  self.isUpdateDue = false
  self.playersWhoLoaded = {}
  self.playersWhoLeft = {}
  self.results = {}
  self:createReplay(gameMode, stageId)
end)

Game.MAX_LOAD_SECONDS = 10
Game.MAX_SECONDS_TO_WAIT_FOR_RESULTS = 5

-- Creates the game's replay, which holds no stacks yet
---@param gameMode table only the data portion of the game mode
---@param stageId string
function Game:createReplay(gameMode, stageId)
  local replayPanelSource = {
    sourceType = 3,
    seed = self.seed,
    shockEnabled = gameMode.stackInteraction ~= GameModes.StackInteractions.NONE,
  }

  self.replay = ReplayV3(ENGINE_VERSION, gameMode.matchRules, replayPanelSource)
  self.replay:setStage(stageId)
  self.replay:setRanked(self.ranked)
  self.replay.metadata.gameModeName = gameMode.name
  if not gameMode.matchRules.teams then
    self.replay.garbageFlows = ReplayV3.createGarbageFlows(gameMode.stackInteraction, #self.players)
  end
end

-- Adds a player's stack to the replay, and the player to its metadata
---@param playerNumber integer
---@param levelData LevelData
---@param level integer display property for the level data
---@param winCount integer how many matches the player won in the room so far
---@param boost Boost? the one the level data was made with
function Game:addStackToReplay(playerNumber, levelData, level, winCount, boost)
  local player = self.players[playerNumber]

  self.replay.stacks[playerNumber] = ReplayV3.createStack(levelData, StackBehaviours.getDefault(), player.inputMethod, "")
  local metadata = ReplayV3.createStackMetadata(playerNumber, player.character, player.panels_dir, winCount)
  ReplayV3.addPlayerToMetadata(metadata, player.name, player.publicPlayerID, levelData, level, boost)
  self.replay.metadata.stacks[playerNumber] = metadata
end

-- Takes note of what a client reported, unless it is of another match or from someone who doesn't play
---@param message MatchMessage
---@param sender ServerPlayer
function Game:processMessage(message, sender)
  if message.matchNumber ~= self.matchNumber or not self.playerNumbers[sender] then
    return
  end
  local result = message.result
  if message.hasLoaded then
    self.playersWhoLoaded[sender] = true
  elseif result and #result.places == #self.players then
    self.results[sender] = result
  end
  self.isUpdateDue = true
end

-- Passes on a player's input. Drops it if they haven't loaded this match, as it is from their last one.
---@param player ServerPlayer
---@param input string
function Game:receiveInput(player, input)
  local playerNumber = self.playerNumbers[player]
  if playerNumber and self.playersWhoLoaded[player] and self:hasBegun() then
    if not self.inputBroadcaster:receiveInput(playerNumber, input) then
      logger.warn("Unknown input of " .. #input .. " bytes from " .. player.name .. ", who gives up")
    end
  end
end

-- Gives up for the player, unless they already gave up. The match goes on without them.
---@param player ServerPlayer
function Game:giveUpForPlayer(player)
  self.inputBroadcaster:giveUpForPlayer(self.playerNumbers[player])
  self.isUpdateDue = true
end

-- Gives up for a player who left and stops waiting for their result. Does nothing if they aren't in this match.
---@param player ServerPlayer
function Game:removePlayer(player)
  if self.playerNumbers[player] then
    self.playersWhoLeft[player] = true
    self:giveUpForPlayer(player)
  end
end

-- Begins the match once everyone still in has loaded or time is up, and moves its clock once it has begun
---@param now number
function Game:updateClock(now)
  self.isUpdateDue = false
  if not self:hasBegun() and self:canBegin(now) then
    self.beginTime = now
  end
  if self:hasBegun() then
    self.inputBroadcaster:moveClock(now - self.beginTime)
  end
end

-- Returns when the match next has something to do if nothing else comes in: begin, send the next bundle or stop waiting for results
---@return number # a time of the clock, which has passed if it is due now, math.huge if the match only waits for the clients
function Game:getNextUpdateTime()
  if self.isUpdateDue then
    return -math.huge
  elseif not self:hasBegun() then
    return self.loadingEndTime
  end

  local nextTime = math.huge
  local secondsToNextBundle = self.inputBroadcaster:getNextBundleTime()
  if secondsToNextBundle then
    nextTime = self.beginTime + secondsToNextBundle
  end
  if self.decidedTime then
    nextTime = math.min(nextTime, self.decidedTime + self.MAX_SECONDS_TO_WAIT_FOR_RESULTS)
  end
  return nextTime
end

-- Returns if everyone still in has loaded or time is up
---@param now number
---@return boolean
function Game:canBegin(now)
  return now >= self.loadingEndTime
    or tableUtils.trueForAll(self:getPlayersStillIn(), function(player) return self.playersWhoLoaded[player] == true end)
end

-- Returns if the match's clock is running
---@return boolean
function Game:hasBegun()
  return self.beginTime ~= nil
end

-- Returns the players who are still in the match
---@return ServerPlayer[] # who hasn't given up
function Game:getPlayersStillIn()
  return tableUtils.filter(self.players, function(player) return self.inputBroadcaster:isPlayerStillIn(self.playerNumbers[player]) end)
end

-- Returns who hasn't loaded in time or whose inputs are too far from everyone else's. Who reported a result has none left to send,
-- so the others get more time to report theirs.
---@return ServerPlayer[]
function Game:findPlayersOutOfStep()
  if not self:hasBegun() then
    return {}
  end
  return tableUtils.filter(self:getPlayersStillIn(), function(player)
    local maxFrames = consts.MAX_LAG
    if self.results[player] then
      maxFrames = maxFrames + self.MAX_SECONDS_TO_WAIT_FOR_RESULTS * consts.FRAMES_PER_SECOND
    end
    return not self.playersWhoLoaded[player] or self.inputBroadcaster:isPlayerOutOfStep(self.playerNumbers[player], maxFrames)
  end)
end

-- Sends everyone who follows the room's matches what came in since the last time: that the match has begun and the due inputs
---@param room Room
function Game:sendDueMessagesToRoom(room)
  local followers = room:getMatchFollowers()
  if self:hasBegun() and not self.wasBeginSent then
    self.wasBeginSent = true
    for _, follower in ipairs(followers) do
      follower:sendJson(ServerProtocol.beginMatch(room.roomNumber, self.matchNumber))
    end
  end
  local body = self.inputBroadcaster:takeBundle()
  if body then
    local message = NetworkProtocol.markedMessageForTypeAndBody(NetworkProtocol.serverMessageTypes.inputBundle.prefix, body)
    for _, follower in ipairs(followers) do
      follower:send(message)
    end
  end
end

-- Returns the message that makes a client load the match with every input that was sent until now
---@param roomNumber roomNumber
---@return {messageType: table, messageText: ServerMessage}
function Game:createLoadMessage(roomNumber)
  self:updateReplayInputs()
  return ServerProtocol.loadMatch(roomNumber, self.matchNumber, self.wasBeginSent, self.replay)
end

-- Sets the replay's inputs to all that were sent until now
function Game:updateReplayInputs()
  for i, inputs in ipairs(self.inputBroadcaster:getInputs()) do
    if COMPRESS_REPLAYS_ENABLED then
      self.replay.stacks[i].inputs = InputCompression.compressInputTable(inputs)
    else
      self.replay.stacks[i].inputs = table.concat(inputs)
    end
  end
end

-- Returns if the match is over: everyone who didn't leave reported their result or the others took too long to
---@param now number
---@return boolean
function Game:isOver(now)
  if not self:hasBegun() then
    return false
  end

  local remaining = tableUtils.filter(self.players, function(player) return not self.playersWhoLeft[player] end)
  local resultCount = tableUtils.count(remaining, function(player) return self.results[player] ~= nil end)
  if resultCount == #remaining then
    return true
  end

  local isDecided = resultCount * 2 > #remaining or self:hasTooFewTeamsToGoOn()
  if isDecided and not self.decidedTime then
    self.decidedTime = now
  end
  return self.decidedTime ~= nil and now - self.decidedTime >= self.MAX_SECONDS_TO_WAIT_FOR_RESULTS
end

-- Returns if so many gave up that the match ends by its rules
---@return boolean
function Game:hasTooFewTeamsToGoOn()
  local conditions = self.replay.rules.matchEndConditions
  local mostStacksLeft = conditions[MatchRules.MatchEndConditions.STACKS_ACTIVE] or 0
  local mostTeamsLeft = conditions[MatchRules.MatchEndConditions.TEAMS_ACTIVE] or mostStacksLeft
  local teamsInCount = tableUtils.count(self:getTeams(), function(team)
    return tableUtils.trueForAny(team, function(playerNumber) return self.inputBroadcaster:isPlayerStillIn(playerNumber) end)
  end)
  return teamsInCount <= mostTeamsLeft
end

-- Returns who plays with whom
---@return integer[][] # the player numbers of every team, each player on their own in a match without teams
function Game:getTeams()
  return self.replay.rules.teams or tableUtils.map(self.players, function(player) return {self.playerNumbers[player]} end)
end

-- Ends the match with the places most clients reported, without a winner if there are none, and logs what they disagree on
function Game:finish()
  local places = self:findMostReportedPlaces()
  local winningTeam = places and self:findWinningTeam(places)
  local outcome
  if winningTeam then
    outcome = winningTeam[1]
    self.winnerIndex = outcome
    self.winnerId = self.players[outcome].publicPlayerID
  elseif next(self.results) then
    outcome = 0
  end

  self:finalizeReplay(outcome)
  self.complete = true
  self:logDifferences()
  self:logFramesLate()
end

-- Returns the places that more clients reported than any others
---@return integer[]? # by player number, nil without results and if several places were reported equally often
function Game:findMostReportedPlaces()
  local counts = {}
  local mostReported
  local highestCount = 0
  for _, player in ipairs(self.players) do
    local result = self.results[player]
    if result then
      local description = table.concat(result.places, " ")
      local count = (counts[description] or 0) + 1
      counts[description] = count
      if count > highestCount then
        mostReported = result.places
        highestCount = count
      elseif count == highestCount then
        mostReported = nil
      end
    end
  end
  return mostReported
end

-- Returns the value in the middle of what all clients but the player's own reported about the player. Their own can have run
-- their stack past the end of the match.
---@param playerNumber integer
---@param key "framesSurvived" | "healthLeft" | "garbageLinesSent"
---@return integer? # nil if no other client reported
function Game:findMedianReport(playerNumber, key)
  local values = {}
  for i, player in ipairs(self.players) do
    local result = self.results[player]
    if result and i ~= playerNumber then
      values[#values + 1] = result.performances[playerNumber][key]
    end
  end
  table.sort(values)
  return values[math.ceil(#values / 2)]
end

-- Returns what every player did who played until their health ran out or the match was decided, nothing if the clients disagree
-- on the places
---@return table<PublicPlayerID, NamedPlayerPerformance> # leaves out who gave up or pressed nothing
function Game:getPerformances()
  local performances = {}
  local places = self:findMostReportedPlaces() or {}
  for i, player in ipairs(self.players) do
    local healthLeft = self:findMedianReport(i, "healthLeft")
    if healthLeft and places[i] and BoostRule.hasPlayedToTheEnd(places[i], healthLeft) and self.inputBroadcaster:hasPlayerPressedAnything(i) then
      performances[player.publicPlayerID] = {
        name = player.name,
        framesSurvived = self:findMedianReport(i, "framesSurvived"),
        shareOfHealthLeft = healthLeft / self.replay.stacks[i].levelData.maxHealth,
        garbageLinesSent = self:findMedianReport(i, "garbageLinesSent"),
      }
    end
  end
  return performances
end

-- Returns the team that finished first alone
---@param places integer[] by player number
---@return integer[]? # the player numbers of the only team that finished first, nil if several did
function Game:findWinningTeam(places)
  local firstTeams = tableUtils.filter(self:getTeams(), function(team) return places[team[1]] == 1 end)
  if #firstTeams == 1 then
    return firstTeams[1]
  end
end

-- Returns the players who won the finished match
---@return ServerPlayer[] # every player of the team that won, none if nobody did
function Game:getWinners()
  return tableUtils.filter(self.players, function(player) return ReplayV3.isStackWinner(self.replay, self.playerNumbers[player]) end)
end

-- Completes the replay with the outcome and all inputs, and hides players who save theirs anonymously
---@param outcome integer? the player number of a winner, 0 if tie, nil if nobody reported a result
function Game:finalizeReplay(outcome)
  self.replay:setOutcome(outcome)
  self:updateReplayInputs()

  for i, player in ipairs(self.players) do
    if player.save_replays_publicly == "anonymously" then
      local playerMetadata = self.replay.metadata.stacks[i]
      if playerMetadata.publicId == self.replay.metadata.winnerId then
        self.replay.metadata.winnerId = - i
      end
      playerMetadata.name = "anonymous"
      playerMetadata.publicId = - i
    end
  end
end

---@param id integer
---@return integer gameId
function Game:setId(id)
  if not self.id then
    self.id = id
  end

  if self.replay then
    self.replay.metadata.gameId = self.id
  end

  return self.id
end

---@param player ServerPlayer
---@return integer # 0 if nobody won, 1 for every player of the winning team and 2 for everyone else
function Game:getPlacement(player)
  local winners = self:getWinners()
  if #winners == 0 then
    return 0
  elseif tableUtils.contains(winners, player) then
    return 1
  end
  return 2
end

-- Lists which players reported which value
---@param values table<ServerPlayer, string>
---@return string
---@return integer distinctCount
function Game:describeReportsByValue(values)
  local namesByValue = {}
  local distinctValues = {}
  for _, player in ipairs(self.players) do
    local value = values[player]
    if value then
      if not namesByValue[value] then
        namesByValue[value] = {}
        distinctValues[#distinctValues + 1] = value
      end
      table.insert(namesByValue[value], player:describeForLog())
    end
  end
  local descriptions = tableUtils.map(distinctValues, function(value)
    return value .. " from " .. table.concat(namesByValue[value], ", ")
  end)
  return table.concat(descriptions, "; "), #distinctValues
end

-- Warns if clients reported different results, which means a desync
function Game:logDifferences()
  local results = {}
  for player, result in pairs(self.results) do
    results[player] = "places " .. table.concat(result.places, " ") .. " decided on frame " .. tostring(result.gameOverClock)
  end
  local description, distinctCount = self:describeReportsByValue(results)
  if distinctCount > 1 then
    logger.warn("Desync in match " .. self.matchNumber .. " with seed " .. self.seed .. ": results differ: " .. description)
  end
end

-- Logs how late everyone's inputs were, to choose the limits by
function Game:logFramesLate()
  local descriptions = {}
  for i, player in ipairs(self.players) do
    local median, most = self.inputBroadcaster:getFramesLateOfPlayer(i)
    descriptions[i] = player.name .. " " .. median .. "/" .. most
  end
  logger.info("Match " .. self.matchNumber .. ", median/most frames inputs were late: " .. table.concat(descriptions, ", "))
end

return Game
