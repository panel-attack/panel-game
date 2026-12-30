local GameModes = require("common.data.GameModes")
local MatchRules = require("common.data.MatchRules")
local ReplayV3 = require("common.data.ReplayV3")
local InputCompression = require("common.data.InputCompression")
local GeneratorSource = require("common.engine.GeneratorSource")
local LegacyPanelSource = require("common.compatibility.LegacyPanelSource")
local Match = require("common.engine.Match")
local fileUtils = require("client.src.FileUtils")

-- Creates and runs matches of more than two stacks, such as one of the players of recorded versus matches
local TeamMatchTestingUtils = {}

local REPLAY_FOLDER = "common/tests/engine/replays/"
TeamMatchTestingUtils.VERSUS_REPLAYS = {
  "v046-2023-01-28-02-39-32-JamBox-L10-vs-Galadic97-L10-Casual-P1wins.txt",
  "v046-2023-02-11-23-29-43-Newsy-L8-vs-ilikebeingsmart-L8-Casual-P2wins.txt",
  "v046-2023-02-26-02-44-49-Endaris-L10-vs-z26PingMeDiscord-L10-Casual-P1wins.json",
}

---@param teams integer[][]?
---@return MatchRules
function TeamMatchTestingUtils.createTeamRules(teams)
  local rules = deepcpy(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS).matchRules)
  rules.matchEndConditions = {[MatchRules.MatchEndConditions.TEAMS_ACTIVE] = 1}
  rules.teams = teams
  rules.doCountdown = false
  return rules
end

---@param stackCount integer
---@return integer[][]
function TeamMatchTestingUtils.createTeamsOfOne(stackCount)
  local teams = {}
  for i = 1, stackCount do
    teams[i] = {i}
  end
  return teams
end

---@param match Match
---@param frameCount integer
function TeamMatchTestingUtils.runFrames(match, frameCount)
  for _ = 1, frameCount do
    match:run()
  end
end

---@param stack BaseStack
---@param width integer
---@param isMetal boolean?
function TeamMatchTestingUtils.sendCombo(stack, width, isMetal)
  stack.outgoingGarbage:push({
    width = width,
    height = 1,
    isMetal = isMetal or false,
    isChain = false,
    frameEarned = stack.stopWatch,
    rowEarned = 1,
    colEarned = 1
  })
end

---@param fileName string
---@return ReplayV3
function TeamMatchTestingUtils.loadReplay(fileName)
  return ReplayV3.createFromTable(fileUtils.readJsonFile(REPLAY_FOLDER .. fileName), true)
end

-- Creates the match of everyone who played in the recorded versus matches, each a team of their own
---@return Match match its stacks have no inputs yet
---@return string[] inputs of the players, by stack
---@return Stack[] stacks
function TeamMatchTestingUtils.createMatchOfRecordedPlayers()
  local teams = TeamMatchTestingUtils.createTeamsOfOne(2 * #TeamMatchTestingUtils.VERSUS_REPLAYS)
  return TeamMatchTestingUtils.createMatchOfReplays(TeamMatchTestingUtils.VERSUS_REPLAYS, TeamMatchTestingUtils.createTeamRules(teams))
end

---@param fileNames string[] of recorded versus matches
---@param rules MatchRules
---@return Match match its stacks have no inputs yet
---@return string[] inputs of the players of the replays, by stack
---@return Stack[] stacks
function TeamMatchTestingUtils.createMatchOfReplays(fileNames, rules)
  local inputs = {}
  local stacks = {}
  local stackCount = 0
  local match = Match(GeneratorSource(1, true), rules)
  match:setCountdown(true)
  for _, fileName in ipairs(fileNames) do
    local replay = TeamMatchTestingUtils.loadReplay(fileName)
    for _, replayStack in ipairs(replay.stacks) do
      local panelSource = LegacyPanelSource(replay.panelSource.seed, replay.panelSource.shockEnabled)
      panelSource:setAllowAdjacentColorsOnStartingBoard(replay.panelSource.allowAdjacentColorsOnStartingBoard)
      match.panelSource = panelSource
      stackCount = stackCount + 1
      inputs[stackCount] = InputCompression.decompressInputString2(replayStack.inputs)
      stacks[stackCount] = match:createStackWithSettings(replayStack.levelData, false, replayStack.inputMethod)
      stacks[stackCount]:setMaxRunsPerFrame(1)
    end
  end
  match:addVersusTargets()
  match:start()
  return match, inputs, stacks
end

return TeamMatchTestingUtils
