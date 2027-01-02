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

local function testAnEndedChainKeepsTheRowsItSent()
  for _, case in ipairs({{chain = {1}, rows = 2}, {chain = {1, 4}, rows = 5}, {chain = {0, 1}, rows = 1}, {chain = {0}, rows = 0}}) do
    local stack = createStack({combo = {{3}}, chain = case.chain, metal = {1}})
    local endedChainSizes = {}
    stack:connectSignal("chainEnded", stack, function(_, chainSize)
      endedChainSizes[#endedChainSizes + 1] = chainSize
    end)
    sendAttack(stack, 3, 0, 2)
    sendAttack(stack, 3, 0, 3)
    stack:runPhysics()
    assert(#endedChainSizes == 1 and endedChainSizes[1] == 3)
    local rowsSent = stack.outgoingGarbage:countLinesPushed()
    assert(rowsSent == case.rows, "sent " .. rowsSent .. " rows instead of " .. case.rows)
    assert(stack.outgoingGarbage.currentChain == nil and stack.tally.chains[3] == 1)
    assert((#stack.outgoingGarbage.history == 0) == (case.rows == 0))
  end
end

testAnEndedChainKeepsTheRowsItSent()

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
  levelData:setAttackMultiplier(1.1)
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

local function testInvalidExtraGarbageIsRefused()
  for _, extraGarbagePercent in ipairs({-10, 2.5, "10"}) do
    local levelData = LevelPresets.getModern(10)
    levelData.extraGarbagePercent = extraGarbagePercent
    assert(not LevelData.validate(levelData))
  end
end

testInvalidExtraGarbageIsRefused()

---@param attackMultiplier number
---@return Stack
local function createBoostedStack(attackMultiplier)
  local stack = createStack()
  stack.levelData:setAttackMultiplier(attackMultiplier)
  return stack
end

-- At 10% more, the ten lines of ten combos of 5 and then of ten chain links or metal blocks each add a row
local function testASmallBoostAddsARowOnceItSavedOneUp()
  local stack = createBoostedStack(1.1)
  for _ = 1, 9 do
    sendAttack(stack, 5, 0)
  end
  assertSent(stack, "4x1 4x1 4x1 4x1 4x1 4x1 4x1 4x1 4x1")
  sendAttack(stack, 5, 0)
  assertSent(stack, "4x1 4x1 4x1 4x1 4x1 4x1 4x1 4x1 4x1 4x1 6x1")

  stack = createBoostedStack(1.1)
  for chainCounter = 2, 10 do
    sendAttack(stack, 3, 0, chainCounter)
  end
  assertSent(stack, "6x9")
  sendAttack(stack, 3, 0, 11)
  assertSent(stack, "6x11")

  stack = createBoostedStack(1.1)
  sendAttack(stack, 3, 12)
  assertSent(stack, string.rep("6x1m ", 10) .. "6x1")
end

testASmallBoostAddsARowOnceItSavedOneUp()

local function testABoostLeavesTheBlocksOfEveryComboAsTheyAre()
  for comboSize = 4, 30 do
    local usualStack, boostedStack = createStack(), createBoostedStack(3)
    sendAttack(usualStack, comboSize, 0)
    sendAttack(boostedStack, comboSize, 0)
    local usualBlocks, boostedBlocks = usualStack.outgoingGarbage.history, boostedStack.outgoingGarbage.history
    for i, garbage in ipairs(usualBlocks) do
      assert(boostedBlocks[i].width == garbage.width, "a combo of " .. comboSize .. " sends other blocks with a boost")
    end
    local extraRowCount = #boostedBlocks - #usualBlocks
    assert(extraRowCount == 2 * usualStack.outgoingGarbage:countLinesPushed(), "a combo of " .. comboSize .. " adds " .. extraRowCount .. " rows")
  end
end

testABoostLeavesTheBlocksOfEveryComboAsTheyAre()

local function testEveryPercentageAddsUpExactly()
  for percent = 0, 200 do
    local stack = createBoostedStack(1 + percent / 100)
    for _ = 1, 100 do
      sendAttack(stack, 5, 0)
    end
    assert(stack.outgoingGarbage:countLinesPushed() == 100 + percent, percent .. "% more sent " .. stack.outgoingGarbage:countLinesPushed() .. " lines")
  end
end

testEveryPercentageAddsUpExactly()

local function testARollbackTakesBackWhatWasSavedUp()
  local stack = createBoostedStack(1.5)
  sendAttack(stack, 5, 0)
  local copy = {}
  stack:saveIntoRollbackCopy(copy)
  sendAttack(stack, 5, 0)
  assertSent(stack, "4x1 4x1 6x1")
  stack:restoreFromRollbackCopy(copy, stack.clock, true)
  sendAttack(stack, 4, 0)
  assertSent(stack, "4x1 3x1")
  sendAttack(stack, 4, 0)
  assertSent(stack, "4x1 3x1 3x1 6x1")
end

testARollbackTakesBackWhatWasSavedUp()

local function testSentGarbageIsCountedInLines()
  local stack = createStack()
  sendAttack(stack, 4, 0)
  assert(stack.outgoingGarbage:countLinesPushed() == 0.5)
  sendAttack(stack, 5, 0)
  sendAttack(stack, 3, 3)
  for chainCounter = 2, 4 do
    sendAttack(stack, 3, 0, chainCounter)
  end
  assert(stack.outgoingGarbage:countLinesPushed() == 0.5 + 1 + 1 + 3)
end

testSentGarbageIsCountedInLines()
