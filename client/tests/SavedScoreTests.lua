local ClientMatch = require("client.src.ClientMatch")
local EndlessGameScene = require("client.src.scenes.EndlessGameScene")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local LevelPresets = require("common.data.LevelPresets")
local Player = require("client.src.Player")
local Scores = require("client.src.scores")
local TimeAttackGameScene = require("client.src.scenes.TimeAttackGameScene")
local VsSelfGameScene = require("client.src.scenes.VsSelfGameScene")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local CLASSIC, MODERN = GameModes.Styles.CLASSIC, GameModes.Styles.MODERN

-- Returns how many scores the scene saved when a match of the mode ended in it
---@param sceneClass table
---@param modeId GameModeID
---@param style Styles
---@param isLocal boolean whether the match's player plays on this computer rather than being watched
---@return integer
local function countScoresSaved(sceneClass, modeId, style, isLocal)
  local player = Player.createLocalPlayerFromConfig()
  player.isLocal = isLocal
  player.playerNumber = 1
  player:setStyle(style)
  player:setDifficulty(1)
  player:setLevel(5)
  player:setLevelData(style == CLASSIC and LevelPresets.getClassic(1) or LevelPresets.getModern(5))
  local match = ClientMatch.createFromGameMode({player}, GameModes.getPreset(modeId), GeneratorSource(1, true), false)
  match:start()
  sceneClass({match = match}):load()

  local scores = GAME.scores
  GAME.scores = Scores()
  local saved = 0
  function GAME.scores:saveToFile()
    saved = saved + 1
  end
  match.engine.ended = true
  match:handleMatchEnd()
  GAME.scores = scores
  match:deinit()
  return saved
end

-- Watching someone else's match must not put their result in the watcher's own records
local function testOnlyYourOwnMatchesSaveAScore()
  local ids = GameModes.IDs
  for _, mode in ipairs({{EndlessGameScene, ids.ONE_PLAYER_ENDLESS, CLASSIC}, {TimeAttackGameScene, ids.ONE_PLAYER_TIME_ATTACK, CLASSIC},
                         {VsSelfGameScene, ids.ONE_PLAYER_VS_SELF, MODERN}}) do
    TestUtils.assertEqual(countScoresSaved(mode[1], mode[2], mode[3], true), 1, "Scores saved after your own " .. mode[2])
    TestUtils.assertEqual(countScoresSaved(mode[1], mode[2], mode[3], false), 0, "Scores saved after a watched " .. mode[2])
  end
  logger.trace("passed test testOnlyYourOwnMatchesSaveAScore")
end

testOnlyYourOwnMatchesSaveAScore()
