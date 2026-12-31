local GameModes = require("common.data.GameModes")
local LevelData = require("common.data.LevelData")
local LevelPresets = require("common.data.LevelPresets")
local Stack = require("common.engine.Stack")
local StackReplayTestingUtils = require("common.tests.engine.StackReplayTestingUtils")
require("common.engine.checkMatches")

---@param garbageSent GarbageSent?
---@return Stack
local function createStack(garbageSent)
  local levelData = LevelPresets.getModern(5)
  levelData.garbageSent = garbageSent
  local _, stack = StackReplayTestingUtils.createSinglePlayerMatch(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS), nil, nil, levelData)
  return stack
end

---@param stack Stack
---@param comboSize integer
---@param metalCount integer
---@param chainCounter integer? the size of the chain with this link, nil if the match is not a chain link
local function sendAttack(stack, comboSize, metalCount, chainCounter)
  stack.chain_counter = chainCounter or 0
  stack.stopWatch = stack.stopWatch + 1
  stack:pushGarbage({row = 1, column = 1}, chainCounter ~= nil, comboSize, metalCount)
end

---@param stack Stack
---@param expected string every block sent, oldest first, as width x height and an m for metal
local function assertSent(stack, expected)
  local blocks = {}
  for i, garbage in ipairs(stack.outgoingGarbage.history) do
    blocks[i] = garbage.width .. "x" .. garbage.height
    if garbage.isMetal then
      blocks[i] = blocks[i] .. "m"
    end
  end
  local sent = table.concat(blocks, " ")
  assert(sent == expected, "sent " .. sent .. " instead of " .. expected)
end

local function testUsualGarbage()
  for _, garbageSent in ipairs({false, LevelData.createDefaultGarbageSent()}) do
    local stack = createStack(garbageSent or nil)
    sendAttack(stack, 8, 0)
    sendAttack(stack, 72, 0)
    sendAttack(stack, 4, 5)
    sendAttack(stack, 3, 0, 2)
    sendAttack(stack, 3, 0, 3)
    assertSent(stack, "3x1 4x1 6x1 6x1 6x1 6x1 6x1 6x1 6x1 6x1 6x1m 6x1m 6x1m 3x1 6x2")
  end
end

testUsualGarbage()

local function testEveryAttackSendsWhatItsSizeSays()
  local stack = createStack({combo = {{}, {6, 6}}, chain = {2, 3}, metal = {0, 4}})
  sendAttack(stack, 4, 0)
  assertSent(stack, "")
  sendAttack(stack, 5, 0)
  sendAttack(stack, 9, 0)
  assertSent(stack, "6x1 6x1 6x1 6x1")
  sendAttack(stack, 3, 3)
  assertSent(stack, "6x1 6x1 6x1 6x1")
  sendAttack(stack, 3, 0, 2)
  assertSent(stack, "6x1 6x1 6x1 6x1 6x2")
  sendAttack(stack, 3, 0, 3)
  sendAttack(stack, 3, 0, 4)
  assertSent(stack, "6x1 6x1 6x1 6x1 6x8")
  sendAttack(stack, 3, 6)
  assertSent(stack, "6x1 6x1 6x1 6x1 6x8 6x1m 6x1m 6x1m 6x1m")
end

testEveryAttackSendsWhatItsSizeSays()

local function testAChainLinkCanAddNoRows()
  local stack = createStack({combo = {{3}}, chain = {0, 2, 0, 1}, metal = {1}})
  sendAttack(stack, 3, 0, 2)
  assertSent(stack, "")
  sendAttack(stack, 3, 0, 3)
  assertSent(stack, "6x2")
  local chainGarbage = assert(stack.outgoingGarbage.currentChain)
  local frameOfFirstRows = stack.stopWatch
  sendAttack(stack, 4, 0, 4)
  assertSent(stack, "6x2 3x1")
  assert(chainGarbage.frameEarned == frameOfFirstRows and #chainGarbage.linkTimes == 2)
  sendAttack(stack, 3, 0, 5)
  assertSent(stack, "6x3 3x1")
  assert(chainGarbage.links[stack.stopWatch] and not chainGarbage.links[stack.stopWatch - 1])
end

testAChainLinkCanAddNoRows()

local function testAnEndedChainTellsItsSizeAndRows()
  for _, case in ipairs({{chain = {1}, rows = 2}, {chain = {1, 4}, rows = 5}, {chain = {0, 1}, rows = 1}, {chain = {0}, rows = 0}}) do
    local stack = createStack({combo = {{3}}, chain = case.chain, metal = {1}})
    local endedChains = {}
    stack:connectSignal("chainEnded", stack, function(_, chainSize, rowsSent)
      endedChains[#endedChains + 1] = {chainSize, rowsSent}
    end)
    sendAttack(stack, 3, 0, 2)
    sendAttack(stack, 3, 0, 3)
    stack:runPhysics()
    assert(#endedChains == 1 and endedChains[1][1] == 3)
    assert(endedChains[1][2] == case.rows, "sent " .. endedChains[1][2] .. " rows instead of " .. case.rows)
    assert(stack.outgoingGarbage.currentChain == nil and stack.tally.chains[3] == 1)
    assert((#stack.outgoingGarbage.history == 0) == (case.rows == 0))
  end
end

testAnEndedChainTellsItsSizeAndRows()

local function testGarbageLinesFollowTheSetting()
  local garbageSent = {combo = {{}, {2, 6}}, chain = {1}, metal = {0, 2}}
  assert(Stack.getEstimatedGarbageLinesForCombo(4, garbageSent) == 0)
  assert(Stack.getEstimatedGarbageLinesForCombo(10, garbageSent) == 1.5)
  assert(Stack.getMetalBlockCount(2, garbageSent) == 0 and Stack.getMetalBlockCount(3, garbageSent) == 0)
  assert(Stack.getMetalBlockCount(4, garbageSent) == 2)
  assert(Stack.getMetalBlockCount(2) == 0 and Stack.getMetalBlockCount(5) == 3)
end

testGarbageLinesFollowTheSetting()

local function testLevelDataKeepsTheGarbageSent()
  local levelData = LevelPresets.getModern(10)
  levelData.garbageSent = {combo = {{}, {3, 3}}, chain = {0, 2}, metal = {1}}
  local sentLevelData = setmetatable(json.decode(json.encode(levelData)), LevelData)
  assert(LevelData.validate(sentLevelData) and sentLevelData == levelData and sentLevelData ~= LevelPresets.getModern(10))
end

testLevelDataKeepsTheGarbageSent()

local function testInvalidGarbageSentIsRefused()
  local invalidChanges = {{combo = {{7}}}, {combo = {{0}}}, {combo = {3}}, {combo = {}}, {chain = {-1}}, {chain = {1.5}}, {chain = 1}, {metal = {0.5}}, {metal = {}}}
  for _, change in ipairs(invalidChanges) do
    local garbageSent = LevelData.createDefaultGarbageSent()
    for name, value in pairs(change) do
      garbageSent[name] = value
    end
    local levelData = LevelPresets.getModern(10)
    levelData.garbageSent = garbageSent
    assert(not LevelData.validate(levelData))
  end
end

testInvalidGarbageSentIsRefused()
