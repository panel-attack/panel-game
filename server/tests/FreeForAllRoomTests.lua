---@diagnostic disable: invisible, inject-field
local ClientProtocol = require("common.network.ClientProtocol")
local GameModes = require("common.data.GameModes")
local Boosts = require("server.Boosts")
local JsonSafePrecision = require("common.data.JsonSafePrecision")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local Leaderboard = require("server.Leaderboard")
local LeagueHealthLevelRule = require("server.LeagueHealthLevelRule")
local MockPersistence = require("server.tests.MockPersistence")
local ReplayV3 = require("common.data.ReplayV3")
local ServerTesting = require("server.tests.ServerTesting")
local tableUtils = require("common.lib.tableUtils")

COMPRESS_REPLAYS_ENABLED = true

local LEFT = KeyDataEncoding.left
local GIVE_UP = KeyDataEncoding.giveUp

local advance = ServerTesting.advance
local sendLoaded = ServerTesting.receiveLoaded
local sendResult = ServerTesting.receiveResult
local takeInputsOf = ServerTesting.takeInputsOf

---@param hasBoosts boolean? true if nil
---@return Server server
---@return Room room
local function createServer(hasBoosts)
  local server = ServerTesting.getTestServer()
  return server, server:openFreeForAllRoom(3, hasBoosts)
end

---@param server Server
---@param player ServerPlayer
---@param isReady boolean
local function setReady(server, player, isReady)
  ServerTesting.receiveMessage(player, ClientProtocol.sendPlayerSettings({wants_ready = isReady}).messageText)
  server:update()
end

-- Has the player open the room and press Ready
---@param server Server
---@param room Room
---@param player ServerPlayer
local function join(server, room, player)
  ServerTesting.receiveMessage(player, ClientProtocol.requestSpectate(player.name, room.roomNumber).messageText)
  setReady(server, player, true)
end

---@param server Server
---@param room Room
---@param playerCount integer
---@return ServerPlayer[]
local function joinPlayers(server, room, playerCount)
  local players = {}
  for i = 1, playerCount do
    players[i] = ServerTesting.login(server, ServerTesting.players[i])
    join(server, room, players[i])
  end
  return players
end

---@param messages table[]
---@param type string
---@return table? content of the last message of the type
local function findContent(messages, type)
  local content
  for _, message in ipairs(messages) do
    if message.type == type then
      content = message.content
    end
  end
  return content
end

---@param server Server
---@param room Room
---@param players ServerPlayer[]
local function startMatch(server, room, players)
  advance(server, 15.1)
  sendLoaded(room, players, room.matchCount)
  advance(server, 0.1)
  ServerTesting.clearOutgoingMessages(players)
end

local function testMatchStartsWithTwoPlayers()
  local server, room = createServer()
  local players = joinPlayers(server, room, 1)
  advance(server, 60)
  assert(room.game == nil, "one player waits for another")

  players[2] = ServerTesting.login(server, ServerTesting.players[2])
  join(server, room, players[2])
  local update = findContent(ServerTesting.takeSentMessages(players[1]), "roomUpdate")
  assert(update and #update.players == 2 and update.secondsUntilMatch == 15 and not update.isMatchRunning)

  advance(server, 14)
  assert(room.game == nil)
  advance(server, 1.1)
  local load = findContent(ServerTesting.takeSentMessages(players[1]), "matchLoad")
  assert(load and load.matchNumber == 1 and not load.hasBegun)
  assert(#load.replay.stacks == 2 and #load.replay.rules.teams == 2)
  assert(load.replay.stacks[1].levelData.healthLastsWholeMatch and load.replay.stacks[1].levelData.garbageDamage)
  assert(load.replay.stacks[1].levelData.maxHealth == 75, "players without a league start with 75 health")

  sendLoaded(room, {players[1]}, 1)
  advance(server, 1)
  assert(not findContent(ServerTesting.takeSentMessages(players[1]), "matchBegin"))
  sendLoaded(room, {players[2]}, 1)
  advance(server, 1)
  local begin = assert(findContent(ServerTesting.takeSentMessages(players[1]), "matchBegin"))
  assert(begin.matchNumber == 1)
end

local function testStartingHealthFallsEvenlyFromTheLowestToTheHighestLeague()
  local server, room = createServer()
  local players = joinPlayers(server, room, 1)
  local leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  local levelRule = LeagueHealthLevelRule(leaderboard, Boosts(MockPersistence))
  local healthByRating = {[900] = 100, [1125] = 93, [1275] = 86, [1425] = 79, [1575] = 71, [1725] = 64, [1875] = 57, [2025] = 50}
  for rating, health in pairs(healthByRating) do
    leaderboard.players[players[1].userId] = {user_name = players[1].name, rating = rating, placement_done = true}
    local levelData = levelRule:createLevelData(players[1])
    assert(levelData.maxHealth == health, "a rating of " .. rating .. " starts with " .. levelData.maxHealth .. " health")
  end
end

local function testPlayerWhoDoesNotLoadGivesUp()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  advance(server, 15.1)
  ServerTesting.clearOutgoingMessages(players)
  sendLoaded(room, {players[1], players[2]}, 1)
  advance(server, 9.8)
  local game = assert(room.game)
  assert(not game:hasBegun())
  advance(server, 0.3)
  assert(game:hasBegun())
  sendLoaded(room, {players[3]}, 1)
  ServerTesting.receiveInput(players[3], LEFT)
  advance(server, 0.1)
  assert(takeInputsOf(players[1], 3) == GIVE_UP)
end

local function testALatePlayerVoidsAMatchOfTwo()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  advance(server, 15.1)
  sendLoaded(room, {players[1]}, 1)
  ServerTesting.clearOutgoingMessages(players)
  advance(server, 10.1)
  assert(room.game == nil, "the match goes on without an opponent")
  assert(table.concat(room.win_counts, " ") == "0 0", "somebody won the voided match")
  local update = assert(findContent(ServerTesting.takeSentMessages(players[1]), "roomUpdate"))
  assert(update.secondsUntilMatch == 15 and not update.isMatchRunning)
end

local function testInputsReachEveryoneAndLeavingGivesUp()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  ServerTesting.receiveInput(players[2], LEFT)
  ServerTesting.receiveInput(players[3], LEFT)
  advance(server, 0.1)
  ServerTesting.receiveMessage(players[2], ClientProtocol.leaveRoom().messageText)
  advance(server, 0.1)

  assert(players[2].state == "lobby" and players[2].room == nil)
  assert(room.game, "the match goes on without the player who left")
  assert(takeInputsOf(players[1], 2) == LEFT .. GIVE_UP)
  assert(takeInputsOf(players[3], 3) == LEFT, "players get their own inputs back")

  server:closeConnection(players[3].connection, "disconnect")
  advance(server, 0.1)
  assert(takeInputsOf(players[1], 3) == GIVE_UP)
end

local function testPlayerWhoJoinsDuringAMatchGetsEveryInputOnce()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  startMatch(server, room, players)
  for _ = 1, 3 do
    ServerTesting.receiveInput(players[1], LEFT)
  end
  advance(server, 0.1)
  ServerTesting.receiveInput(players[1], LEFT)
  server:processMessages()
  players[3] = ServerTesting.login(server, ServerTesting.players[3])
  join(server, room, players[3])

  local load = assert(findContent(ServerTesting.takeSentMessages(players[3]), "matchLoad"))
  assert(load.hasBegun and load.replay.stacks[1].inputs == LEFT .. "3")
  assert(takeInputsOf(players[1], 1) == LEFT:rep(3))

  ServerTesting.receiveInput(players[1], LEFT)
  advance(server, 0.1)
  assert(takeInputsOf(players[3], 1) == LEFT:rep(2))
  assert(takeInputsOf(players[1], 1) == LEFT:rep(2))
end

local function testInputsFromTheLastMatchAreIgnored()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  for _, player in ipairs(players) do
    sendResult(room, player, {1, 2, 3})
  end
  advance(server, 0.1)
  advance(server, 15.1)
  sendLoaded(room, {players[2], players[3]}, 2)
  advance(server, 10.1)
  ServerTesting.receiveInput(players[1], LEFT)
  sendLoaded(room, {players[1]}, 1)
  ServerTesting.receiveInput(players[1], LEFT)
  advance(server, 0.1)
  assert(takeInputsOf(players[2], 1) == GIVE_UP)
end

local function testMatchEndsWithTheMostReportedResult()
  local persistedGame
  local originalPersistReplay = MockPersistence.persistReplay
  MockPersistence.persistReplay = function(game) persistedGame = game end

  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  ServerTesting.receiveInput(players[1], LEFT)
  local warnings = ServerTesting.collectLogs(function()
    sendResult(room, players[1], {1, 2, 3})
    advance(server, 1)
    assert(room.game)
    sendResult(room, players[2], {2, 1, 3})
    sendResult(room, players[3], {1, 2, 3})
    advance(server, 1)
  end)
  MockPersistence.persistReplay = originalPersistReplay

  assert(room.game == nil)
  assert(persistedGame.winnerIndex == 1 and persistedGame.replay.metadata.winnerIndex == 1)
  assert(persistedGame.replay.stacks[1].inputs == LEFT .. "1")
  assert(ServerTesting.countMatching(warnings, "results differ") == 1)
  local update = assert(findContent(ServerTesting.takeSentMessages(players[1]), "roomUpdate"))
  assert(update.secondsUntilMatch == 15 and update.players[1].winCount == 1)

  startMatch(server, room, players)
  local game = assert(room.game)
  assert(game.matchNumber == 2 and game:hasBegun())
end

-- Everyone in the room plays for themselves until it can make teams, so the match is given its teams here.
local function testEveryPlayerOfTheWinningTeamWins()
  local persistedReplay
  local originalPersistReplay = MockPersistence.persistReplay
  MockPersistence.persistReplay = function(game) persistedReplay = game.replay end

  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  local game = assert(room.game)
  game.replay.rules.teams = {{1}, {2, 3}}
  for _, player in ipairs(players) do
    sendResult(room, player, {2, 1, 1})
  end
  advance(server, 1)
  MockPersistence.persistReplay = originalPersistReplay

  local replay = ReplayV3.createFromTable(json.decode(json.encode(persistedReplay)), true)
  local teams = assert(replay.rules.teams)
  assert(#teams == 2 and #teams[2] == 2)
  assert(replay.metadata.winnerIndex == 2 and replay.metadata.winnerId == players[2].publicPlayerID)
  assert(not ReplayV3.isStackWinner(replay, 1) and ReplayV3.isStackWinner(replay, 2) and ReplayV3.isStackWinner(replay, 3))
  assert(table.concat(room.win_counts, " ") == "0 1 1", table.concat(room.win_counts, " "))
end

local function testNobodyWinsWhenTheLastTeamsGoOutTogether()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  local game = assert(room.game)
  game.replay.rules.teams = {{1}, {2, 3}}
  for _, player in ipairs(players) do
    sendResult(room, player, {1, 1, 1})
  end
  advance(server, 1)
  assert(game.winnerIndex == nil and game.replay.metadata.winnerIndex == nil and not game.replay.metadata.incomplete)
  assert(table.concat(room.win_counts, " ") == "0 0 0")
end

local function testMatchEndsWithoutTheResultOfAClientThatHangs()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  startMatch(server, room, players)
  ServerTesting.receiveInput(players[2], GIVE_UP)
  advance(server, 0.1)
  sendResult(room, players[1], {1, 2})
  advance(server, 4.8)
  assert(room.game)
  advance(server, 0.3)
  assert(room.game == nil and room.win_counts[1] == 1)
end

local function testMatchEndsWhenEveryoneLeft()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  startMatch(server, room, players)
  ServerTesting.receiveMessage(players[1], ClientProtocol.leaveRoom().messageText)
  ServerTesting.receiveMessage(players[2], ClientProtocol.leaveRoom().messageText)
  advance(server, 0.1)
  assert(room.game == nil and room:getNextUpdateTime() == math.huge)
  assert(server:lobbyStateV2().rooms[room.roomNumber], "the room stays open")
end

local function testAnUnknownInputMethodIsPlayedAsAController()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  ServerTesting.receiveMessage(players[1], {menu_state = {inputMethod = "mouse"}})
  startMatch(server, room, players)
  ServerTesting.receiveInput(players[1], LEFT)
  advance(server, 0.1)
  assert(takeInputsOf(players[2], 1) == LEFT)
end

local function testAResultWithAMissingPlaceIsRefused()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  startMatch(server, room, players)
  local message = json.encode(ClientProtocol.sendMatchResult(room.roomNumber, 1, {7, 1}, ServerTesting.createEqualPerformances(2, 5), 5).messageText)
  local messageWithoutFirstPlace = message:gsub("%[7,1%]", "[null,1]")
  ServerTesting.receiveEncodedMessage(players[1], messageWithoutFirstPlace)
  sendResult(room, players[2], {2, 1})
  advance(server, 0.1)
  assert(#room.players == 1, "the server closes the connection of who sends it")
  assert(room.game == nil and room.win_counts[1] == 1)
end

-- Plays a match of three in which the first player goes out early without attacking, the second in the middle and the third wins
---@param server Server
---@param room Room
---@param players ServerPlayer[]
---@param firstPlayersHealthLeft integer
---@param firstPlayersInput string
local function playUnevenMatch(server, room, players, firstPlayersHealthLeft, firstPlayersInput)
  startMatch(server, room, players)
  ServerTesting.receiveInput(players[1], firstPlayersInput)
  ServerTesting.receiveInput(players[2], LEFT)
  ServerTesting.receiveInput(players[3], LEFT)
  advance(server, 0.1)
  for i, player in ipairs(players) do
    local performances = {
      {framesSurvived = 1000, healthLeft = firstPlayersHealthLeft, garbageLinesSent = 10},
      {framesSurvived = 3000, healthLeft = 0, garbageLinesSent = 300},
      {framesSurvived = 3000, healthLeft = 37, garbageLinesSent = 300},
    }
    performances[i] = {framesSurvived = 9000, healthLeft = 75, garbageLinesSent = 9000}
    sendResult(room, player, {3, 2, 1}, performances)
  end
  advance(server, 0.1)
  assert(room.game == nil)
end

local function testAMatchChangesTheBoostsOfTheNextOne()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  playUnevenMatch(server, room, players, 0, LEFT)
  ServerTesting.receiveMessage(players[1], ClientProtocol.leaveRoom().messageText)
  server:update()
  join(server, room, players[1])

  startMatch(server, room, players)
  local levelDataByName = {}
  local game = assert(room.game)
  for i, stack in ipairs(game.replay.stacks) do
    levelDataByName[game.players[i].name] = stack.levelData
  end
  local first, second, third = levelDataByName[players[1].name], levelDataByName[players[2].name], levelDataByName[players[3].name]
  assert(first.maxHealth == 105 and first.extraGarbagePercent, "who went out early without attacking has " .. first.maxHealth .. " health")
  assert(second.maxHealth == 75 and not second.extraGarbagePercent, "who did as well as the average has " .. second.maxHealth .. " health")
  assert(third.maxHealth == 75 and not third.extraGarbagePercent, "who won by far has " .. third.maxHealth .. " health")
end

local function testARoomCanBeWithoutBoosts()
  local server, room = createServer(false)
  local players = joinPlayers(server, room, 3)
  playUnevenMatch(server, room, players, 0, LEFT)
  local update = assert(findContent(ServerTesting.takeSentMessages(players[1]), "roomUpdate"))
  assert(update.players[1].boost == nil, "the clients are told a boost")

  startMatch(server, room, players)
  local replay = assert(room.game).replay
  for i, stack in ipairs(replay.stacks) do
    assert(stack.levelData.maxHealth == 75 and not stack.levelData.extraGarbagePercent, "the match changed the health or the attacks")
    assert(replay.metadata.stacks[i].boost == nil, "the replay tells a boost")
  end
end

local function testGivingUpGivesNoBoost()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  playUnevenMatch(server, room, players, 50, LEFT)
  local levelData = room.levelRule:createLevelData(players[1])
  assert(levelData.maxHealth == 75 and not levelData.extraGarbagePercent)
end

local function testPressingNothingGivesNoBoost()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  playUnevenMatch(server, room, players, 0, KeyDataEncoding.idle)
  local levelData = room.levelRule:createLevelData(players[1])
  assert(levelData.maxHealth == 75 and not levelData.extraGarbagePercent)
end

local function testAnErrorDropsOnlyTheMatch()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  startMatch(server, room, players)
  local fail = function() error("broken match") end
  local game = assert(room.game)
  game.receiveInput = fail
  game.updateClock = fail
  local endedGame
  local gameCatcher = {catch = function(_, matchEndGame) endedGame = matchEndGame end}
  room:connectSignal("matchEnd", gameCatcher, gameCatcher.catch)
  local errors = ServerTesting.collectLogs(function()
    ServerTesting.receiveInput(players[1], LEFT)
    advance(server, 0.1)
  end)
  assert(ServerTesting.countMatching(errors, "broken match") > 0)
  assert(room.game == nil and #room.players == 2)
  assert(endedGame == game, "the lobby isn't told that the match is over")

  startMatch(server, room, players)
  local nextGame = assert(room.game)
  assert(nextGame:hasBegun(), "the next match should start as usual")
end

local function testAPlayerWhoLeftAndCameBackIsNotWaitedFor()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  ServerTesting.receiveMessage(players[3], ClientProtocol.leaveRoom().messageText)
  server:update()
  join(server, room, players[3])
  assert(#room.players == 3)
  sendResult(room, players[1], {1, 2, 3})
  sendResult(room, players[2], {1, 2, 3})
  advance(server, 0.1)
  assert(room.game == nil)
end

local function testEveryoneTakesTurnsAtWatchingWhenThereAreTooMany()
  local server, room = createServer()
  local players = joinPlayers(server, room, 5)
  local timesPlayed = {}
  for matchNumber = 1, 5 do
    startMatch(server, room, players)
    local game = assert(room.game)
    assert(game.matchNumber == matchNumber and #game.players == 3)
    for _, player in ipairs(game.players) do
      timesPlayed[player] = (timesPlayed[player] or 0) + 1
      sendResult(room, player, {1, 2, 3})
    end
    advance(server, 0.1)
    if matchNumber == 2 then
      assert(timesPlayed[players[4]] and timesPlayed[players[5]], "who watched the first match plays in the second")
    end
  end
  for i, player in ipairs(players) do
    assert(timesPlayed[player] == 3, player.name .. " played " .. tostring(timesPlayed[player]) .. " of 5 matches")
    assert(room.players[i] == player, "the room keeps the order players joined in")
  end
end

local function testMorePlayersThanAMatchHasWatch()
  local server, room = createServer()
  local players = joinPlayers(server, room, 4)
  advance(server, 15.1)
  local load = assert(findContent(ServerTesting.takeSentMessages(players[4]), "matchLoad"))
  assert(#load.replay.stacks == 3)
  sendLoaded(room, players, 1)
  advance(server, 0.1)
  assert(assert(room.game):hasBegun())
  ServerTesting.receiveInput(players[4], LEFT)
  ServerTesting.receiveMessage(players[4], ClientProtocol.leaveRoom().messageText)
  advance(server, 0.1)
  assert(room.game)
end

local function testCountdownSurvivesJsonAtAnyTime()
  local server, room = createServer()
  joinPlayers(server, room, 2)
  server.now = server.now + 1 / 3
  local newPlayer = ServerTesting.login(server, ServerTesting.players[3])
  join(server, room, newPlayer)

  local update = findContent(ServerTesting.takeSentMessages(newPlayer), "roomUpdate")
  assert(update, "the player who joined wasn't told about the room")
  assert(update.secondsUntilMatch == JsonSafePrecision.toSafePrecision(update.secondsUntilMatch))
end

-- A character picked between matches is told everyone. During a match nobody needs to know, and it is told after it.
local function testAPickedCharacterIsToldBetweenMatches()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  ServerTesting.clearOutgoingMessages(players)
  local function pick(characterId)
    ServerTesting.receiveMessage(players[1], ClientProtocol.sendPlayerSettings({character = characterId}).messageText)
    server:update()
    return findContent(ServerTesting.takeSentMessages(players[2]), "settingsUpdate")
  end
  local update = assert(pick("pickedBetween"), "the pick wasn't told")
  assert(update.character == "pickedBetween" and update.level == 10, "the pick lacks the character or the room's level")

  startMatch(server, room, players)
  assert(not pick("pickedDuring"), "a pick was told during the match")
end

local function testWhoStillPicksACharacterIsLeftOutOfTheMatches()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  players[3] = ServerTesting.login(server, ServerTesting.players[3])
  ServerTesting.receiveMessage(players[3], ClientProtocol.requestSpectate(players[3].name, room.roomNumber).messageText)
  server:update()
  local update = assert(findContent(ServerTesting.takeSentMessages(players[3]), "roomUpdate"))
  assert(#update.players == 3 and not update.players[3].settings.wantsReady and update.players[1].settings.wantsReady)

  startMatch(server, room, {players[1], players[2]})
  assert(#assert(room.game).players == 2)
  ServerTesting.receiveInput(players[1], LEFT)
  advance(server, 0.1)
  assert(#ServerTesting.takeSentMessages(players[3]) == 0, "who still picks gets the messages of the match")

  setReady(server, players[3], true)
  assert(findContent(ServerTesting.takeSentMessages(players[3]), "matchLoad"), "who got ready can't watch the match")
end

local function testTakingReadyBackCountsFromTheNextMatch()
  local server, room = createServer()
  local players = joinPlayers(server, room, 3)
  startMatch(server, room, players)
  setReady(server, players[3], false)
  ServerTesting.receiveInput(players[3], LEFT)
  advance(server, 0.1)
  assert(takeInputsOf(players[3], 3) == LEFT, "the player is out of the match they were in")
  for _, player in ipairs(players) do
    sendResult(room, player, {1, 2, 3})
  end
  advance(server, 0.1)

  startMatch(server, room, {players[1], players[2]})
  assert(#assert(room.game).players == 2)
  setReady(server, players[3], true)
  assert(#room.players == 3 and #assert(room.game).players == 2)
end

local function testTheCountdownStopsWithoutEnoughReadyPlayers()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  advance(server, 10)
  setReady(server, players[2], false)
  local update = assert(findContent(ServerTesting.takeSentMessages(players[1]), "roomUpdate"))
  assert(update.secondsUntilMatch == nil and #update.players == 2)
  advance(server, 10)
  assert(room.game == nil)
end

local function testLobbyShowsTheRoom()
  local server, room = createServer()
  local players = joinPlayers(server, room, 2)
  local lobbyRoom = server:lobbyStateV2().rooms[room.roomNumber]
  assert(lobbyRoom.gameModeId == GameModes.IDs.FREE_FOR_ALL)
  assert(tableUtils.deep_content_equal(lobbyRoom.players, {players[1].publicPlayerID, players[2].publicPlayerID}))
end

testMatchStartsWithTwoPlayers()
testStartingHealthFallsEvenlyFromTheLowestToTheHighestLeague()
testPlayerWhoDoesNotLoadGivesUp()
testALatePlayerVoidsAMatchOfTwo()
testInputsReachEveryoneAndLeavingGivesUp()
testPlayerWhoJoinsDuringAMatchGetsEveryInputOnce()
testInputsFromTheLastMatchAreIgnored()
testMatchEndsWithTheMostReportedResult()
testEveryPlayerOfTheWinningTeamWins()
testNobodyWinsWhenTheLastTeamsGoOutTogether()
testMatchEndsWithoutTheResultOfAClientThatHangs()
testMatchEndsWhenEveryoneLeft()
testAnUnknownInputMethodIsPlayedAsAController()
testAResultWithAMissingPlaceIsRefused()
testAMatchChangesTheBoostsOfTheNextOne()
testARoomCanBeWithoutBoosts()
testGivingUpGivesNoBoost()
testPressingNothingGivesNoBoost()
testAnErrorDropsOnlyTheMatch()
testAPlayerWhoLeftAndCameBackIsNotWaitedFor()
testEveryoneTakesTurnsAtWatchingWhenThereAreTooMany()
testMorePlayersThanAMatchHasWatch()
testAPickedCharacterIsToldBetweenMatches()
testWhoStillPicksACharacterIsLeftOutOfTheMatches()
testTakingReadyBackCountsFromTheNextMatch()
testTheCountdownStopsWithoutEnoughReadyPlayers()
testLobbyShowsTheRoom()
testCountdownSurvivesJsonAtAnyTime()
