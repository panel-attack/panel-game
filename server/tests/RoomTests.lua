---@diagnostic disable: undefined-field, invisible, inject-field
local Room = require("server.Room")
local ClientMessages = require("server.ClientMessages")
local ClientProtocol = require("common.network.ClientProtocol")
local ServerProtocol = require("common.network.ServerProtocol")
local ServerTesting = require("server.tests.ServerTesting")
local GameModes = require("common.data.GameModes")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local consts = require("common.engine.consts")

COMPRESS_REPLAYS_ENABLED = true

local GIVE_UP = KeyDataEncoding.giveUp
local IDLE = KeyDataEncoding.idle
local FRAMES_PER_SECOND = 60

local now = 1000

---@param players ServerPlayer[]
---@param gameModeId GameModeID
---@return Room
local function createRoom(players, gameModeId)
  return Room(1, players, GameModes.getPreset(gameModeId), nil, function() return now end)
end

local function getRoom()
  local p1 = ServerTesting.players[1]
  local p2 = ServerTesting.players[2]
  ServerTesting.resetConnections()
  p1:updateSettings({inputMethod = "controller", level = 10})
  p2:updateSettings({inputMethod = "controller", level = 10})
  -- don't want to deal with I/O for the test
  p1.save_replays_publicly = "not at all"
  local room = createRoom({p1, p2}, GameModes.IDs.TWO_PLAYER_VS)
  -- the game is being cleared from the room when it ends so catch the reference to assert against
  local gameCatcher = {
    catch = function(self, game) self.game = game end
  }
  room:connectSignal("matchEnd", gameCatcher, gameCatcher.catch)

  return room, p1, p2, gameCatcher
end

-- Hands the room's match a message of a client as the server would
---@param room Room
---@param player ServerPlayer
---@param message {messageText: table}
local function receive(room, player, message)
  assert(room.game):processMessage(assert(ClientMessages.sanitizeMessage(message.messageText).matchMessage), player)
end

---@param room Room
---@param frames integer
local function advance(room, frames)
  now = now + frames / FRAMES_PER_SECOND
  room:update()
end

---@param room Room
local function loadMatch(room)
  for _, player in ipairs(room.players) do
    receive(room, player, ClientProtocol.sendMatchLoaded(room.roomNumber, room.matchCount))
  end
  room:update()
end

---@param room Room
---@param player ServerPlayer
---@param count integer
local function sendInputs(room, player, count)
  for _ = 1, count do
    assert(room.game):receiveInput(player, "A")
  end
end

---@param room Room
---@param player ServerPlayer
---@param places integer[]
---@param gameOverClock integer?
local function sendResult(room, player, places, gameOverClock)
  local performances = ServerTesting.createEqualPerformances(#places, gameOverClock or 7200)
  receive(room, player, ClientProtocol.sendMatchResult(room.roomNumber, room.matchCount, places, performances, gameOverClock))
end

-- Starts a match and has both players send the inputs of its first 2 seconds
---@param room Room
local function playTwoSeconds(room)
  room:start_match()
  loadMatch(room)
  for _, player in ipairs(room.players) do
    sendInputs(room, player, 120)
  end
  advance(room, 120)
end

local function basicTest()
  local room, p1, p2, gameCatcher = getRoom()
  for i, player in ipairs(room.players) do
    assert(player.state == "character select")
    local firstMsg = player.connection.outgoingMessageQueue:pop()
    assert(firstMsg.messageText.type == "roomUpdate", "Expected roomUpdate message")
  end
  p1:updateSettings({wants_ready = true, loaded = false, ready = false})
  p2:updateSettings({wants_ready = false, loaded = true, ready = false})
  p1:updateSettings({wants_ready = true, loaded = true, ready = false})
  p2:updateSettings({wants_ready = true, loaded = true, ready = true})
  assert(room.matchCount == 0, "Room should not have started the first match yet")
  for i, player in ipairs(room.players) do
    assert(player.state == "character select")
    local settingUpdateCount = 0
    local q = player.connection.outgoingMessageQueue
    for j = q.first, q.last do
      if q[j].messageText.type == "settingsUpdate" then
        settingUpdateCount = settingUpdateCount + 1
      end
    end
    assert(settingUpdateCount == 2, "Expected player " .. i .. " to have received 2 settings updates")
    q:clear()
  end
  p1:updateSettings({wants_ready = true, loaded = true, ready = true})
  assert(room.matchCount == 1, "Room should have started the first match")

  for i, player in ipairs(room.players) do
    assert(player.state == "playing")
    local firstMsg = player.connection.outgoingMessageQueue:pop()
    assert(firstMsg.messageText.type == "matchLoad", "Expected matchLoad message")
  end
  loadMatch(room)
  for _, player in ipairs(room.players) do
    assert(player.connection.outgoingMessageQueue:pop().messageText.type == "matchBegin", "Expected matchBegin message")
  end

  for _ = 1, 909 do
    sendInputs(room, p1, 1)
    sendInputs(room, p2, 1)
    advance(room, 1)
  end
  assert(room.game):receiveInput(p2, GIVE_UP)
  advance(room, 1)
  sendResult(room, p2, {1, 2}, 900)

  -- winner usually sends a few more inputs until they get the messages from the other play that the match is over
  sendInputs(room, p1, 3)
  advance(room, 3)
  sendResult(room, p1, {1, 2}, 900)
  room:update()
  assert(gameCatcher.game, "Expected the game catcher to catch the game")
  local replay = gameCatcher.game.replay
  assert(replay.stacks[1].inputs == "A912")
  assert(replay.stacks[2].inputs == "A909" .. GIVE_UP .. "1")
  assert(p1.state == "character select")
  assert(p2.state == "character select")
  assert(room.win_counts[1] == 1)
  assert(room.win_counts[2] == 0)
  assert(gameCatcher.game.winnerIndex == 1)
  assert(gameCatcher.game.winnerId == p1.publicPlayerID)

  for i, player in ipairs(room.players) do
    assert(player.state == "character select")
    local message = player.connection.outgoingMessageQueue:pop().messageText
    assert(message.type == "gameResult", "Expected player " .. i .. " to have received 1 gameResult message")
    assert(ServerTesting.takeInputsOf(player, 1) == ("A"):rep(912), "both should have received every input of player 1")
  end

  room:close()
  for i, player in ipairs({p1, p2}) do
    assert(player.state == "lobby")
    local firstMsg = player.connection.outgoingMessageQueue:pop()
    assert(firstMsg.messageText.type == "leaveRoom", "Expected leave_room message")
  end
end

local function testAPlayerTooFarBehindVoidsTheMatchForEveryone()
  local room, p1, p2, gameCatcher = getRoom()
  local spectator = ServerTesting.players[3]
  room:add_spectator(spectator)
  room:start_match()
  loadMatch(room)
  sendInputs(room, p2, 5)
  sendInputs(room, p1, 5 + consts.MAX_LAG)
  advance(room, 1000)
  assert(room.game, consts.MAX_LAG .. " frames behind is allowed")

  ServerTesting.clearOutgoingMessages({p1, p2, spectator})
  sendInputs(room, p1, 1)
  room:update()
  assert(room.game == nil and gameCatcher.game.complete ~= true)
  assert(room.win_counts[1] == 0 and room.win_counts[2] == 0)
  for _, player in ipairs({p1, p2, spectator}) do
    local message = player.connection.outgoingMessageQueue:pop().messageText
    assert(message.type == "gameAbort" and message.content.reason == "latency_error" and message.content.source == p2.name)
  end
  room:remove_spectator(spectator)
end

local function testAPlayerWhoDoesNotLoadVoidsTheMatch()
  local room, p1, p2 = getRoom()
  room:start_match()
  receive(room, p1, ClientProtocol.sendMatchLoaded(room.roomNumber, room.matchCount))
  advance(room, 9 * FRAMES_PER_SECOND)
  assert(room.game)
  ServerTesting.clearOutgoingMessages({p1})
  advance(room, 2 * FRAMES_PER_SECOND)
  assert(room.game == nil)
  local message = p1.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameAbort" and message.content.source == p2.name)
end

-- p2 went out and stopped sending, which p1's client doesn't know yet
local function testAPlayerWhoReportedTheResultIsNotTooFarBehind()
  local room, p1, p2 = getRoom()
  room:start_match()
  loadMatch(room)
  sendInputs(room, p2, 5)
  sendInputs(room, p1, 10)
  sendResult(room, p2, {1, 2}, 5)
  sendInputs(room, p1, consts.MAX_LAG)
  advance(room, 1000)
  assert(room.game)
end

local function testAPlayerWhoReportedTheResultFarTooEarlyVoidsTheMatch()
  local room, p1, p2, gameCatcher = getRoom()
  room:start_match()
  loadMatch(room)
  sendInputs(room, p2, 5)
  sendResult(room, p2, {2, 1}, 5)
  ServerTesting.clearOutgoingMessages({p1, p2})
  sendInputs(room, p1, 600)
  advance(room, 600)
  assert(room.game == nil and gameCatcher.game.complete ~= true)
  assert(room.win_counts[1] == 0 and room.win_counts[2] == 0)
end

---@param player ServerPlayer
---@param p1Placement integer
---@param p2Placement integer
local function assertPlacements(player, p1Placement, p2Placement)
  local message = player.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult")
  assert(message.content[1].placement == p1Placement and message.content[2].placement == p2Placement)
end

local function testTheOpponentOfAPlayerWhoAbortsWins()
  local room, p1, p2, gameCatcher = getRoom()
  playTwoSeconds(room)
  ServerTesting.clearOutgoingMessages({p1, p2})
  room:handleGameAbort(p1)
  room:update()

  assert(room.game and gameCatcher.game == nil, "the match waits for the result of the player who is left")
  assert(ServerTesting.takeInputsOf(p2, 1) == GIVE_UP)

  sendResult(room, p2, {2, 1}, 121)
  room:update()
  assert(room.game == nil and gameCatcher.game.complete == true)
  assertPlacements(p1, 2, 1)
  assertPlacements(p2, 2, 1)
end

local function testNobodyWinsWhenBothPlayersAbort()
  local room, p1, p2, gameCatcher = getRoom()
  playTwoSeconds(room)
  ServerTesting.clearOutgoingMessages({p1, p2})
  room:handleGameAbort(p1)
  room:handleGameAbort(p2)
  room:update()

  assert(room.game == nil and gameCatcher.game.complete == true)
  assertPlacements(p1, 0, 0)
  assertPlacements(p2, 0, 0)
end

local function testAnAbortWithoutARunningGameIsIgnored()
  local room, p1, p2, gameCatcher = getRoom()
  ServerTesting.clearOutgoingMessages({p2})

  room:handleGameAbort(p1)

  assert(gameCatcher.game == nil, "no match should end when none is running")
  assert(p2.connection.outgoingMessageQueue:len() == 0, "the other player should not hear of it")
end

-- Updates the server, which should log the error and end the room's match without a result
---@param server Server
---@param room Room
---@param errorText string
local function assertServerDropsMatchWithError(server, room, errorText)
  local errors = ServerTesting.collectLogs(function()
    server:update()
  end)
  assert(ServerTesting.countMatching(errors, errorText) > 0)
  assert(room.game == nil and room:getState() == "character select")
  local message = room.players[1].connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameAbort" and message.content.reason == "server_error")
end

local function testAnErrorDropsOnlyTheMatch()
  local server = ServerTesting.getTestServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  ServerTesting.startGame(server, room)
  room.game.updateClock = function() error("broken match") end
  ServerTesting.receiveInput(room.players[1], IDLE)
  assertServerDropsMatchWithError(server, room, "broken match")
end

local function testAnErrorInAnInputDropsOnlyTheMatch()
  local server = ServerTesting.getTestServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  ServerTesting.startGame(server, room)
  room.game.receiveInput = function() error("broken input") end
  ServerTesting.receiveInput(room.players[1], IDLE)
  assertServerDropsMatchWithError(server, room, "broken input")
end

local function testAnErrorWhileSavingTheMatchReturnsTheRoomToCharacterSelect()
  local server = ServerTesting.getTestServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  ServerTesting.startGame(server, room)
  ServerTesting.clearOutgoingMessages(room.players)
  room:connectSignal("matchEnd", room, function() error("broken save") end)
  for _, player in ipairs(room.players) do
    sendResult(room, player, {1, 2}, 5)
  end
  assertServerDropsMatchWithError(server, room, "broken save")
  assert(room.win_counts[1] == 0, "a match without a result counts for nobody")
end

local function testATeamWinsTogether()
  local room, p1, p2, gameCatcher = getRoom()
  room:start_match()
  assert(room.game).replay.rules.teams = {{1, 2}}
  loadMatch(room)
  sendResult(room, p1, {1, 1}, 5)
  sendResult(room, p2, {1, 1}, 5)
  room:update()
  assert(gameCatcher.game:getPlacement(p1) == 1 and gameCatcher.game:getPlacement(p2) == 1)
  assert(room.win_counts[1] == 1 and room.win_counts[2] == 1)
end

local function testRoomsAreUpdatedAtTheirOwnTimes()
  local server = ServerTesting.getTestServer()
  local firstRoom = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  local secondRoom = ServerTesting.setupRoom(server, ServerTesting.players[3], ServerTesting.players[4])
  assert(server:getSecondsToWaitForMessages() == 1, "nothing happens in either room")
  ServerTesting.startGame(server, firstRoom)
  server.now = server.now + 0.005
  ServerTesting.startGame(server, secondRoom)
  for _, room in ipairs({firstRoom, secondRoom}) do
    ServerTesting.receiveInput(room.players[1], IDLE)
    ServerTesting.receiveInput(room.players[1], IDLE)
  end
  server:update()

  local firstWait = server:getSecondsToWaitForMessages()
  assert(math.abs(firstWait - (1 / 60 - 0.005)) < 0.0001, "waits " .. firstWait .. " s")
  ServerTesting.advance(server, firstWait)
  assert(ServerTesting.takeInputsOf(firstRoom.players[2], 1) == IDLE .. IDLE)
  assert(ServerTesting.takeInputsOf(secondRoom.players[2], 1) == IDLE, "the second room's next frame isn't due yet")

  local secondWait = server:getSecondsToWaitForMessages()
  assert(math.abs(secondWait - 0.005) < 0.0001, "waits " .. secondWait .. " s")
  ServerTesting.advance(server, secondWait)
  assert(ServerTesting.takeInputsOf(secondRoom.players[2], 1) == IDLE)
  assert(server:getSecondsToWaitForMessages() == 1, "both rooms wait for their players")
end

local function testAMatchThatIsNoLongerRankedEndsOnce()
  local room, p1, p2 = getRoom()
  local endCount = 0
  local endCounter = {count = function() endCount = endCount + 1 end}
  room:connectSignal("matchEnd", endCounter, endCounter.count)
  playTwoSeconds(room)
  ---@diagnostic disable-next-line: missing-fields
  room.leaderboard = {
    processGameResult = function() return {} end,
    rating_adjustment_approved = function() return false, {"Levels don't match"} end
  }
  assert(room.game).ranked = true
  local ratings = room.ratings
  sendResult(room, p1, {1, 2}, 120)
  sendResult(room, p2, {1, 2}, 120)
  room:update()
  room:dropMatch()
  assert(endCount == 1, "the match ended " .. endCount .. " times")
  assert(room.game == nil and room:getState() == "character select")
  assert(room.ratings == ratings, "ratings that didn't change are gone")
  room:close()
  p1.connection.outgoingMessageQueue:clear()
  p2.connection.outgoingMessageQueue:clear()
end

local function pauseTest()
  local p1 = ServerTesting.players[1]
  p1:updateSettings({inputMethod = "controller", level = 10})
  -- don't want to deal with I/O for the test
  p1.save_replays_publicly = "not at all"
  local room = createRoom({p1}, GameModes.IDs.ONE_PLAYER_ENDLESS)
  local notificationCatcher = { catchCount = 0, catch = function(self) self.catchCount = self.catchCount + 1 end }
  room:connectSignal("pauseToggled", notificationCatcher, notificationCatcher.catch)
  local p2 = ServerTesting.players[2]
  room:add_spectator(p2)
  playTwoSeconds(room)

  assert(notificationCatcher.catchCount == 0)

  p2.connection.outgoingMessageQueue:clear()
  room:togglePause(p1, true)

  local message = p2.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "pauseNotification" and message.content.source == p1.publicPlayerID and message.content.paused == true)
  assert(notificationCatcher.catchCount == 1)
  advance(room, 600 * FRAMES_PER_SECOND)
  assert(room.game, "a pause may last")

  p1.connection.outgoingMessageQueue:clear()
  room:togglePause(p2, false)
  -- p2 cannot toggle pause
  assert(p1.connection.outgoingMessageQueue:len() == 0)
  assert(p2.connection.outgoingMessageQueue:len() == 0)
  assert(notificationCatcher.catchCount == 1)

  room:togglePause(p1, true)
  -- the game is already paused so nothing should happen)
  assert(p1.connection.outgoingMessageQueue:len() == 0)
  assert(p2.connection.outgoingMessageQueue:len() == 0)
  assert(notificationCatcher.catchCount == 1)

  room:togglePause(p1, false)
  assert(notificationCatcher.catchCount == 2)
  message = p2.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "pauseNotification" and message.content.source == p1.publicPlayerID and message.content.paused == false)
end

--- Plays a short match in which both players report `winner` as the outcome and returns its replay.
---@param p1Setting ("not at all" | "anonymously" | "with my name")
---@param p2Setting ("not at all" | "anonymously" | "with my name")
---@param winner integer
---@return ReplayV3 replay
---@return ServerPlayer p1
---@return ServerPlayer p2
local function simulateWinner(p1Setting, p2Setting, winner)
  local room, p1, p2, gameCatcher = getRoom()
  p1.save_replays_publicly = p1Setting
  p2.save_replays_publicly = p2Setting
  playTwoSeconds(room)
  local places = {2, 2}
  places[winner] = 1
  sendResult(room, p1, places, 120)
  sendResult(room, p2, places, 120)
  room:update()
  local replay = gameCatcher.game.replay
  room:close()
  return replay, p1, p2
end

local function replayWinnerTest()
  local replay, p1, p2 = simulateWinner("with my name", "with my name", 1)
  assert(replay.metadata.winnerId == p1.publicPlayerID, "Expected the replay to name player 1 as the winner")

  replay, p1, p2 = simulateWinner("with my name", "with my name", 2)
  assert(replay.metadata.winnerId == p2.publicPlayerID, "Expected the replay to name player 2 as the winner")
end

local function anonymousReplayTest()
  -- each case: who saves anonymously, who wins, and the winnerId the public replay should carry
  local cases = {
    {anonymous = 2, winner = 1, winnerId = function(p1, p2) return p1.publicPlayerID end},
    {anonymous = 2, winner = 2, winnerId = function(p1, p2) return -2 end},
    {anonymous = 1, winner = 1, winnerId = function(p1, p2) return -1 end},
    {anonymous = 1, winner = 2, winnerId = function(p1, p2) return p2.publicPlayerID end},
  }

  for _, case in ipairs(cases) do
    local p1Setting = case.anonymous == 1 and "anonymously" or "with my name"
    local p2Setting = case.anonymous == 2 and "anonymously" or "with my name"
    local replay, p1, p2 = simulateWinner(p1Setting, p2Setting, case.winner)
    local anonymousPlayer = case.anonymous == 1 and p1 or p2
    local description = "player " .. case.anonymous .. " anonymous, player " .. case.winner .. " wins"

    assert(replay.metadata.winnerId == case.winnerId(p1, p2),
           description .. ": expected winnerId " .. tostring(case.winnerId(p1, p2)) .. ", got " .. tostring(replay.metadata.winnerId))
    assert(replay.metadata.winnerId ~= anonymousPlayer.publicPlayerID, description .. ": winnerId leaks the anonymous player's publicId")
    local metadata = replay.metadata.stacks[case.anonymous]
    assert(metadata.name == "anonymous" and metadata.publicId == -case.anonymous, description .. ": stack metadata is not anonymized")
  end
end

-- Plays a short match in which each player reports a result as their client sends it.
-- Returns what the server logged on hearing the reports.
---@param p1Result {places: integer[], gameOverClock: integer?}
---@param p2Result {places: integer[], gameOverClock: integer?}
---@return string[] logged
---@return ServerGame game
local function serverLogsOfResults(p1Result, p2Result)
  local room, p1, p2, gameCatcher = getRoom()
  p1.releaseVersion = "beta 2026-11-25_05-07-40"
  p2.releaseVersion = "stable 2026-05-07_12-45-08"
  playTwoSeconds(room)
  local logged = ServerTesting.collectLogs(function()
    sendResult(room, p1, p1Result.places, p1Result.gameOverClock)
    sendResult(room, p2, p2Result.places, p2Result.gameOverClock)
    room:update()
  end)
  room:close()
  -- the players are shared with later test files, which expect them as they found them
  p1.releaseVersion, p2.releaseVersion = nil, nil
  ServerTesting.clearOutgoingMessages({p1, p2})
  return logged, gameCatcher.game
end

local function testDifferentResultsAreLoggedAsADesync()
  local logged, game = serverLogsOfResults({places = {1, 2}, gameOverClock = 1234}, {places = {1, 2}, gameOverClock = 1240})
  local expected = "results differ: places 1 2 decided on frame 1234 from Bob on beta 2026-11-25_05-07-40; "
                   .. "places 1 2 decided on frame 1240 from Alice on stable 2026-05-07_12-45-08"
  assert(ServerTesting.countMatching(logged, expected) == 1, "expected the desync to be logged, logged:\n" .. table.concat(logged, "\n"))
  assert(game.winnerIndex == 1, "the players agree on who won")
end

local function testNobodyWinsWhenThePlayersDisagree()
  local logged, game = serverLogsOfResults({places = {1, 2}, gameOverClock = 1234}, {places = {2, 1}, gameOverClock = 1234})
  assert(ServerTesting.countMatching(logged, "results differ") == 1, "logged:\n" .. table.concat(logged, "\n"))
  assert(game.complete and game.winnerIndex == nil)
end

local function testAMatchThatRanOutOfTimeHasNoGameOverClock()
  local logged, game = serverLogsOfResults({places = {1, 2}}, {places = {1, 2}})
  assert(ServerTesting.countMatching(logged, "Desync") == 0, "agreeing results should not be logged as a desync")
  assert(game.winnerIndex == 1)
end

local function testAGameOverClockThatIsNotAWholeNumberIsRefused()
  for _, gameOverClock in ipairs({"1234", 12.5, -1}) do
    ServerTesting.collectLogs(function()
      local performances = ServerTesting.createEqualPerformances(2, 500)
      local result = {matchNumber = 1, places = {1, 2}, performances = performances, gameOverClock = gameOverClock}
      local message = ClientMessages.sanitizeMessage({type = "matchResult", content = result})
      assert(message.unknown, "expected " .. tostring(gameOverClock) .. " to be refused")
    end)
  end
end

local function testPlacesWithAMissingOneAreRefused()
  ServerTesting.collectLogs(function()
    local performances = ServerTesting.createEqualPerformances(2, 500)
    local message = ClientMessages.sanitizeMessage({type = "matchResult", content = {matchNumber = 1, places = {nil, 1}, performances = performances}})
    assert(message.unknown)
  end)
end

local function testInvalidPerformancesAreRefused()
  local valid = {framesSurvived = 500, healthLeft = 0, garbageLinesSent = 60}
  local invalid = {
    {framesSurvived = 0.5, healthLeft = 0, garbageLinesSent = 60},
    {framesSurvived = 500, healthLeft = -1, garbageLinesSent = 60},
    {framesSurvived = 500, healthLeft = 0},
    {framesSurvived = 500, healthLeft = 0, garbageLinesSent = 0.25},
    500,
  }
  local function sanitize(performances)
    return ClientMessages.sanitizeMessage({type = "matchResult", content = {matchNumber = 1, places = {1, 2}, performances = performances}})
  end
  ServerTesting.collectLogs(function()
    for i, performance in ipairs(invalid) do
      assert(sanitize({valid, performance}).unknown, "invalid performance " .. i .. " was accepted")
    end
    assert(sanitize(nil).unknown and sanitize({valid}).unknown)
    assert(not sanitize({valid, valid}).unknown)
  end)
end

-- Returns the ranked status the last message about it in the queue gave, and empties the queue
---@param queue Queue
---@return boolean?
local function takeLastRankedStatus(queue)
  local ranked
  for i = queue.first, queue.last do
    if queue[i].messageText.type == "rankedUpdate" then
      ranked = queue[i].messageText.content.ranked
    end
  end
  queue:clear()
  return ranked
end

local function testTurningRankedOffIsTold()
  local p1, p2 = ServerTesting.players[1], ServerTesting.players[2]
  p1:updateSettings({level = 10, wants_ranked_match = false, wants_ready = false})
  p2:updateSettings({level = 10, wants_ranked_match = true, wants_ready = false})
  local leaderboard = {
    getRating = function() return 1500 end,
    getPlacementProgress = function() end,
    getLeagueName = function() return "Gold" end,
    rating_adjustment_approved = function() return true, {} end,
  }
  local room = Room(1, {p1, p2}, GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), leaderboard, function() return now end)
  local queue = p2.connection.outgoingMessageQueue
  queue:clear()
  p1:updateSettings({wants_ranked_match = true})
  assert(takeLastRankedStatus(queue) == true, "the room should be ranked once both players want it")
  p1:updateSettings({wants_ranked_match = false})
  assert(takeLastRankedStatus(queue) == false, "the room should tell that it is casual again")
  room:close()
  p1.connection.outgoingMessageQueue:clear()
  queue:clear()
end

local function testAPlayersChoiceIsToldInARoomThatIsCasualAnyway()
  local p1, p2 = ServerTesting.players[1], ServerTesting.players[2]
  p1:updateSettings({level = 10, wants_ranked_match = true, wants_ready = false})
  p2:updateSettings({level = 10, wants_ranked_match = true, wants_ready = false})
  local leaderboard = {
    getRating = function() return 1500 end,
    getPlacementProgress = function() end,
    getLeagueName = function() return "Gold" end,
    rating_adjustment_approved = function() return false, {"Levels don't match"} end,
  }
  local room = Room(1, {p1, p2}, GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), leaderboard, function() return now end)
  local queue = p2.connection.outgoingMessageQueue
  queue:clear()
  p1:updateSettings({wants_ranked_match = false})
  assert(takeLastRankedStatus(queue) == false, "the opponent should be told of the change")
  assert(room.rankedReasons[1] == p1.name .. " doesn't want ranked", "the reason is still " .. room.rankedReasons[1])
  room:close()
  p1.connection.outgoingMessageQueue:clear()
  queue:clear()
end

local function testJoiningARoomTellsWhyItIsCasual()
  local room, p1, p2 = getRoom()
  room.rankedReasons = {"Levels don't match"}
  local content = ServerProtocol.sendRoomUpdate(room, false).messageText.content
  assert(content.reasons and content.reasons[1] == "Levels don't match", "the update leaves the reason out")
  room:close()
  p1.connection.outgoingMessageQueue:clear()
  p2.connection.outgoingMessageQueue:clear()
end

basicTest()
replayWinnerTest()
anonymousReplayTest()
testAPlayerTooFarBehindVoidsTheMatchForEveryone()
testAPlayerWhoDoesNotLoadVoidsTheMatch()
testAPlayerWhoReportedTheResultIsNotTooFarBehind()
testAPlayerWhoReportedTheResultFarTooEarlyVoidsTheMatch()
testTheOpponentOfAPlayerWhoAbortsWins()
testNobodyWinsWhenBothPlayersAbort()
testAnAbortWithoutARunningGameIsIgnored()
testAnErrorDropsOnlyTheMatch()
testAnErrorInAnInputDropsOnlyTheMatch()
testAnErrorWhileSavingTheMatchReturnsTheRoomToCharacterSelect()
testATeamWinsTogether()
testRoomsAreUpdatedAtTheirOwnTimes()
testAMatchThatIsNoLongerRankedEndsOnce()
pauseTest()
testDifferentResultsAreLoggedAsADesync()
testNobodyWinsWhenThePlayersDisagree()
testAMatchThatRanOutOfTimeHasNoGameOverClock()
testTurningRankedOffIsTold()
testAPlayersChoiceIsToldInARoomThatIsCasualAnyway()
testJoiningARoomTellsWhyItIsCasual()
testAGameOverClockThatIsNotAWholeNumberIsRefused()
testPlacesWithAMissingOneAreRefused()
testInvalidPerformancesAreRefused()
