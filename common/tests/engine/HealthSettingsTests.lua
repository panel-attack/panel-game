local GameModes = require("common.data.GameModes")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local LevelData = require("common.data.LevelData")
local LevelPresets = require("common.data.LevelPresets")
local Match = require("common.engine.Match")
local GeneratorSource = require("common.engine.GeneratorSource")
local StackReplayTestingUtils = require("common.tests.engine.StackReplayTestingUtils")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")

local runFrames = TeamMatchTestingUtils.runFrames

---@type GarbageDamage
local ONE_HEALTH_PER_BLOCK = {combo = {1}, chain = {1}, metal = 1}

---@param maxHealth integer
---@param healthLastsWholeMatch true?
---@param garbageDamage GarbageDamage?
---@return LevelData
local function createLevelData(maxHealth, healthLastsWholeMatch, garbageDamage)
  local levelData = LevelPresets.getModern(5):setMaxHealth(maxHealth)
  levelData.healthLastsWholeMatch = healthLastsWholeMatch
  levelData.garbageDamage = garbageDamage
  return levelData
end

---@param levelData LevelData of the first stack, the second one always has the usual health
---@return Match match
---@return Stack firstStack
local function createMatch(levelData)
  local rules = deepcpy(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS).matchRules)
  rules.doCountdown = false
  local match = Match(GeneratorSource(1, true), rules)
  local firstStack = match:createStackWithSettings(levelData, false, "controller")
  match:createStackWithSettings(LevelPresets.getModern(5), false, "controller")
  for _, stack in ipairs(match.stacks) do
    stack.behaviours.passiveRaise = false
    stack:setMaxRunsPerFrame(1)
    stack:receiveConfirmedInput(string.rep("A", 1000))
  end
  match:addVersusTargets()
  match:start()
  match:setAlwaysSaveRollbacks(true)
  return match, firstStack
end

---@param match Match
---@param sizes integer[][] the width and height of each block
---@param isMetal boolean?
local function sendGarbage(match, sizes, isMetal)
  local sender = match.stacks[2]
  for _, size in ipairs(sizes) do
    sender.outgoingGarbage:push({
      width = size[1],
      height = size[2],
      isMetal = isMetal == true,
      isChain = size[2] > 1,
      finalized = true,
      frameEarned = sender.stopWatch,
      rowEarned = 1,
      colEarned = 1
    })
  end
end

---@param match Match
---@param stack Stack
local function runUntilGarbageArrives(match, stack)
  while #stack.incomingGarbage.history == 0 do
    match:run()
  end
end

local function testEveryBlockTakesOneHealthWhateverItsSize()
  local match, stack = createMatch(createLevelData(20, true, ONE_HEALTH_PER_BLOCK))
  sendGarbage(match, {{6, 12}})
  runFrames(match, 300)
  assert(stack.health == 19, "a tall chain took " .. 20 - stack.health)
  sendGarbage(match, {{3, 1}, {4, 1}})
  runFrames(match, 200)
  assert(stack.health == 17, "two blocks took " .. 19 - stack.health)
end

testEveryBlockTakesOneHealthWhateverItsSize()

---@param size integer[] the width and height of the block
---@param isMetal boolean
---@param expectedDamage integer
local function assertBlockTakesHealth(size, isMetal, expectedDamage)
  local levelData = createLevelData(50, true, {combo = {0, 0, 2, 3}, chain = {4, 6}, metal = 9})
  local match, stack = createMatch(levelData)
  sendGarbage(match, {size}, isMetal)
  runFrames(match, 300)
  assert(50 - stack.health == expectedDamage, size[1] .. "x" .. size[2] .. " took " .. 50 - stack.health .. " instead of " .. expectedDamage)
end

local function testEachSizeTakesItsOwnHealth()
  assertBlockTakesHealth({3, 1}, false, 2)
  assertBlockTakesHealth({4, 1}, false, 3)
  assertBlockTakesHealth({6, 1}, false, 3)
  assertBlockTakesHealth({6, 2}, false, 6)
  assertBlockTakesHealth({6, 5}, false, 6)
  assertBlockTakesHealth({6, 1}, true, 9)
end

testEachSizeTakesItsOwnHealth()

local function testHealthThatLastsTheWholeMatchDoesNotComeBack()
  local match, stack = createMatch(createLevelData(20, true))
  stack.health = 5
  runFrames(match, 100)
  assert(stack.health == 5, "health went from 5 to " .. stack.health)
end

testHealthThatLastsTheWholeMatchDoesNotComeBack()

local function testGarbageTakesNoHealthFromHealthThatOnlyLastsTheWholeMatch()
  local match, stack = createMatch(createLevelData(20, true))
  sendGarbage(match, {{3, 1}, {4, 1}})
  runUntilGarbageArrives(match, stack)
  assert(stack.health == 20, "garbage took " .. 20 - stack.health)
end

testGarbageTakesNoHealthFromHealthThatOnlyLastsTheWholeMatch()

local function testHealthTakenByGarbageComesBack()
  local match, stack = createMatch(createLevelData(20, nil, ONE_HEALTH_PER_BLOCK))
  sendGarbage(match, {{3, 1}, {4, 1}})
  while stack.health == 20 and stack.clock < 300 do
    match:run()
  end
  stack.health = 5
  runFrames(match, 200)
  assert(stack.health == 20, "health only came back to " .. stack.health)
end

testHealthTakenByGarbageComesBack()

---@param levelData LevelData with 2 health
local function assertGarbageTakingTheLastHealthPutsTheStackOut(levelData)
  local match, stack = createMatch(levelData)
  sendGarbage(match, {{3, 1}, {4, 1}, {5, 1}})
  runUntilGarbageArrives(match, stack)
  assert(stack.health == 0, "health went to " .. stack.health)
  assert(stack.game_over_clock == stack.clock - 1, "the stack isn't out on the frame the garbage arrived")
end

local function testTheStackIsOutOnTheFrameGarbageTakesItsLastHealth()
  assertGarbageTakingTheLastHealthPutsTheStackOut(createLevelData(2, true, ONE_HEALTH_PER_BLOCK))
  assertGarbageTakingTheLastHealthPutsTheStackOut(createLevelData(2, nil, ONE_HEALTH_PER_BLOCK))
end

testTheStackIsOutOnTheFrameGarbageTakesItsLastHealth()

---@param input string of the topped out stack
local function assertToppedOutStackGoesOutWithoutHealth(input)
  local match, stack = StackReplayTestingUtils.createEndlessMatch(nil, nil, 5)
  stack.levelData.garbageDamage = ONE_HEALTH_PER_BLOCK
  while not stack:isToppedOut() do
    stack:receiveConfirmedInput(KeyDataEncoding.raise)
    match:run()
  end
  stack:receiveConfirmedInput(input)
  stack.health = 1
  stack:receiveGarbage({{width = 3, height = 1, isMetal = false, isChain = false, frameEarned = stack.stopWatch}})
  match:run()
  assert(stack:game_ended() and stack.health == 0, "the stack went out with " .. stack.health .. " health")
end

-- Garbage takes the last health on a frame that being topped out takes one too
local function testHealthStaysAtZero()
  assertToppedOutStackGoesOutWithoutHealth(KeyDataEncoding.raise)
  assertToppedOutStackGoesOutWithoutHealth(KeyDataEncoding.idle)
end

testHealthStaysAtZero()

---@param levelData LevelData
---@return boolean
local function isOutWithoutHealthDuringShakeTime(levelData)
  local match, stack = createMatch(levelData)
  runFrames(match, 10)
  stack.shake_time = 50
  stack.health = 0
  match:run()
  return stack:game_ended()
end

local function testShakeTimeOnlyFailsToProtectWhenGarbageTakesHealth()
  assert(isOutWithoutHealthDuringShakeTime(createLevelData(20, nil, ONE_HEALTH_PER_BLOCK)))
  assert(not isOutWithoutHealthDuringShakeTime(createLevelData(20, true)))
  assert(not isOutWithoutHealthDuringShakeTime(createLevelData(20)))
end

testShakeTimeOnlyFailsToProtectWhenGarbageTakesHealth()

local function testARollbackGivesTheHealthBack()
  local match, stack = createMatch(createLevelData(20, true, ONE_HEALTH_PER_BLOCK))
  sendGarbage(match, {{4, 1}})
  while stack.health == 20 do
    match:run()
  end
  assert(match:rollbackToFrame(stack, stack.clock - 1))
  assert(stack.health == 20, "health is still " .. stack.health .. " before the garbage arrived")
end

testARollbackGivesTheHealthBack()

local function testUsualHealthIsNotTakenByGarbageAndComesBack()
  local match, stack = createMatch(createLevelData(20))
  sendGarbage(match, {{3, 1}, {4, 1}})
  runUntilGarbageArrives(match, stack)
  assert(stack.health == 20, "garbage took " .. 20 - stack.health)

  stack.health = 5
  runFrames(match, 200)
  assert(stack.health == 20, "health only came back to " .. stack.health)
end

testUsualHealthIsNotTakenByGarbageAndComesBack()

---@param settingName "healthLastsWholeMatch" | "garbageDamage"
---@param value true | GarbageDamage
local function assertLevelDataKeepsSetting(settingName, value)
  local levelData = LevelPresets.getModern(10)
  levelData[settingName] = value
  local sentLevelData = setmetatable(json.decode(json.encode(levelData)), LevelData)
  assert(LevelData.validate(sentLevelData) and sentLevelData[settingName], settingName .. " got lost")
  assert(sentLevelData == levelData and sentLevelData ~= LevelPresets.getModern(10), settingName .. " isn't compared")
  sentLevelData[settingName] = "yes"
  assert(not LevelData.validate(sentLevelData), settingName .. " takes anything")
end

local function testLevelDataKeepsTheHealthSettings()
  assertLevelDataKeepsSetting("healthLastsWholeMatch", true)
  assertLevelDataKeepsSetting("garbageDamage", ONE_HEALTH_PER_BLOCK)
end

testLevelDataKeepsTheHealthSettings()

local function testInvalidGarbageDamageIsRefused()
  for _, garbageDamage in ipairs({
    {combo = {1}, chain = {1}},
    {combo = {}, chain = {1}, metal = 1},
    {combo = {1}, chain = {1, -1}, metal = 1},
    {combo = {1}, chain = {1}, metal = 0.5},
    {combo = {1}, chain = 1, metal = 1},
  }) do
    assert(not LevelData.validate(createLevelData(20, nil, garbageDamage)))
  end
end

testInvalidGarbageDamageIsRefused()
