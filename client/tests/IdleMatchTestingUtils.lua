local ClientMatch = require("client.src.ClientMatch")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local LevelPresets = require("common.data.LevelPresets")
local Player = require("client.src.Player")
local tableUtils = require("common.lib.tableUtils")
local TestScreen = require("client.tests.TestScreen")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")

-- Creates and runs matches of many players in which nothing happens by itself
local IdleMatchTestingUtils = {}

-- Creates a mode of many players that ends when one team is left
---@param playerCount integer
---@param teams integer[][]? everyone for themselves by default
---@return GameMode
function IdleMatchTestingUtils.createTeamMode(playerCount, teams)
  local mode = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  mode.playerCount = playerCount
  mode.matchRules = TeamMatchTestingUtils.createTeamRules(teams or TeamMatchTestingUtils.createTeamsOfOne(playerCount))
  return mode
end

-- Creates and starts a match in which nobody presses anything and the stacks never rise, and shows it on a screen of its own
---@param playerCount integer
---@param localPlayers integer[]? which players are local ones, none by default
---@param teams integer[][]? everyone for themselves by default
---@param hasCountdown boolean?
---@return ClientMatch match
---@return Player[] players
function IdleMatchTestingUtils.createIdleMatch(playerCount, localPlayers, teams, hasCountdown)
  local players = {}
  for i = 1, playerCount do
    local player = Player.createLocalPlayerFromConfig()
    player.name = "Player " .. i
    player.isLocal = tableUtils.indexOf(localPlayers or {}, i) ~= nil
    player:setLevel(1)
    player:setLevelData(LevelPresets.getModern(1))
    player:setStyle(GameModes.Styles.MODERN)
    player.playerNumber = i
    players[i] = player
  end
  local mode = IdleMatchTestingUtils.createTeamMode(playerCount, teams)
  mode.matchRules.doCountdown = hasCountdown == true
  local match = ClientMatch.createFromGameMode(players, mode, GeneratorSource(1, true), false)
  match:start()
  match.engine:setAlwaysSaveRollbacks(true)
  for _, stack in ipairs(match.stacks) do
    stack.engine.behaviours.passiveRaise = false
    stack.engine:setMaxRunsPerFrame(1)
  end
  local screen = TestScreen.put(match.view.rootElement)
  screen:layOut()
  match.view:showParts({}, screen)
  return match, players
end

-- Brings what is over the stacks up to date and lays it out, as every frame does
---@param view MatchView
function IdleMatchTestingUtils.updateView(view)
  view:update()
  view.screen:update(0)
  view.screen:layOut()
end

-- Runs the match with idle inputs for everyone but a player who gives up
---@param match ClientMatch
---@param frameCount integer
---@param leaver integer? the player giving up on the first of the frames
function IdleMatchTestingUtils.runFrames(match, frameCount, leaver)
  for i in ipairs(match.players) do
    local inputs = string.rep(KeyDataEncoding.idle, frameCount)
    if i == leaver then
      inputs = KeyDataEncoding.giveUp .. inputs:sub(2)
    end
    match.stacks[i].engine:receiveConfirmedInput(inputs)
  end
  for _ = 1, frameCount do
    match.engine:run()
  end
end

-- Returns the sizes of the groups in a grid of stacks without teammates
---@param stackCount integer
---@return integer[]
function IdleMatchTestingUtils.createGroupsOfOne(stackCount)
  local groupSizes = {}
  for i = 1, stackCount do
    groupSizes[i] = 1
  end
  return groupSizes
end

return IdleMatchTestingUtils
