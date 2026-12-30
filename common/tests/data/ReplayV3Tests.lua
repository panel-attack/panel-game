local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local ReplayV3 = require("common.data.ReplayV3")

local INTERACTIONS = GameModes.StackInteractions

---@param stackInteraction StackInteractions
---@param stackCount integer
---@param teams integer[][]?
---@return string flows like "1>2,3 2>1"
local function describeGarbageFlows(stackInteraction, stackCount, teams)
  local descriptions = {}
  for i, flow in ipairs(ReplayV3.createGarbageFlows(stackInteraction, stackCount, teams)) do
    descriptions[i] = flow.source .. ">" .. table.concat(flow.recipients, ",")
  end
  return table.concat(descriptions, " ")
end

local function testGarbageGoesToEveryoneButTeammates()
  assert(describeGarbageFlows(INTERACTIONS.VERSUS, 2) == "1>2 2>1")
  assert(describeGarbageFlows(INTERACTIONS.VERSUS, 3) == "1>2,3 2>1,3 3>1,2")
  assert(describeGarbageFlows(INTERACTIONS.VERSUS, 4, {{1, 3}, {2, 4}}) == "1>2,4 2>1,3 3>2,4 4>1,3")
end

local function testGarbageOfVsSelfGoesBackToItsStack()
  assert(describeGarbageFlows(INTERACTIONS.SELF, 1) == "1>1")
end

local function testPlayersWhoDoNotInteractSendNothing()
  assert(describeGarbageFlows(INTERACTIONS.NONE, 1) == "")
  assert(describeGarbageFlows(INTERACTIONS.ATTACK_ENGINE, 1) == "")
end

local function testMetadataNamesTheDifficultyOnlyForClassicLevelData()
  local modern = ReplayV3.createStackMetadata(1)
  ReplayV3.addPlayerToMetadata(modern, "Alice", 5, LevelPresets.getModern(3), 3)
  assert(modern.level == 3 and modern.difficulty == nil)

  local classic = ReplayV3.createStackMetadata(1)
  ReplayV3.addPlayerToMetadata(classic, "Alice", 5, LevelPresets.getClassic(3), 3)
  assert(classic.level == nil and classic.difficulty == 3)
end

testGarbageGoesToEveryoneButTeammates()
testGarbageOfVsSelfGoesBackToItsStack()
testPlayersWhoDoNotInteractSendNothing()
testMetadataNamesTheDifficultyOnlyForClassicLevelData()
