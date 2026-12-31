local consts = require("common.engine.consts")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local LevelData = require("common.data.LevelData")
local LevelPresets = require("common.data.LevelPresets")
local StackReplayTestingUtils = require("common.tests.engine.StackReplayTestingUtils")

---@param level integer
---@return Match match
---@return Stack stack that holds raise and just topped out
local function createToppedOutMatch(level)
  local match, stack = StackReplayTestingUtils.createEndlessMatch(nil, nil, level)
  stack:receiveConfirmedInput(string.rep(KeyDataEncoding.raise, 3000))
  while not stack:isToppedOut() do
    match:run()
  end
  return match, stack
end

local function testRaisingWhileToppedOutTakesOneHealthPerFrame()
  local match, stack = createToppedOutMatch(5)
  local maxHealth = stack.levelData.maxHealth
  match:run()
  assert(stack.health == maxHealth - 1, "health is " .. stack.health .. " after a frame")
  for _ = 1, 10 do
    match:run()
  end
  assert(stack.health == maxHealth - 11 and not stack:game_ended(), "health is " .. stack.health .. " after 11 frames")

  while not stack:game_ended() do
    match:run()
  end
  assert(stack.health == 0, "the stack went out with " .. stack.health .. " health")
end

testRaisingWhileToppedOutTakesOneHealthPerFrame()

local function testRaisingWhileToppedOutKeepsTheStopTime()
  local match, stack = createToppedOutMatch(10)
  stack.stop_time = 30
  for _ = 1, 29 do
    match:run()
  end
  assert(stack.stop_time == 1, "stop time is " .. stack.stop_time)
  assert(stack.health == stack.levelData.maxHealth, "health is " .. stack.health .. " during the stop time")

  match:run()
  assert(stack:game_ended(), "without stop time the raise takes the last health")
end

testRaisingWhileToppedOutKeepsTheStopTime()

local function testRaisingWithRoomLeftEndsTheStopTime()
  local match, stack = StackReplayTestingUtils.createEndlessMatch(nil, nil, 5)
  stack.stop_time = 30
  while not stack.has_risen do
    stack:receiveConfirmedInput(KeyDataEncoding.raise)
    match:run()
  end
  assert(not stack:isToppedOut() and stack.stop_time == 0, "stop time is " .. stack.stop_time)
end

testRaisingWithRoomLeftEndsTheStopTime()

local function testLettingGoOfRaiseEndsIt()
  local match, stack = StackReplayTestingUtils.createEndlessMatch(nil, nil, 5)
  while not stack:isToppedOut() do
    stack:receiveConfirmedInput(KeyDataEncoding.raise)
    match:run()
  end
  stack:receiveConfirmedInput(KeyDataEncoding.raise .. KeyDataEncoding.idle)
  match:run()
  match:run()
  assert(not stack.manual_raise)
end

testLettingGoOfRaiseEndsIt()

local function testRaisingWithTheLastHealthPutsTheStackOut()
  local match, stack = createToppedOutMatch(10)
  match:run()
  assert(stack:game_ended())
end

testRaisingWithTheLastHealthPutsTheStackOut()

local function testTheSettingMakesRaisingWhileToppedOutDeadly()
  local match, stack = createToppedOutMatch(5)
  stack.levelData.raiseKillsWhenToppedOut = true
  match:run()
  assert(stack:game_ended() and stack.health == stack.levelData.maxHealth)
end

testTheSettingMakesRaisingWhileToppedOutDeadly()

local function testRaisingWhileToppedOutStaysDeadlyInOlderReplays()
  local match, stack = createToppedOutMatch(5)
  match:setEngineVersion(consts.ENGINE_VERSIONS.WIGGLE_PUNISH)
  match:run()
  assert(stack:game_ended())
end

testRaisingWhileToppedOutStaysDeadlyInOlderReplays()

local function testLevelDataKeepsTheSetting()
  local levelData = LevelPresets.getModern(10)
  levelData.raiseKillsWhenToppedOut = true
  local sentLevelData = setmetatable(json.decode(json.encode(levelData)), LevelData)
  assert(LevelData.validate(sentLevelData) and sentLevelData == levelData and sentLevelData ~= LevelPresets.getModern(10))
end

testLevelDataKeepsTheSetting()
