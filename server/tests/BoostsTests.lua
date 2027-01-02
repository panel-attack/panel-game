local BoostRule = require("common.data.BoostRule")
local Boosts = require("server.Boosts")
local MockPersistence = require("server.tests.MockPersistence")
local ServerTesting = require("server.tests.ServerTesting")

---@param framesSurvived integer
---@param garbageLinesSent integer
---@param shareOfHealthLeft number? none if nil
---@return NamedPlayerPerformance
local function perform(framesSurvived, garbageLinesSent, shareOfHealthLeft)
  return {name = "Bob", framesSurvived = framesSurvived, garbageLinesSent = garbageLinesSent, shareOfHealthLeft = shareOfHealthLeft or 0}
end

---@param boosts Boosts
---@param publicPlayerID PublicPlayerID
---@param healthMultiplier number
---@param attackMultiplier number
local function assertBoost(boosts, publicPlayerID, healthMultiplier, attackMultiplier)
  local boost = boosts:getBoost(publicPlayerID)
  local description = string.format("player %d has %.3f times the health and %.3f times the attacks", publicPlayerID, boost.healthMultiplier, boost.attackMultiplier)
  assert(math.abs(boost.healthMultiplier - healthMultiplier) < 0.001, description)
  assert(math.abs(boost.attackMultiplier - attackMultiplier) < 0.001, description)
end

local function testNobodyStartsWithABoost()
  assertBoost(Boosts(MockPersistence), 1, 1, 1)
end

local function testHealthFollowsHowLongPlayersSurvive()
  local boosts = Boosts(MockPersistence)
  boosts:adjustToMatch({[1] = perform(3000, 300), [2] = perform(6000, 600), [3] = perform(9000, 900)})
  assertBoost(boosts, 1, 1.4, 1)
  assertBoost(boosts, 2, 1, 1)
  assertBoost(boosts, 3, 1, 1)
end

local function testCloseMatchesChangeNothing()
  local boosts = Boosts(MockPersistence)
  boosts:adjustToMatch({[1] = perform(5000, 400), [2] = perform(6000, 600), [3] = perform(6000, 700, 0.1)})
  for _, publicPlayerID in ipairs({1, 2, 3}) do
    assertBoost(boosts, publicPlayerID, 1, 1)
  end
end

local function testAWinnerWithMuchHealthLeftSurvivedMuchLonger()
  local boosts = Boosts(MockPersistence)
  boosts:adjustToMatch({[1] = perform(6000, 600), [2] = perform(6000, 600, 0.3)})
  assertBoost(boosts, 2, 1, 1)
  boosts:adjustToMatch({[1] = perform(6000, 600), [2] = perform(6000, 600, 1)})
  assertBoost(boosts, 1, 1.4, 1)
  assertBoost(boosts, 2, 1, 1)
end

-- Each change leaves the player between where changes start, 1.25 or 0.75 times the average, and the average
local function testTheChangeGrowsWithTheDistanceFromTheAverage()
  for _, case in ipairs({{1.25, 1}, {1.27, 0.981}, {1.4, 0.874}, {1.6, 0.747}, {2, 1 / 1.4}, {0.75, 1}, {0.73, 1.037}, {0.6, 1.333}, {0.5, 1.4}}) do
    local timesAverage, expected = case[1], case[2]
    local change = BoostRule.getChange(600 * timesAverage, 600)
    assert(math.abs(change - expected) < 0.001, string.format("%.2f times the average changes by %.3f", timesAverage, change))
    local timesReached = timesAverage * change
    assert((timesReached - 1) * (timesAverage - 1) > 0, string.format("%.2f times the average lands beyond the average", timesAverage))
  end
end

local function testAttacksFollowWhatPlayersSendWhileTheyAreIn()
  local boosts = Boosts(MockPersistence)
  boosts:adjustToMatch({[1] = perform(6000, 200), [2] = perform(6000, 1000, 0.1), [3] = perform(5000, 500)})
  assertBoost(boosts, 1, 1, 1.4)
  assertBoost(boosts, 2, 1, 1)
  assertBoost(boosts, 3, 1, 1)

  boosts:adjustToMatch({[1] = perform(6000, 1000), [2] = perform(6000, 200, 0.1)})
  assertBoost(boosts, 1, 1, 1)
  assertBoost(boosts, 2, 1, 1.4)
end

local function testBoostsStayWithinTheirLimits()
  local boosts = Boosts(MockPersistence)
  for _ = 1, 50 do
    boosts:adjustToMatch({[1] = perform(1000, 0), [2] = perform(9000, 9000)})
  end
  assertBoost(boosts, 1, 10, 3)
  assertBoost(boosts, 2, 1, 1)
end

local function testABoostShrinksToNoneOnceItIsNotNeeded()
  local boosts = Boosts(MockPersistence)
  boosts:adjustToMatch({[1] = perform(1000, 0), [2] = perform(9000, 9000)})
  assertBoost(boosts, 1, 1.4, 1.4)
  boosts:adjustToMatch({[1] = perform(9000, 900), [2] = perform(4000, 100)})
  local boost = boosts:getBoost(1)
  assert(boost.healthMultiplier > 1 and boost.healthMultiplier < 1.4, "the health should shrink part of the way")
  for _ = 1, 3 do
    boosts:adjustToMatch({[1] = perform(9000, 9000), [2] = perform(1000, 0)})
  end
  assertBoost(boosts, 1, 1, 1)
end

local function testNobodyIsComparedWithNobody()
  local boosts = Boosts(MockPersistence)
  boosts:adjustToMatch({[1] = perform(1000, 0, 1)})
  boosts:adjustToMatch({})
  assertBoost(boosts, 1, 1, 1)
  boosts:adjustToMatch({[1] = perform(1000, 0), [2] = perform(1000, 0)})
  assertBoost(boosts, 1, 1, 1)
end

local function testBoostsAreSaved()
  local saved = {}
  local persistence = setmetatable({
    persistBoost = function(publicPlayerID, boost) saved[publicPlayerID] = {healthMultiplier = boost.healthMultiplier, attackMultiplier = boost.attackMultiplier} end,
    getBoost = function(publicPlayerID) return saved[publicPlayerID] end,
  }, {__index = MockPersistence})
  Boosts(persistence):adjustToMatch({[1] = perform(1000, 0), [2] = perform(9000, 9000)})
  assertBoost(Boosts(persistence), 1, 1.4, 1.4)
end

local function testChangesAreLoggedByName()
  local logged = ServerTesting.collectLogs(function()
    Boosts(MockPersistence):adjustToMatch({[1] = perform(1000, 0), [2] = perform(9000, 9000)})
  end)
  assert(ServerTesting.countMatching(logged, "Boost of Bob is now 1.40 times the health") == 1, "the change should be logged by name")
end

testNobodyStartsWithABoost()
testHealthFollowsHowLongPlayersSurvive()
testCloseMatchesChangeNothing()
testAWinnerWithMuchHealthLeftSurvivedMuchLonger()
testTheChangeGrowsWithTheDistanceFromTheAverage()
testAttacksFollowWhatPlayersSendWhileTheyAreIn()
testBoostsStayWithinTheirLimits()
testABoostShrinksToNoneOnceItIsNotNeeded()
testNobodyIsComparedWithNobody()
testBoostsAreSaved()
testChangesAreLoggedByName()
