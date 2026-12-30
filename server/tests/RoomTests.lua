---@diagnostic disable: undefined-field, invisible, inject-field
local Room = require("server.Room")
local ClientMessages = require("server.ClientMessages")
local ClientProtocol = require("common.network.ClientProtocol")
local ServerProtocol = require("common.network.ServerProtocol")
local ServerTesting = require("server.tests.ServerTesting")
local GameModes = require("common.data.GameModes")
local consts = require("common.engine.consts")

COMPRESS_REPLAYS_ENABLED = true

local function getRoom()
  local p1 = ServerTesting.players[1]
  local p2 = ServerTesting.players[2]
  p1:updateSettings({inputMethod = "controller", level = 10})
  p2:updateSettings({inputMethod = "controller", level = 10})
  -- don't want to deal with I/O for the test
  p1.save_replays_publicly = "not at all"
  local room = Room(1, {p1, p2}, GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS))
  -- the game is being cleared from the room when it ends so catch the reference to assert against
  local gameCatcher = {
    catch = function(self, game) self.game = game end
  }
  room:connectSignal("matchEnd", gameCatcher, gameCatcher.catch)

  return room, p1, p2, gameCatcher
end

local function basicTest()
  local room, p1, p2, gameCatcher = getRoom()
  for i, player in ipairs(room.players) do
    assert(player.state == "character select")
    local firstMsg = player.connection.outgoingMessageQueue:pop()
    assert(firstMsg.messageText.type == "createRoom", "Expected create_room message")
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
    assert(firstMsg.messageText.type == "matchStart", "Expected match_start message")
  end

  for i = 1, 909 do
    room:broadcastInput("A", p1)
    room:broadcastInput("A", p2)
  end

  room:handleGameOverOutcome({outcome = 1}, p2)

  -- winner usually sends a few more inputs until they get the messages from the other play that the match is over
  room:broadcastInput("A", p1)
  room:broadcastInput("A", p1)
  room:broadcastInput("A", p1)

  room:handleGameOverOutcome({outcome = 1}, p1)
  assert(gameCatcher.game, "Expected the game catcher to catch the game")
  local replay = gameCatcher.game.replay
  assert(replay.stacks[1].inputs == "A912")
  assert(replay.stacks[2].inputs == "A909")
  assert(p1.state == "character select")
  assert(p2.state == "character select")
  assert(room.win_counts[1] == 1)
  assert(room.win_counts[2] == 0)
  assert(gameCatcher.game.winnerIndex == 1)
  assert(gameCatcher.game.winnerId == p1.publicPlayerID)
  assert(p1.connection.outgoingInputQueue:len() == 909)
  assert(p2.connection.outgoingInputQueue:len() == 912)

  for i, player in ipairs(room.players) do
    assert(player.state == "character select")
    local message = player.connection.outgoingMessageQueue:pop().messageText
    assert(message.type == "gameResult", "Expected player " .. i .. " to have received 1 gameResult message")
  end

  room:close()
  for i, player in ipairs({p1, p2}) do
    assert(player.state == "lobby")
    local firstMsg = player.connection.outgoingMessageQueue:pop()
    assert(firstMsg.messageText.type == "leaveRoom", "Expected leave_room message")
  end
end

---@param room Room
---@param player ServerPlayer
---@param count integer
local function sendInputs(room, player, count)
  for _ = 1, count do
    room:broadcastInput("A", player)
  end
end

local function testAPlayerTooFarBehindVoidsTheMatchForEveryone()
  local room, p1, p2, gameCatcher = getRoom()
  local spectator = ServerTesting.players[3]
  room:add_spectator(spectator)
  room:start_match()
  sendInputs(room, p2, 5)
  sendInputs(room, p1, 5 + consts.MAX_LAG)
  room:update()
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

-- p2 went out and stopped sending, which p1's client doesn't know yet
local function testAPlayerWhoReportedTheResultIsNotTooFarBehind()
  local room, p1, p2 = getRoom()
  room:start_match()
  sendInputs(room, p2, 5)
  sendInputs(room, p1, 10)
  room:handleGameOverOutcome({outcome = 1}, p2)
  sendInputs(room, p1, consts.MAX_LAG)
  room:update()
  assert(room.game)
end

-- p1 aborts for no reason while p2 reports a win
local function abortTest2()
  local room, p1, p2, gameCatcher = getRoom()
  room:start_match()
  for i = 1, 120 do
    -- simulate inputs
    room:broadcastInput("A", p1)
    room:broadcastInput("A", p2)
  end

  p1.connection.outgoingMessageQueue:clear()
  p2.connection.outgoingMessageQueue:clear()
  room:handleGameAbort(p1)

  -- expectation is that the match did not end
  assert(room.game)
  assert(assert(room.game).complete ~= true)
  assert(gameCatcher.game == nil)

  assert(p2.connection.outgoingMessageQueue:len() == 0)

  room:handleGameOverOutcome({outcome = 2}, p2)

  assert(room.game == nil)

  local game = gameCatcher.game
  assert(game.complete == true)

  local message = p2.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult" and message.content[1].placement == 2 and message.content[2].placement == 1)
  message = p1.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult" and message.content[1].placement == 2 and message.content[2].placement == 1)
end

-- both players abort, which is a loss for each and so a tie
local function abortTest3()
  local room, p1, p2, gameCatcher = getRoom()
  room:start_match()
  for i = 1, 120 do
    -- simulate inputs
    room:broadcastInput("A", p1)
    room:broadcastInput("A", p2)
  end

  p1.connection.outgoingMessageQueue:clear()
  p2.connection.outgoingMessageQueue:clear()
  room:handleGameAbort(p1)
  room:handleGameAbort(p2)

  assert(room.game == nil)

  local game = gameCatcher.game
  assert(game.complete == true)

  local message = p2.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult" and message.content[1].placement == 0 and message.content[2].placement == 0)
  message = p1.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult" and message.content[1].placement == 0 and message.content[2].placement == 0)
end

local function testAReportWithoutARunningGameIsIgnored()
  local room, p1, p2, gameCatcher = getRoom()
  p2.connection.outgoingMessageQueue:clear()

  room:handleGameOverOutcome({outcome = 1}, p1)
  room:handleGameAbort(p1)

  assert(gameCatcher.game == nil, "no match should end when none is running")
  assert(not room.recentGameAbort, "an abort without a game should not count as one")
  assert(p2.connection.outgoingMessageQueue:len() == 0, "the other player should not hear of it")
end

local function testALonePlayersAbortWithoutARunningGameIsIgnored()
  local p1 = ServerTesting.players[1]
  local room = Room(1, {p1}, GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS))

  room:handleGameAbort(p1)

  assert(not room.recentGameAbort, "an abort without a game should not count as one")
end

local function pauseTest()
  local p1 = ServerTesting.players[1]
  p1:updateSettings({inputMethod = "controller", level = 10})
  -- don't want to deal with I/O for the test
  p1.save_replays_publicly = "not at all"
  local room = Room(1, {p1}, GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS))
  local notificationCatcher = { catchCount = 0, catch = function(self) self.catchCount = self.catchCount + 1 end }
  room:connectSignal("pauseToggled", notificationCatcher, notificationCatcher.catch)
  local p2 = ServerTesting.players[2]
  room:add_spectator(p2)
  room:start_match()
  for i = 1, 120 do
    room:broadcastInput("A", p1)
  end

  assert(notificationCatcher.catchCount == 0)

  p2.connection.outgoingMessageQueue:clear()
  room:togglePause(p1, true)

  local message = p2.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "pauseNotification" and message.content.source == p1.publicPlayerID and message.content.paused == true)
  assert(notificationCatcher.catchCount == 1)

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
  room:start_match()
  for i = 1, 120 do
    room:broadcastInput("A", p1)
    room:broadcastInput("A", p2)
  end
  room:handleGameOverOutcome({outcome = winner}, p1)
  room:handleGameOverOutcome({outcome = winner}, p2)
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

-- Plays a short match in which each player reports an outcome and the frame their game ended on, as their client sends it.
-- Returns what the server logged on hearing the reports.
---@param p1Report {outcome: integer, gameOverClock: integer?}
---@param p2Report {outcome: integer, gameOverClock: integer?}
---@return string[] logged
---@return ServerPlayer p1
---@return ServerPlayer p2
local function serverLogsOfResults(p1Report, p2Report)
  local room, p1, p2 = getRoom()
  p1.releaseVersion = "beta 2026-11-25_05-07-40"
  p2.releaseVersion = "stable 2026-05-07_12-45-08"
  room:start_match()
  for i = 1, 120 do
    room:broadcastInput("A", p1)
    room:broadcastInput("A", p2)
  end
  local logged = ServerTesting.collectLogs(function()
    for _, report in ipairs({{p1, p1Report}, {p2, p2Report}}) do
      local message = ClientProtocol.reportLocalGameResult(report[2].outcome, report[2].gameOverClock).messageText
      room:handleGameOverOutcome(ClientMessages.sanitizeGameResult(message), report[1])
    end
  end)
  room:close()
  -- the players are shared with later test files, which expect them as they found them
  p1.releaseVersion, p2.releaseVersion = nil, nil
  ServerTesting.clearOutgoingMessages({p1, p2})
  return logged, p1, p2
end

local function testGamesEndingOnDifferentFramesAreLoggedAsADesync()
  local logged, p1, p2 = serverLogsOfResults({outcome = 1, gameOverClock = 1234}, {outcome = 1, gameOverClock = 1240})

  local expected = "Desync: clients " .. p1.name .. " on beta 2026-11-25_05-07-40 and " .. p2.name .. " on stable 2026-05-07_12-45-08"
                   .. " agree on outcome 1 but end the game on frames 1234 and 1240"
  assert(ServerTesting.countMatching(logged, expected) == 1, "expected the desync to be logged, logged:\n" .. table.concat(logged, "\n"))
end

local function testGamesEndingOnTheSameFrameAreNotADesync()
  local logged = serverLogsOfResults({outcome = 1, gameOverClock = 1234}, {outcome = 1, gameOverClock = 1234})

  assert(ServerTesting.countMatching(logged, "Desync") == 0, "agreeing games should not be logged as a desync")
end

local function testAClientThatSendsNoFrameIsNotADesync()
  local logged = serverLogsOfResults({outcome = 1, gameOverClock = 1234}, {outcome = 1})

  assert(ServerTesting.countMatching(logged, "Desync") == 0, "a client from before game over clocks can't be compared")
end

local function testDisagreeingOutcomesAreLoggedAsADesyncWithTheirFrames()
  local logged, p1, p2 = serverLogsOfResults({outcome = 1, gameOverClock = 1234}, {outcome = 2, gameOverClock = 1234})

  local expected = "Desync: clients " .. p1.name .. " on beta 2026-11-25_05-07-40 and " .. p2.name .. " on stable 2026-05-07_12-45-08"
                   .. " disagree on their game outcome, reporting outcomes 1 and 2 on frames 1234 and 1234. So the server will declare a tie."
  assert(ServerTesting.countMatching(logged, expected) == 1, "expected the disagreement to be logged, logged:\n" .. table.concat(logged, "\n"))
end

local function testAGameOverClockThatIsNotAWholeNumberIsDropped()
  for _, gameOverClock in ipairs({"1234", 12.5, -1}) do
    local sanitized = ClientMessages.sanitizeGameResult({game_over = true, outcome = 1, game_over_clock = gameOverClock})
    assert(sanitized.game_over_clock == nil, "expected " .. tostring(gameOverClock) .. " to be dropped")
  end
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
  local room = Room(1, {p1, p2}, GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), leaderboard)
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
  local room = Room(1, {p1, p2}, GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), leaderboard)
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
  for _, message in ipairs({ServerProtocol.createRoom(room), ServerProtocol.spectateRequestGranted(room)}) do
    local content = message.messageText.content
    assert(content.reasons and content.reasons[1] == "Levels don't match", message.messageText.type .. " leaves the reason out")
  end
  room:close()
  p1.connection.outgoingMessageQueue:clear()
  p2.connection.outgoingMessageQueue:clear()
end

basicTest()
replayWinnerTest()
anonymousReplayTest()
testAPlayerTooFarBehindVoidsTheMatchForEveryone()
testAPlayerWhoReportedTheResultIsNotTooFarBehind()
abortTest2()
abortTest3()
testAReportWithoutARunningGameIsIgnored()
testALonePlayersAbortWithoutARunningGameIsIgnored()
pauseTest()
testGamesEndingOnDifferentFramesAreLoggedAsADesync()
testGamesEndingOnTheSameFrameAreNotADesync()
testAClientThatSendsNoFrameIsNotADesync()
testDisagreeingOutcomesAreLoggedAsADesyncWithTheirFrames()
testTurningRankedOffIsTold()
testAPlayersChoiceIsToldInARoomThatIsCasualAnyway()
testJoiningARoomTellsWhyItIsCasual()
testAGameOverClockThatIsNotAWholeNumberIsDropped()
