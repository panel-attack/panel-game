require("client.src.analytics")
local ChainComboTally = require("common.engine.ChainComboTally")
local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local LevelPresets = require("common.data.LevelPresets")
local Match = require("common.engine.Match")

local function theInstanceShowsTheStacksTally()
  local tally = ChainComboTally()
  local instance = AnalyticsInstance(false, tally)

  tally:addCombo(5)
  tally:addChain(3)

  assert(instance.data.used_combos[5] == 1)
  assert(instance.data.reached_chains[3] == 1)
end

local function registeringDoesNotCountASecondTime()
  local tally = ChainComboTally()
  local instance = AnalyticsInstance(false, tally)

  tally:addCombo(5)
  instance:register_destroyed_panels(5)
  tally:addChain(3)
  instance:register_chain(3)

  assert(instance.data.used_combos[5] == 1, "the stack already counted the combo")
  assert(instance.data.reached_chains[3] == 1, "the stack already counted the chain")
  assert(instance.data.destroyed_panels == 5)
  assert(instance.data.sent_garbage_lines == 3, "one line for the combo of five and two for the x3 chain")
end

local function theDataStillReadsTheTallyAfterARollback()
  local tally = ChainComboTally()
  local instance = AnalyticsInstance(false, tally)
  instance:saveForRollback(1, 1)
  tally:addCombo(5)
  instance:register_destroyed_panels(5)
  instance:saveForRollback(2, 1)

  instance:rollbackRewindToFrame(1, false)
  -- the stack refills its own tally on rollback
  ChainComboTally():copyTo(tally)

  assert(instance.data.destroyed_panels == 0)
  assert(instance.data.used_combos == tally.combos, "the display reads the stack's tally, not a copy of it")
  assert(instance.data.reached_chains == tally.chains)
end

local function theDataOfEveryFrameStillNeededIsKept()
  local instance = AnalyticsInstance(false, ChainComboTally())
  for frame = 1, 600 do
    instance:saveForRollback(frame, 5)
    instance:register_destroyed_panels(1)
  end
  instance:rollbackRewindToFrame(5, false)
  assert(instance.data.destroyed_panels == 4)
end

local function sendingShockGarbageCountsIt()
  local instance = AnalyticsInstance(false, ChainComboTally())

  instance:registerShock()

  assert(instance.data.shockGarbageCount == 1, "the game counts the shock garbage it sent")
  assert(instance.data.sent_garbage_lines == 1)
end

-- Attacks that send more garbage count as the lines they usually send: one for a combo of 5, two for four metal panels and two
-- for a chain of 3
local function garbageCountsWithoutABoost()
  local levelData = LevelPresets.getModern(10)
  levelData.garbageSent = {combo = {{6, 6, 6}}, chain = {3}, metal = {3}}
  levelData:setAttackMultiplier(3)
  local match = Match(GeneratorSource(1, false), GameModes.getPreset("ONE_PLAYER_ENDLESS").matchRules)
  local engineStack = match:createStackWithSettings(levelData, false, "controller")
  local player = Player.createLocalPlayerFromConfig()
  player.isLocal = false
  local analytic = player:createClientStack(engineStack, player:getStackSettings()).analytic

  local hadPopEffects = config.popfx
  config.popfx = false
  engineStack:emitSignal("matched", engineStack, {row = 1, column = 1}, false, 5, 4, 0)
  config.popfx = hadPopEffects
  assert(analytic.data.sent_garbage_lines == 3, analytic.data.sent_garbage_lines .. " lines instead of 3 for the combo and the metal")
  for chainCounter = 2, 3 do
    engineStack.chain_counter = chainCounter
    engineStack:pushGarbage({row = 1, column = 1}, true, 3, 0)
  end
  engineStack:runPhysics()
  assert(analytic.data.sent_garbage_lines == 5, analytic.data.sent_garbage_lines .. " lines instead of 5 with the chain")
end

theInstanceShowsTheStacksTally()
garbageCountsWithoutABoost()
registeringDoesNotCountASecondTime()
sendingShockGarbageCountsIt()
theDataStillReadsTheTallyAfterARollback()
theDataOfEveryFrameStillNeededIsKept()
