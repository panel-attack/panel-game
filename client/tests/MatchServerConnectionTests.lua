local consts = require("common.engine.consts")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local MatchRules = require("common.data.MatchRules")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local MatchServerConnection = require("client.src.network.MatchServerConnection")
local ServerMatchInputBroadcaster = require("server.ServerMatchInputBroadcaster")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")
local tableUtils = require("common.lib.tableUtils")

local FRAMES_PER_SECOND = 60

-- Delivers messages in the order they were sent, each some frames later
---@class DelayedLine
---@field messages {message: any, arrivalFrame: integer}[]
---@overload fun(): DelayedLine
local DelayedLine = class(function(self)
  self.messages = {}
end)

function DelayedLine:send(message, arrivalFrame)
  local previous = self.messages[#self.messages]
  if previous then
    arrivalFrame = math.max(arrivalFrame, previous.arrivalFrame)
  end
  self.messages[#self.messages + 1] = {message = message, arrivalFrame = arrivalFrame}
end

---@return any[]
function DelayedLine:receive(frame)
  local arrived = {}
  while self.messages[1] and self.messages[1].arrivalFrame <= frame do
    arrived[#arrived + 1] = table.remove(self.messages, 1).message
  end
  return arrived
end

local FRAMES_BETWEEN_HASHES = 600

-- Returns a hash of the state that decides how the stack goes on
---@param stack Stack
---@return integer
local function createStackHash(stack)
  local hash = 0
  local function addValue(value)
    hash = (hash * 31 + value) % (2 ^ 31 - 1)
  end
  for _, value in ipairs({stack.stopWatch, stack.displacement, stack.health, stack.speed, stack.chain_counter, stack.score}) do
    addValue(value)
  end
  for row = 1, #stack.panels do
    for column = 1, stack.width do
      local panel = stack.panels[row][column]
      addValue(panel.color)
      addValue(#panel.state)
      addValue(panel.timer)
    end
  end
  return hash
end

-- Keeps the hashes of the match's stacks at regular frames while it runs, those of the last run where a stack was rolled back
---@param match Match
---@return table<integer, integer>[] hashes by stack and frame
local function recordStackHashes(match)
  local hashes = {}
  for i, stack in ipairs(match.stacks) do
    ---@cast stack -SimulatedStack
    hashes[i] = {}
    stack:connectSignal("finishedRun", hashes, function()
      if stack.clock % FRAMES_BETWEEN_HASHES == 0 then
        hashes[i][stack.clock] = createStackHash(stack)
      end
    end)
  end
  return hashes
end

-- A client of an online match whose players press recorded inputs, one every frame it isn't frozen
---@class TestClient : MatchMessageSender
---@field getDelay fun(frame: integer, playerNumber: integer): integer how many frames an input sent on the frame takes
---@field match Match
---@field playerNumbers integer[] who plays on it
---@field inputs string[] what every player of the match presses
---@field serverConnection MatchServerConnection
---@field upstreams DelayedLine[] the inputs of its players on their way to the server, by player number
---@field downstream DelayedLine the bundles on their way from the server
---@field frame integer
---@field framesPlayed integer
---@field hashes table<integer, integer>[] by stack and frame
---@field result string? the places it reported, nil until its match ended or if nobody plays on it
---@field performances StackPerformance[]? what it reported every player did, nil as long as there is no result
---@overload fun(playerNumbers: integer[], getDelay: (fun(frame: integer, playerNumber: integer): integer), createMatch: fun(): Match, string[], Stack[]): TestClient
local TestClient = class(
---@param self TestClient
---@param playerNumbers integer[]
---@param getDelay fun(frame: integer, playerNumber: integer): integer
---@param createMatch fun(): Match, string[], Stack[]
function(self, playerNumbers, getDelay, createMatch)
  self.getDelay = getDelay
  self.playerNumbers = playerNumbers
  local stacks
  self.match, self.inputs, stacks = createMatch()
  for _, matchStack in ipairs(self.match.stacks) do
    matchStack:setMaxRunsPerFrame(3)
  end
  local localStacks = {}
  self.upstreams = {}
  for i, playerNumber in ipairs(playerNumbers) do
    localStacks[i] = stacks[playerNumber]
    localStacks[i].is_local = true
    self.upstreams[playerNumber] = DelayedLine()
  end
  self.serverConnection = MatchServerConnection(self.match, 1, localStacks, self)
  self.serverConnection:begin()
  self.downstream = DelayedLine()
  self.frame = 0
  self.framesPlayed = 0
  self.hashes = recordStackHashes(self.match)
end)

function TestClient:sendInput(input, playerNumber)
  self.upstreams[playerNumber]:send(input, self.frame + self.getDelay(self.frame, playerNumber))
end

function TestClient:sendMatchResult(_, places, performances, gameOverClock)
  self.performances = performances
  self.result = table.concat(places, " ") .. " on frame " .. tostring(gameOverClock)
end

function TestClient:run(frame)
  self.frame = frame
  for _, body in ipairs(self.downstream:receive(frame)) do
    self.serverConnection:receiveInputBundle(body)
  end

  repeat
    self.framesPlayed = self.framesPlayed + 1
    for _, playerNumber in ipairs(self.playerNumbers) do
      local stack = self.match.stacks[playerNumber]
      ---@cast stack -SimulatedStack
      if self.serverConnection:isTakingInput(stack) then
        local input = self.inputs[playerNumber]:sub(self.framesPlayed, self.framesPlayed)
        if input == "" then
          input = KeyDataEncoding.idle
        end
        stack:receiveConfirmedInput(input)
        self.serverConnection:sendInput(stack, input)
      end
    end
    self.match:run()
    self.serverConnection:update()
    if self.match:hasEnded() then
      self.serverConnection:reportResult()
    end
  until self.match.ended or self.framesPlayed >= frame
end

-- A client can run its own stack past the end of the match before it learns of it, so what happened there doesn't count
---@param match Match
---@return string
local function describeMatch(match)
  local parts = {}
  for i, stack in ipairs(match.stacks) do
    if not match.gameOverClock then
      parts[i] = string.format("stack %d scored %d when time ran out", i, stack.score)
    elseif stack:game_ended() and stack.game_over_clock <= match.gameOverClock then
      parts[i] = string.format("stack %d went out on frame %d and scored %d", i, stack.game_over_clock, stack.score)
    else
      parts[i] = string.format("stack %d won", i)
    end
    parts[i] = parts[i] .. " in place " .. match:getPlaceOfStack(i)
  end
  return table.concat(parts, "\n")
end

-- Asserts that the client reported what the players of other clients did in the expected match
---@param client TestClient
---@param expectedMatch Match
local function assertSamePerformances(client, expectedMatch)
  for i, performance in ipairs(client.performances or {}) do
    if not tableUtils.contains(client.playerNumbers, i) then
      local expected = json.encode(expectedMatch:getPerformance(i))
      local actual = json.encode(performance)
      assert(actual == expected, "player " .. i .. " did " .. expected .. ", reported " .. actual)
    end
  end
end

---@param inputs string[][]
---@param createMatch fun(): Match, string[], Stack[]
---@return Match
---@return table<integer, integer>[] hashes by stack and frame
local function playWithoutDelay(inputs, createMatch)
  local match = createMatch()
  local hashes = recordStackHashes(match)
  for i, stack in ipairs(match.stacks) do
    stack:receiveConfirmedInput(table.concat(inputs[i]))
  end
  while not match:hasEnded() do
    local clock = match.clock
    match:run()
    assert(match.clock > clock, "the server's inputs end before the match does")
  end
  return match, hashes
end

-- Asserts that the client's stacks went through the expected states until the match was decided
---@param client TestClient
---@param expectedHashes table<integer, integer>[] by stack and frame
---@param lastFrame number
local function assertSameHashes(client, expectedHashes, lastFrame)
  assert(expectedHashes[1][FRAMES_BETWEEN_HASHES], "the match is too short to compare any hashes")
  for i, hashesOfStack in ipairs(expectedHashes) do
    for frame, hash in pairs(hashesOfStack) do
      assert(frame > lastFrame or client.hashes[i][frame] == hash, "stack " .. i .. " differs on frame " .. frame)
    end
  end
end

-- Plays a match of recorded players, every one there is unless createMatch says otherwise, through the server's inputs, until every client's match ended.
-- Asserts that they all ended up in the match the server's inputs give.
---@param getDelay fun(clientNumber: integer, frame: integer, playerNumber: integer?): integer how many frames a message sent on the frame takes, an input of the player or a bundle to the client if there is none
---@param isFrozen (fun(clientNumber: integer, frame: integer): boolean)?
---@param leaveFrames table<integer, integer>? the frame a client's connection is lost on, by client number
---@param createMatch (fun(): Match, string[], Stack[])?
---@param playersOfClients integer[][]? the player numbers on each client, one client per player if nil
---@return TestClient[] clients
---@return ServerMatchInputBroadcaster inputBroadcaster
local function playOnline(getDelay, isFrozen, leaveFrames, createMatch, playersOfClients)
  leaveFrames = leaveFrames or {}
  createMatch = createMatch or TeamMatchTestingUtils.createMatchOfRecordedPlayers
  local clients = {}
  local inputMethods = {}
  local stackCount = #createMatch().stacks
  for i = 1, stackCount do
    inputMethods[i] = "controller"
  end
  for i, playerNumbers in ipairs(playersOfClients or TeamMatchTestingUtils.createTeamsOfOne(stackCount)) do
    clients[i] = TestClient(playerNumbers, function(frame, playerNumber)
      return getDelay(i, frame, playerNumber)
    end, createMatch)
  end
  local inputBroadcaster = ServerMatchInputBroadcaster(inputMethods)

  local frame = 0
  local unfinishedCount
  repeat
    frame = frame + 1
    unfinishedCount = 0
    for i, client in ipairs(clients) do
      for _, playerNumber in ipairs(client.playerNumbers) do
        if leaveFrames[i] == frame then
          inputBroadcaster:giveUpForPlayer(playerNumber)
        elseif (leaveFrames[i] or math.huge) > frame then
          for _, input in ipairs(client.upstreams[playerNumber]:receive(frame)) do
            assert(inputBroadcaster:receiveInput(playerNumber, input))
          end
        end
      end
    end

    inputBroadcaster:moveClock(frame / FRAMES_PER_SECOND)
    for i = 1, stackCount do
      if inputBroadcaster:isPlayerOutOfStep(i, consts.MAX_LAG) then
        inputBroadcaster:giveUpForPlayer(i)
      end
    end
    local body = inputBroadcaster:takeBundle()
    for i, client in ipairs(clients) do
      local leaveFrame = leaveFrames[i] or math.huge
      if leaveFrame > frame and not client.match.ended then
        unfinishedCount = unfinishedCount + 1
        if body then
          client.downstream:send(body, frame + getDelay(i, frame))
        end
        local isClientFrozen = isFrozen and isFrozen(i, frame)
        if not isClientFrozen then
          client:run(frame)
        end
      end
    end
    assert(frame < 30000, "the match never ended")
  until unfinishedCount == 0

  local expectedMatch, expectedHashes = playWithoutDelay(inputBroadcaster:getInputs(), createMatch)
  for i, client in ipairs(clients) do
    if not leaveFrames[i] then
      local actual, expected = describeMatch(client.match), describeMatch(expectedMatch)
      assert(actual == expected, "client " .. i .. " expected\n" .. expected .. "\ngot\n" .. actual)
      local isPlaying = #client.playerNumbers > 0
      assert(client.result == (isPlaying and clients[#clients].result or nil), "client " .. i .. " reported " .. tostring(client.result))
      assertSamePerformances(client, expectedMatch)
      assertSameHashes(client, expectedHashes, expectedMatch.gameOverClock or math.huge)
    end
  end
  return clients, inputBroadcaster
end

local function countRollbacks(client)
  local count = 0
  for _, stack in ipairs(client.match.stacks) do
    count = count + stack.rollbackCount
  end
  return count
end

local function testDelayedClientsEndUpInTheSameMatch()
  local clients = playOnline(function(playerNumber, frame)
    return playerNumber * 7 + (frame * playerNumber) % 11
  end)
  assert(countRollbacks(clients[1]) > 0, "no stack was rolled back, so this doesn't test anything")
end

testDelayedClientsEndUpInTheSameMatch()

-- The second player's inputs stop reaching the server for longer than it waits, but the bundles go on reaching them
local function testALatePlayerTakesOverTheServersInputs()
  local clients, inputBroadcaster = playOnline(function(playerNumber, frame)
    if playerNumber == 2 and frame > 700 then
      return 400
    end
    return 5
  end)
  assert(not inputBroadcaster:isPlayerStillIn(2) and #inputBroadcaster:getInputs()[2] < 1000, "the late player should have given up")
  assert(clients[2].serverConnection:isWatching(), "the late player should only watch")
  assert(clients[2].match.stacks[2].rollbackCount > 0, "the late player's own stack should have been rolled back")
end

testALatePlayerTakesOverTheServersInputs()

local function testAFrozenClientCatchesUp()
  local clients, inputBroadcaster = playOnline(function()
    return 6
  end, function(playerNumber, frame)
    if playerNumber == 3 then
      return frame > 500 and frame < 650
    end
    if playerNumber == 5 then
      return frame > 800 and frame < 1100
    end
    return false
  end)
  assert(#inputBroadcaster:getInputs()[3] > 1000, "a player who catches up in time should go on")
  assert(clients[5].serverConnection:isWatching(), "a player who doesn't catch up in time should give up")
end

testAFrozenClientCatchesUp()

local function testThePlayersLeftPlayOnAfterOthersLeave()
  local _, inputBroadcaster = playOnline(function(playerNumber)
    return playerNumber * 10
  end, nil, {[1] = 650, [4] = 1000})
  assert(#inputBroadcaster:getInputs()[1] < 650)
end

testThePlayersLeftPlayOnAfterOthersLeave()

-- The fourth player hears nothing for 10 seconds while the server goes on hearing them
local function testAClientThatHearsNothingPlaysOnAndCatchesUp()
  local clients, inputBroadcaster = playOnline(function(clientNumber, frame, playerNumber)
    if clientNumber == 4 and not playerNumber and frame > 500 and frame < 1100 then
      return 1100 - frame
    end
    return 5
  end)
  assert(#inputBroadcaster:getInputs()[4] > 1100, "a player whose inputs are in time should stay in")
  assert(clients[4].match.stacks[4].rollbackBuffer.size > consts.MAX_LAG + 1, "the client never had to go back further than usual")
end

testAClientThatHearsNothingPlaysOnAndCatchesUp()

local function testPlayersOnOneClientEndUpInTheSameMatch()
  local clients = playOnline(function(clientNumber, frame)
    return clientNumber * 9 + frame % 11
  end, nil, nil, nil, {{1, 4}, {}, {2, 3, 5}, {6}})
  assert(countRollbacks(clients[1]) > 0, "no stack was rolled back, so this doesn't test anything")
  assert(clients[2].serverConnection:isWatching(), "a client without players only watches")
end

testPlayersOnOneClientEndUpInTheSameMatch()

-- The inputs of the second of two players on a client stop reaching the server for longer than it waits
local function testTheServerGivesUpForOnePlayerOfAClient()
  local clients, inputBroadcaster = playOnline(function(_, frame, playerNumber)
    if playerNumber == 2 and frame > 700 then
      return 400
    end
    return 5
  end, nil, nil, nil, {{1, 2}, {3}, {4}, {5}, {6}})
  local inputs = inputBroadcaster:getInputs()
  assert(#inputs[2] < 1000, "the late player should have given up")
  assert(#inputs[1] > 1000, "the other player on the client should go on")
  assert(clients[1].match.stacks[2].rollbackCount > 0, "the late player's stack should have been rolled back")
end

testTheServerGivesUpForOnePlayerOfAClient()

---@param rules MatchRules
---@return fun(): Match, string[], Stack[]
local function createMatchOfTwo(rules)
  return function()
    return TeamMatchTestingUtils.createMatchOfReplays({TeamMatchTestingUtils.VERSUS_REPLAYS[1]}, rules)
  end
end

local function testTwoPlayersEndUpInTheSameMatch()
  local rules = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS).matchRules
  local clients = playOnline(function(playerNumber, frame)
    return playerNumber * 30 + frame % 11
  end, nil, nil, createMatchOfTwo(rules))
  assert(countRollbacks(clients[1]) > 0, "no stack was rolled back, so this doesn't test anything")
  assert(clients[1].match.gameOverClock, "a versus match ends with a stack going out")
end

testTwoPlayersEndUpInTheSameMatch()

local function testAMatchThatRunsOutOfTimeEndsTheSameForBoth()
  local rules = deepcpy(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_TIME_ATTACK).matchRules)
  rules.matchEndConditions[MatchRules.MatchEndConditions.TIME_LIMIT] = 1200
  local clients = playOnline(function(playerNumber, frame)
    return playerNumber * 7 + frame % 11
  end, nil, nil, createMatchOfTwo(rules))
  assert(not clients[1].match.gameOverClock, "a stack went out before the time ran out")
end

testAMatchThatRunsOutOfTimeEndsTheSameForBoth()
