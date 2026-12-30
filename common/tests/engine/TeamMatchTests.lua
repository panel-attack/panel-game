local MatchRules = require("common.data.MatchRules")
local LevelPresets = require("common.data.LevelPresets")
local Match = require("common.engine.Match")
local GeneratorSource = require("common.engine.GeneratorSource")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")

local runFrames = TeamMatchTestingUtils.runFrames

---@param rules MatchRules
---@param stackCount integer
---@return Match match its stacks idle and never rise
local function createMatchWithStacks(rules, stackCount)
  local match = Match(GeneratorSource(1, true), rules)
  for _ = 1, stackCount do
    local stack = match:createStackWithSettings(LevelPresets.getModern(1), false, "controller")
    stack.behaviours.passiveRaise = false
    stack:setMaxRunsPerFrame(1)
    stack:receiveConfirmedInput(string.rep("A", 10000))
  end
  return match
end

---@param rules MatchRules
---@return Match
local function createStartedMatch(rules)
  local stackCount = 0
  for _, team in ipairs(rules.teams) do
    stackCount = stackCount + #team
  end
  local match = createMatchWithStacks(rules, stackCount)
  match:addVersusTargets()
  match:start()
  return match
end

---@param teams integer[][]
---@return Match
local function createTeamMatch(teams)
  return createStartedMatch(TeamMatchTestingUtils.createTeamRules(teams))
end

-- The match goes on while each team has a stack running, and the whole team that is left wins, with a stack that is out.
local function testTeamLosesWithItsLastStack()
  local match = createTeamMatch({{1, 2}, {3, 4}})
  local stacks = match.stacks

  runFrames(match, 5)
  stacks[1]:setGameOver()
  stacks[3]:setGameOver()
  runFrames(match, 5)
  assert(not match:hasEnded(), "the match ended with a stack of each team still running")

  stacks[2]:setGameOver()
  runFrames(match, 5)
  assert(match:hasEnded(), "the match went on after a whole team was out")

  local winners = match:getWinners()
  assert(#winners == 2 and winners[1] == stacks[3] and winners[2] == stacks[4], "the team still running didn't win")
end

testTeamLosesWithItsLastStack()

-- A match isn't decided until every stack still running passed the frame that decides it, as it may go out on it too.
local function testTheMatchWaitsForAStackThatIsBehind()
  local match = createTeamMatch({{1}, {2}, {3}})
  match:setAlwaysSaveRollbacks(true)
  local stacks = match.stacks

  runFrames(match, 5)
  stacks[1]:setGameOver()
  runFrames(match, 5)
  assert(match:rollbackToFrame(stacks[3], 8))
  stacks[2]:setGameOver()
  assert(not match:hasEnded(), "the match ended while the last stack was on frame " .. stacks[3].clock .. " of " .. stacks[2].clock)
  runFrames(match, 5)
  assert(match:hasEnded() and match:getWinners()[1] == stacks[3], "the last stack didn't win")
end

testTheMatchWaitsForAStackThatIsBehind()

-- With three teams the match goes on after the first is out, and is decided on the frame the second is.
local function testThreeTeamsPlayUntilOneIsLeft()
  local match = createTeamMatch({{1, 2}, {3}, {4, 5}})
  local stacks = match.stacks

  runFrames(match, 5)
  stacks[3]:setGameOver()
  runFrames(match, 5)
  assert(not match:hasEnded(), "the match ended with two teams still running")

  stacks[1]:setGameOver()
  runFrames(match, 5)
  assert(not match:hasEnded(), "the match ended with a stack of the second team still running")

  stacks[2]:setGameOver()
  runFrames(match, 5)
  assert(match:hasEnded(), "the match went on with one team left")
  assert(match.gameOverClock == stacks[2].game_over_clock,
    "the match was decided on frame " .. match.gameOverClock .. ", not on " .. stacks[2].game_over_clock)

  local winners = match:getWinners()
  assert(#winners == 2 and winners[1] == stacks[4] and winners[2] == stacks[5], "the last team didn't win")
  local winningTeam = match:getWinningTeam()
  assert(winningTeam and #winningTeam == 2 and winningTeam[1] == stacks[4], "the last team isn't the winning team")
end

testThreeTeamsPlayUntilOneIsLeft()

-- The last two of three teams going out on the same frame both win, and the team out before them doesn't.
local function testTheLastTeamsOutOnTheSameFrameTie()
  local match = createTeamMatch({{1}, {2}, {3}})
  local stacks = match.stacks

  runFrames(match, 5)
  stacks[1]:setGameOver()
  runFrames(match, 5)
  stacks[2]:setGameOver()
  stacks[3]:setGameOver()
  assert(match:hasEnded(), "the match went on with every team out")

  local winners = match:getWinners()
  assert(#winners == 2 and winners[1] == stacks[2] and winners[2] == stacks[3], "the last two teams didn't tie")
  assert(not match:getWinningTeam(), "a team won alone although two tied")
end

testTheLastTeamsOutOnTheSameFrameTie()

-- With a score rule the scores of a team add up, and a stack that went out doesn't keep a timed match from ending.
local function testATimedMatchIsWonByTheTeamWithTheHighestScore()
  local rules = TeamMatchTestingUtils.createTeamRules({{1, 2}, {3, 4}})
  rules.matchEndConditions = { [MatchRules.MatchEndConditions.TIME_LIMIT] = 20 }
  rules.matchWinRuleset = { { [MatchRules.MatchWinCriterias.SCORE] = MatchRules.orders.HIGHEST } }
  local match = createStartedMatch(rules)
  local stacks = match.stacks

  runFrames(match, 5)
  stacks[1]:setGameOver()
  runFrames(match, 30)
  assert(match:hasEnded(), "the match went on past its time limit")

  for i, score in ipairs({300, 300, 450, 50}) do
    stacks[i].score = score
  end
  local winners = match:getWinners()
  assert(#winners == 2 and winners[1] == stacks[1] and winners[2] == stacks[2], "the team with the higher total score didn't win")
end

testATimedMatchIsWonByTheTeamWithTheHighestScore()

-- A stack that ran ahead and went out, then was rolled back to before that, doesn't leave the match decided.
local function testAKnockoutTakenBackDoesNotDecideTheMatch()
  local rulesWithoutTeams = TeamMatchTestingUtils.createTeamRules(nil)
  rulesWithoutTeams.matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 1 }
  for _, rules in ipairs({TeamMatchTestingUtils.createTeamRules({{1}, {2}}), rulesWithoutTeams}) do
    local match = createMatchWithStacks(rules, 2)
    match:addVersusTargets()
    match:start()
    match:setAlwaysSaveRollbacks(true)
    runFrames(match, 10)
    match.stacks[1]:setGameOver()
    match:hasEnded()
    assert(match.gameOverClock == 10, "the match isn't decided by the stack that went out")

    assert(match:rollbackToFrame(match.stacks[1], 5))
    assert(not match:hasEnded() and match.gameOverClock == nil, "the match is still decided")
  end
end

testAKnockoutTakenBackDoesNotDecideTheMatch()

-- A replay rewound to after a stack went out leaves that stack out, and one rewound to before that has it running again.
local function testRewindingPastAStackThatIsOut()
  local match = createTeamMatch({{1}, {2}, {3}})
  match:setAlwaysSaveRollbacks(true)
  local stacks = match.stacks

  runFrames(match, 5)
  stacks[1]:setGameOver()
  runFrames(match, 10)

  match:rewindToFrame(10)
  assert(match.clock == 10, "the match rewound to " .. match.clock)
  assert(stacks[1].clock == 5 and stacks[1]:game_ended(), "the stack that is out didn't stay as it was")
  assert(stacks[2].clock == 10 and stacks[3].clock == 10, "the stacks still running didn't rewind")

  match:rewindToFrame(3)
  assert(match.clock == 3, "the match rewound to " .. match.clock)
  assert(not stacks[1]:game_ended(), "the stack is still out before the frame it went out on")
  runFrames(match, 1)
  for i, stack in ipairs(stacks) do
    assert(stack.clock == 4, "stack " .. i .. " played on to frame " .. stack.clock)
  end
end

testRewindingPastAStackThatIsOut()

local function testTeamsHaveToHoldEveryStackOnce()
  for _, teams in ipairs({{{1, 2}, {2, 3}}, {{1}, {3}}, {{1, 2, 3}}}) do
    local rules = TeamMatchTestingUtils.createTeamRules({{1}, {2}, {3}})
    rules.teams = teams
    local match = createMatchWithStacks(rules, 3)
    assert(not pcall(match.start, match), "a match started with teams " .. json.encode(teams))
  end
end

testTeamsHaveToHoldEveryStackOnce()

-- A source keeps each target once, and tells targets apart by identity, so stacks holding references back to
-- themselves, as the client's stacks do, can all be targets.
local function testTargetsAreKeptOnceByIdentity()
  local match = createTeamMatch({{1}, {2, 3}})
  local stacks = match.stacks
  for _, stack in ipairs(stacks) do
    ---@diagnostic disable-next-line: inject-field
    stack.selfReference = stack
  end

  match:addTarget(stacks[1], stacks[2])
  match:addTarget(stacks[1], stacks[3])

  assert(#match.garbageTargets[1] == 2, "the source has " .. #match.garbageTargets[1] .. " targets")
  assert(#match.garbageSources[stacks[2]] == 1, "the target has " .. #match.garbageSources[stacks[2]] .. " sources")
end

testTargetsAreKeptOnceByIdentity()
