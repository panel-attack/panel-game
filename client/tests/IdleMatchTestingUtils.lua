local ClientMatch = require("client.src.ClientMatch")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local LevelPresets = require("common.data.LevelPresets")
local Player = require("client.src.Player")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")

-- Creates and runs matches in which nothing happens by itself
local IdleMatchTestingUtils = {}

-- Creates and starts a match in which nobody presses anything and the stacks never rise
---@param playerCount integer
---@param hasCountdown boolean?
---@return ClientMatch
function IdleMatchTestingUtils.createIdleMatch(playerCount, hasCountdown)
  local players = {}
  for i = 1, playerCount do
    local player = Player.createLocalPlayerFromConfig()
    player.name = "Player " .. i
    player.isLocal = false
    player:setLevel(1)
    player:setLevelData(LevelPresets.getModern(1))
    player:setStyle(GameModes.Styles.MODERN)
    player.playerNumber = i
    players[i] = player
  end
  local mode = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  mode.playerCount = playerCount
  mode.matchRules = TeamMatchTestingUtils.createTeamRules(TeamMatchTestingUtils.createTeamsOfOne(playerCount))
  mode.matchRules.doCountdown = hasCountdown == true
  local match = ClientMatch.createFromGameMode(players, mode, GeneratorSource(1, true), false)
  match:start()
  match.engine:setAlwaysSaveRollbacks(true)
  for _, stack in ipairs(match.stacks) do
    stack.engine.behaviours.passiveRaise = false
    stack.engine:setMaxRunsPerFrame(1)
  end
  return match
end

-- Runs the match with idle inputs for everyone
---@param match ClientMatch
---@param frameCount integer
function IdleMatchTestingUtils.runFrames(match, frameCount)
  for i in ipairs(match.players) do
    local inputs = string.rep(KeyDataEncoding.idle, frameCount)
    match.stacks[i].engine:receiveConfirmedInput(inputs)
  end
  for _ = 1, frameCount do
    match.engine:run()
  end
end

return IdleMatchTestingUtils
