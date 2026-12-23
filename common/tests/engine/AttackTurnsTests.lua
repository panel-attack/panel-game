local GameModes = require("common.data.GameModes")
local MatchRules = require("common.data.MatchRules")
local LevelPresets = require("common.data.LevelPresets")
local Match = require("common.engine.Match")
local GeneratorSource = require("common.engine.GeneratorSource")
local ReplayV3 = require("common.data.ReplayV3")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local tableUtils = require("common.lib.tableUtils")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")

local runFrames, sendCombo = TeamMatchTestingUtils.runFrames, TeamMatchTestingUtils.sendCombo

---@param teams integer[][]
---@param stackCount integer
---@return Match match its stacks idle and never rise
local function createIdleMatch(teams, stackCount)
  local match = Match(GeneratorSource(1, true), TeamMatchTestingUtils.createTeamRules(teams))
  for _ = 1, stackCount do
    local stack = match:createStackWithSettings(LevelPresets.getModern(1), false, "controller")
    stack.behaviours.passiveRaise = false
    stack:setMaxRunsPerFrame(1)
    stack:receiveConfirmedInput(string.rep("A", 10000))
  end
  match:addVersusTargets()
  match:start()
  match:setAlwaysSaveRollbacks(true)
  return match
end

---@param match Match
---@return string # source>target:width of every piece of garbage, by the stack it lands on and the order it lands in
local function describeLandings(match)
  local parts = {}
  local garbageRouter = assert(match.garbageRouter)
  for _, landings in ipairs(garbageRouter.landingsByTarget) do
    for _, landing in ipairs(landings) do
      parts[#parts + 1] = landing.senderIndex .. ">" .. landing.targetIndex .. ":" .. landing.garbage.width
    end
  end
  return table.concat(parts, " ")
end

---@param match Match
---@param expected string
local function assertLandings(match, expected)
  local actual = describeLandings(match)
  assert(actual == expected, "expected the landings " .. expected .. ", got " .. actual)
end

local function testCombosGoRoundInSeatOrder()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(4), 4)
  for width = 3, 6 do
    sendCombo(match.stacks[2], width)
    runFrames(match, 200)
  end
  assertLandings(match, "2>1:5 2>3:3 2>3:6 2>4:4")
end

testCombosGoRoundInSeatOrder()

local function testTeammatesAreNotAttacked()
  local match = createIdleMatch({{1, 2}, {3, 4}}, 4)
  for width = 3, 5 do
    sendCombo(match.stacks[1], width)
    runFrames(match, 200)
  end
  assertLandings(match, "1>3:3 1>3:5 1>4:4")
end

testTeammatesAreNotAttacked()

local function testEachKindOfAttackHasItsOwnTurns()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(4), 4)
  local stack = match.stacks[1]
  sendCombo(stack, 4)
  runFrames(match, 200)
  sendCombo(stack, 3, true)
  runFrames(match, 200)
  stack.outgoingGarbage:addChainLink(stack.stopWatch, 1, 1)
  stack.outgoingGarbage:finalizeCurrentChain(stack.stopWatch)
  runFrames(match, 200)
  sendCombo(stack, 5)
  runFrames(match, 200)
  assertLandings(match, "1>2:4 1>2:3 1>2:6 1>3:5")
end

testEachKindOfAttackHasItsOwnTurns()

local function testPiecesOfOneComboGoToTheSameStack()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(4), 4)
  local stack = match.stacks[1]
  sendCombo(stack, 5)
  sendCombo(stack, 6)
  runFrames(match, 200)
  sendCombo(stack, 4)
  runFrames(match, 200)
  assertLandings(match, "1>2:5 1>2:6 1>3:4")
end

testPiecesOfOneComboGoToTheSameStack()

local function testAChainKeepsItsTargetWhileItGrows()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(4), 4)
  local stack = match.stacks[1]
  stack.outgoingGarbage:addChainLink(stack.stopWatch, 1, 1)
  runFrames(match, 100)
  stack.outgoingGarbage:addChainLink(stack.stopWatch, 1, 1)
  runFrames(match, 100)
  stack.outgoingGarbage:finalizeCurrentChain(stack.stopWatch)
  runFrames(match, 200)
  assertLandings(match, "1>2:6")
  local garbageRouter = assert(match.garbageRouter)
  assert(garbageRouter.landingsByTarget[2][1].garbage.height == 2, "the chain didn't arrive whole")
end

testAChainKeepsItsTargetWhileItGrows()

local function testTelegraphedAttacksMoveOnTogetherWhenTheirTargetGoesOut()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(4), 4)
  local stack = match.stacks[1]
  sendCombo(stack, 5)
  sendCombo(stack, 6)
  runFrames(match, 20)
  match.stacks[2]:setGameOver()
  runFrames(match, 200)
  sendCombo(stack, 4)
  runFrames(match, 200)
  assertLandings(match, "1>3:5 1>3:6 1>4:4")
end

testTelegraphedAttacksMoveOnTogetherWhenTheirTargetGoesOut()

local function testFallingGarbageIsGoneWhenItsTargetGoesOut()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(4), 4)
  sendCombo(match.stacks[1], 5)
  runFrames(match, 120)
  assertLandings(match, "1>2:5")
  match.stacks[2]:setGameOver()
  runFrames(match, 200)
  assertLandings(match, "1>2:5")
  assert(#match.stacks[2].incomingGarbage.history == 0, "garbage landed on a stack that is out")
end

testFallingGarbageIsGoneWhenItsTargetGoesOut()

local function testGarbageOfOneFrameLandsInSeatOrder()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(3), 3)
  sendCombo(match.stacks[2], 3)
  runFrames(match, 200)
  sendCombo(match.stacks[3], 5)
  sendCombo(match.stacks[2], 4)
  sendCombo(match.stacks[2], 6)
  runFrames(match, 200)
  assertLandings(match, "2>1:4 2>1:6 3>1:5 2>3:3")
end

testGarbageOfOneFrameLandsInSeatOrder()

-- A stack with 72 pieces of an attack engine waiting gets the next ones once it has room, and the engine stops attacking until then.
local function testAFullStackGetsAttackEngineGarbageOnceItHasRoom()
  local match = Match(GeneratorSource(1, true), GameModes.getPreset("ONE_PLAYER_TRAINING").matchRules)
  match:setCountdown(false)
  local levelData = deepcpy(LevelPresets.getModern(1))
  levelData.maxHealth = 100000
  local stack = match:createStackWithSettings(levelData, false, "controller")
  stack:setMaxRunsPerFrame(1)
  stack:receiveConfirmedInput(string.rep("A", 10000))
  local attackPatterns = {}
  for i = 1, 5 do
    attackPatterns[i] = {width = 2 + i % 3, height = 2, startTime = i}
  end
  local simulatedStack = match:createSimulatedStackWithSettings({delayBeforeStart = 0, delayBeforeRepeat = 1, attackPatterns = attackPatterns})
  match:addTarget(simulatedStack, stack)
  match:start()
  stack.shouldDropGarbage = function() return false end

  runFrames(match, 600)
  local waiting = stack.incomingGarbage.stagedGarbage
  local sentCount = #simulatedStack.outgoingGarbage.history
  assert(#waiting >= 72 and #waiting < 80, #waiting .. " pieces are waiting")
  runFrames(match, 100)
  assert(#simulatedStack.outgoingGarbage.history == sentCount, "the engine went on attacking a full stack")

  while #waiting > 71 do
    stack.incomingGarbage:pop()
  end
  runFrames(match, 1)
  assert(#waiting > 71, "a stack with room got no garbage")

  while #waiting > 0 do
    stack.incomingGarbage:pop()
  end
  runFrames(match, 100)
  assert(#simulatedStack.outgoingGarbage.history > sentCount, "the engine didn't go on attacking")
end

testAFullStackGetsAttackEngineGarbageOnceItHasRoom()

local function testNoStackWaitsForAnother()
  local match = createIdleMatch(TeamMatchTestingUtils.createTeamsOfOne(3), 3)
  runFrames(match, 10)
  match.stacks[3].confirmedInput = {}
  runFrames(match, 600)
  assert(match.stacks[1].clock == 610, "the stack ahead is on frame " .. match.stacks[1].clock)
  assert(not match:hasEnded(), "a stack that is behind ended the match")
end

testNoStackWaitsForAnother()

---@param stack BaseStack
---@return table
local function captureState(stack)
  local copy = {}
  stack:saveIntoRollbackCopy(copy)
  return {
    stackData = copy.stackData,
    panelSourceData = copy.panelSourceData,
    stagedOutgoing = copy.outgoingGarbageData.stagedGarbage,
    stagedIncoming = copy.incomingGarbageData.stagedGarbage
  }
end

---@param replay ReplayV3
---@return Match
local function startReplay(replay)
  local match = Match.createFromReplay(replay)
  match:start()
  for _, stack in ipairs(match.stacks) do
    stack:setMaxRunsPerFrame(1)
  end
  return match
end

-- Two players who take turns play the same match as two players who attack each other.
---@param fileName string
local function testTwoPlayersPlayAsInVersus(fileName)
  local versusMatch = startReplay(TeamMatchTestingUtils.loadReplay(fileName))
  local turnsReplay = TeamMatchTestingUtils.loadReplay(fileName)
  turnsReplay.rules.teams = {{1}, {2}}
  turnsReplay.rules.matchEndConditions = {[MatchRules.MatchEndConditions.TEAMS_ACTIVE] = 1}
  turnsReplay.garbageFlows = {}
  local turnsMatch = startReplay(turnsReplay)

  while not versusMatch:hasEnded() do
    assert(not turnsMatch:hasEnded(), "the match with turns ended first")
    versusMatch:run()
    turnsMatch:run()
    local isTimeToCompare = versusMatch.clock % 20 == 0 or versusMatch:hasEnded()
    if isTimeToCompare then
      for i, stack in ipairs(versusMatch.stacks) do
        assert(tableUtils.deep_content_equal(captureState(stack), captureState(turnsMatch.stacks[i])),
          "stack " .. i .. " of " .. fileName .. " differs by frame " .. stack.clock)
      end
    end
  end
  assert(turnsMatch:hasEnded() and turnsMatch.gameOverClock == versusMatch.gameOverClock, "the matches ended on different frames")
end

for _, fileName in ipairs(TeamMatchTestingUtils.VERSUS_REPLAYS) do
  testTwoPlayersPlayAsInVersus(fileName)
end

---@param match Match
---@return string
local function describeResult(match)
  local parts = {describeLandings(match)}
  for i, stack in ipairs(match.stacks) do
    parts[#parts + 1] = string.format("stack %d ran %d frames, out on %d, scored %d", i, stack.clock, stack.game_over_clock, stack.score)
  end
  return table.concat(parts, "\n")
end

-- Stacks whose inputs arrive late are rolled back until the match is the one everybody would see without any delay.
-- Two of the players give up.
---@param seed integer
---@param frameCount integer
---@param maxDelay integer
local function testLateInputsEndInTheSameMatch(seed, frameCount, maxDelay)
  local expectedMatch, inputs = TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  for i, stack in ipairs(expectedMatch.stacks) do
    inputs[i] = inputs[i]:sub(1, frameCount)
    inputs[i] = inputs[i] .. string.rep("A", frameCount - #inputs[i])
    if i == seed or i == seed + 3 then
      inputs[i] = inputs[i]:sub(1, 400 * i) .. KeyDataEncoding.giveUp .. inputs[i]:sub(400 * i + 2)
    end
    stack:receiveConfirmedInput(inputs[i])
  end
  runFrames(expectedMatch, frameCount)

  local rng = love.math.newRandomGenerator(seed)
  local match = TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  local delays = {}
  local received = {}
  for i, stack in ipairs(match.stacks) do
    stack:setMaxRunsPerFrame(3)
    delays[i] = rng:random(0, maxDelay)
    received[i] = 0
  end
  for frame = 1, frameCount + maxDelay do
    for i, stack in ipairs(match.stacks) do
      local arrived = math.min(frame - delays[i], frameCount)
      local isBundleDue = (frame + i) % 4 == 0 or arrived == frameCount
      if isBundleDue and arrived > received[i] then
        stack:receiveConfirmedInput(inputs[i]:sub(received[i] + 1, arrived))
        received[i] = arrived
      end
    end
    match:run()
    for i, stack in ipairs(match.stacks) do
      assert(stack:game_ended() or not stack:behindRollback(), "stack " .. i .. " is still behind its rollback on frame " .. frame)
    end
  end
  runFrames(match, frameCount)

  local rollbackCount = 0
  for _, stack in ipairs(match.stacks) do
    rollbackCount = rollbackCount + stack.rollbackCount
  end
  assert(rollbackCount > 0, "no stack was rolled back, so this doesn't test anything")
  local expected = describeResult(expectedMatch)
  local actual = describeResult(match)
  assert(actual == expected, "seed " .. seed .. " expected\n" .. expected .. "\ngot\n" .. actual)
  for i, stack in ipairs(match.stacks) do
    assert(tableUtils.deep_content_equal(captureState(stack), captureState(expectedMatch.stacks[i])), "stack " .. i .. " ended up different")
  end
end

testLateInputsEndInTheSameMatch(1, 2000, 200)
testLateInputsEndInTheSameMatch(2, 2000, 700)

-- However far the debug rollback goes back, also past a stack going out, every stack gets back to the state it was in.
-- Match:debugCheckDivergence errors for one that doesn't.
local function testDebugRollbacksEndInTheSameState()
  local match, inputs = TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  for i, stack in ipairs(match.stacks) do
    stack:receiveConfirmedInput(inputs[i])
  end
  match:setAlwaysSaveRollbacks(true)
  match.stacks[1].confirmedInput[400] = KeyDataEncoding.giveUp
  for _, depth in ipairs({1, 5, 30, 59, 61, 120, 180}) do
    runFrames(match, 220)
    local clocks = tableUtils.map(match.stacks, function(stack) return stack.clock end)
    local clockGoal = match.clock - depth
    match:debugRollbackAndCaptureState(clockGoal)
    for i, stack in ipairs(match.stacks) do
      local hasRolledBack = match.savedStackCopies[i] ~= nil
      assert(hasRolledBack == (clocks[i] > clockGoal), "stack " .. i .. " was not treated right going back " .. depth .. " frames")
    end
    runFrames(match, 5)
    assert(next(match.savedStackCopies) == nil, "a stack didn't get back to where it was going back " .. depth .. " frames")
  end
  assert(match.stacks[1]:game_ended(), "the first stack didn't go out, so this doesn't test going on without it")
end

testDebugRollbacksEndInTheSameState()

-- The debug setting that keeps the second stack behind ends in the match as it is without it.
local function testVsFramesBehindEndsInTheSameMatch()
  local expectedMatch, inputs = TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  local match = TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  for i = 1, #inputs do
    expectedMatch.stacks[i]:receiveConfirmedInput(inputs[i]:sub(1, 1500))
    match.stacks[i]:receiveConfirmedInput(inputs[i]:sub(1, 1500))
  end
  runFrames(expectedMatch, 1500)
  match.debug.vsFramesBehind = 120
  runFrames(match, 1380)
  assert(match.stacks[2].clock == 1260, "the second stack is on frame " .. match.stacks[2].clock)
  match.debug.vsFramesBehind = 0
  runFrames(match, 500)
  assertEqual(describeResult(match), describeResult(expectedMatch))
end

testVsFramesBehindEndsInTheSameMatch()

local function testAReplayPlaysBackTheSameMatch()
  local versusReplay = TeamMatchTestingUtils.loadReplay(TeamMatchTestingUtils.VERSUS_REPLAYS[1])
  versusReplay.rules = TeamMatchTestingUtils.createTeamRules(TeamMatchTestingUtils.createTeamsOfOne(4))
  versusReplay.rules.doCountdown = true
  versusReplay.garbageFlows = {}
  versusReplay.stacks[3] = versusReplay.stacks[1]
  versusReplay.stacks[4] = versusReplay.stacks[2]
  local match = startReplay(versusReplay)
  runFrames(match, 2000)
  assert(describeLandings(match) ~= "", "nobody attacked, so this doesn't test anything")

  local replay = ReplayV3.createFromTable(json.decode(json.encode(match:createNewReplay())), true)
  local replayedMatch = startReplay(replay)
  runFrames(replayedMatch, 2000)
  assert(describeResult(replayedMatch) == describeResult(match), "the replay played back a different match")
end

testAReplayPlaysBackTheSameMatch()

-- Rewinding, as the replay player does, and playing on ends in the same match.
local function testRewindingPlaysTheSameMatchAgain()
  local match, inputs = TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  match:setAlwaysSaveRollbacks(true)
  for i, stack in ipairs(match.stacks) do
    stack:receiveConfirmedInput(inputs[i])
  end
  runFrames(match, 1500)
  local expected = describeResult(match)
  for _ = 1, 3 do
    match:rewindToFrame(match.clock - 70)
  end
  assert(match.clock == 1290, "the match rewound to " .. match.clock)
  runFrames(match, 210)
  assert(describeResult(match) == expected, "the match played on differently after rewinding")
end

testRewindingPlaysTheSameMatchAgain()
