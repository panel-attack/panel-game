local StackReplayTestingUtils = require("common.tests.engine.StackReplayTestingUtils")
local InputCompression = require("common.data.InputCompression")
local ReplayV3 = require("common.data.ReplayV3")
local MatchRules = require("common.data.MatchRules")
local Puzzle = require("common.engine.Puzzle")
local json = require("common.lib.dkjson")
local consts = require("common.engine.consts")


local function endlessSaveTest()
  local match = StackReplayTestingUtils.createEndlessMatch(nil, nil, 10)
  local stack = match.stacks[1]
  assert(stack ~= nil)
  ---@cast stack Stack
  local puzzleString = Puzzle.toPuzzleString(stack.panels):sub(-36)
  assert(puzzleString == "350000540056256135534246123164452652")
  stack:receiveConfirmedInput(string.rep(stack:idleInput(), 909))
  local replay = match:createNewReplay()
  StackReplayTestingUtils:fullySimulateMatch(match)

  assert(match ~= nil)
  assert(match.timeLimit == nil)
  assert(match.panelSource.seed == 1)
  assert(stack.game_over_clock == 908)

  ReplayV3.finalizeReplay(match, replay)
  local replayJSON = json.encode(replay)

  assert(replay ~= nil)
  assert(replay.stacks[1].inputs == "A909")
  assert(replayJSON ~= nil)
  assert(type(replayJSON) == "string")
  StackReplayTestingUtils:cleanup(match)
end

endlessSaveTest()

-- json writes a sparse table whose highest key is over 10 as an object with string keys
local function goalSizesAboveTenSurviveASavedReplay()
  local rules = {
    stackWinConditions = {
      [MatchRules.StackWinConditions.CHAINS] = {[14] = 1},
      [MatchRules.StackWinConditions.COMBOS] = {[4] = 2, [11] = 1},
    },
  }
  local saved = json.encode(ReplayV3("test", rules, {sourceType = ReplayV3.panelSourceTypes.puzzle}))
  local loaded = ReplayV3.createFromTable(json.decode(saved), true)

  local chains = loaded.rules.stackWinConditions[MatchRules.StackWinConditions.CHAINS]
  local combos = loaded.rules.stackWinConditions[MatchRules.StackWinConditions.COMBOS]
  assert(chains[14] == 1, "a x14 chain goal is still asked for by size 14")
  assert(combos[4] == 2 and combos[11] == 1, "combo goals keep their sizes")
end

goalSizesAboveTenSurviveASavedReplay()

-- A replay saved in format 2 keeps the time its game started when it is upgraded
local function aVersion2ReplayKeepsItsStartTime()
  local contents = love.filesystem.read("common/tests/engine/replays/rollbackFromDeath.json")
  local data = json.decode(contents)
  assert(data.replayVersion == 2 and data.timestamp == 1729688249, "the fixture is a format 2 replay saved with its time")
  local replay = ReplayV3.createFromTable(data, true)
  assert(replay.metadata.timestamp == 1729688249, "the upgraded replay starts when the saved one did, not "
         .. tostring(replay.metadata.timestamp))
end

aVersion2ReplayKeepsItsStartTime()

-- A debug build refuses the same replays a player's build does, so developers see what players see
local function aDebugBuildRefusesTheReplaysAPlayersBuildRefuses()
  assert(DEBUG_ENABLED, "the tests run as a debug build")
  local function canBeViewed(engineVersion, secondStack)
    ---@type any
    local replay = {engineVersion = engineVersion, stacks = {{}, secondStack}}
    return ReplayV3.replayCanBeViewed(replay)
  end
  local sidewaysGarbage = {stackType = ReplayV3.stackTypes.SimulatedStack, attackSettings = {attackPatterns = {{height = 2, width = 3}}}}

  assert(not canBeViewed("999"), "a replay from a newer engine is refused")
  assert(not canBeViewed(consts.ENGINE_VERSIONS.TOUCH_COMPATIBLE), "a replay older than the oldest viewable engine is refused")
  assert(not canBeViewed(consts.ENGINE_VERSIONS.LEVELDATA, sidewaysGarbage),
         "a v048 replay with the garbage it matched wrongly is refused")
  assert(canBeViewed(consts.ENGINE_VERSION), "a replay of this engine can be watched")
end

aDebugBuildRefusesTheReplaysAPlayersBuildRefuses()

-- A replay saved in an older format keeps the stats it recorded for each player when it is upgraded
local function anOlderReplayKeepsItsPlayersStats()
  local folder = "common/tests/engine/replays/"
  local version2 = love.filesystem.read(folder .. "rollbackFromDeath.json")
  local legacy = love.filesystem.read(folder .. "v046-2023-02-26-02-44-49-Endaris-L10-vs-z26PingMeDiscord-L10-Casual-P1wins.json")
  local version2Stats = ReplayV3.createFromTable(json.decode(version2), true).metadata.stacks[1].analytics
  assert(version2Stats and version2Stats.score == 65 and version2Stats.swap_count == 8, "the format 2 replay's stats")
  local legacyPlayers = ReplayV3.createFromTable(json.decode(legacy), true).metadata.stacks
  assert(legacyPlayers[1].analytics and legacyPlayers[1].analytics.score == 1725, "the format 1 replay's first player's stats")
  assert(legacyPlayers[2].analytics and legacyPlayers[2].analytics.sent_garbage_lines == 23,
         "the format 1 replay's second player's stats")
end

anOlderReplayKeepsItsPlayersStats()
