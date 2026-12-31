local GameModes = require("common.data.GameModes")
local LevelData = require("common.data.LevelData")
local LevelPresets = require("common.data.LevelPresets")
local StackReplayTestingUtils = require("common.tests.engine.StackReplayTestingUtils")
require("common.engine.checkMatches")

---@param framesBySize StopFramesBySize?
---@return Stack
local function createStack(framesBySize)
  local levelData = LevelPresets.getModern(5)
  levelData.stop.framesBySize = framesBySize
  local _, stack = StackReplayTestingUtils.createSinglePlayerMatch(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS), nil, nil, levelData)
  return stack
end

local function testEveryAttackHasItsOwnStopTimeInAndOutOfDanger()
  local stack = createStack({combo = {1, 2}, chain = {10, 20, 30}, dangerCombo = {100, 200}, dangerChain = {1000, 2000}})
  assert(stack:calculateStopTime(4, false, false) == 1)
  assert(stack:calculateStopTime(5, false, false) == 2)
  assert(stack:calculateStopTime(20, false, false) == 2, "bigger combos give as much as the last one listed")
  assert(stack:calculateStopTime(3, false, true, 2) == 10)
  assert(stack:calculateStopTime(6, false, true, 4) == 30, "a chain link that is also a combo gives the chain's stop time")
  assert(stack:calculateStopTime(4, true, false) == 100)
  assert(stack:calculateStopTime(9, true, false) == 200)
  assert(stack:calculateStopTime(3, true, true, 2) == 1000)
  assert(stack:calculateStopTime(3, true, true, 13) == 2000)
  assert(stack:calculateStopTime(3, true, false) == 0, "a plain match gives none")
end

testEveryAttackHasItsOwnStopTimeInAndOutOfDanger()

local function testAttacksWithoutAListFollowTheFormula()
  local formulaStack = createStack(nil)
  local stack = createStack({dangerChain = {0}})
  assert(stack:calculateStopTime(3, true, true, 5) == 0)
  assert(stack:calculateStopTime(3, false, true, 5) == formulaStack:calculateStopTime(3, false, true, 5))
  assert(stack:calculateStopTime(4, true, false) == formulaStack:calculateStopTime(4, true, false))
  assert(stack:calculateStopTime(4, false, false) == formulaStack:calculateStopTime(4, false, false))
end

testAttacksWithoutAListFollowTheFormula()

local function testAwardedStopTimeDependsOnBeingToppedOut()
  local stack = createStack({combo = {50}, dangerCombo = {70}})
  stack.wasToppedOut = false
  stack:awardStopTime(false, 4)
  assert(stack.stop_time == 50)
  stack.wasToppedOut = true
  stack:awardStopTime(false, 4)
  assert(stack.stop_time == 70)
end

testAwardedStopTimeDependsOnBeingToppedOut()

local function testLevelDataKeepsTheStopFrames()
  local levelData = LevelPresets.getModern(10)
  levelData.stop.framesBySize = {combo = {5}, dangerChain = {60, 90}}
  local sentLevelData = setmetatable(json.decode(json.encode(levelData)), LevelData)
  assert(LevelData.validate(sentLevelData) and sentLevelData == levelData and sentLevelData ~= LevelPresets.getModern(10))
end

testLevelDataKeepsTheStopFrames()

local function testInvalidStopFramesAreRefused()
  for _, frames in ipairs({{}, {-1}, {1.5}, {"1"}, 5}) do
    local levelData = LevelPresets.getModern(10)
    levelData.stop.framesBySize = {dangerCombo = frames}
    assert(not LevelData.validate(levelData))
  end
end

testInvalidStopFramesAreRefused()
