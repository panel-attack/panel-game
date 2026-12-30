local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local ChallengeModeRecapScene = require("client.src.scenes.ChallengeModeRecapScene")
local ChallengeStatusPanel = require("client.src.scenes.components.ChallengeStatusPanel")

local STATUS_PANEL_Y = 110

-- Scene for one battle in a challenge mode game
---@class Game1pChallengeScene : GameBaseScene
---@field challengeMode ChallengeMode
---@field statusPanel ChallengeStatusPanel
local Game1pChallengeScene = class(function(self, sceneParams)
  self.challengeMode = sceneParams.challengeMode
  self.statusPanel = ChallengeStatusPanel({
    challengeMode = self.challengeMode,
    stageIndex = self.challengeMode.run.stageIndex,
    layoutRules = {floating = {attachTo = "parent", attachPoints = {element = "centerTop", parent = "centerTop"},
                               offset = {x = 0, y = STATUS_PANEL_Y}}}
  })
  self.uiRoot:addChild(self.statusPanel)
end, GameBaseScene)

Game1pChallengeScene.name = "Game1pChallengeScene"


function Game1pChallengeScene:customLoad()
  self.match:connectSignal("pauseChanged", self, self.pauseChanged)
end

function Game1pChallengeScene:startNextScene()
  -- match:deinit is the responsibility of the one switching out of the game scene
  if self.challengeMode.run.complete then
    GAME.navigationStack:replace(ChallengeModeRecapScene({challengeMode = self.challengeMode}), nil, function() self.match:deinit() end)
  else
    GAME.navigationStack:pop(nil, function() self.match:deinit() end)
  end
end

---@param match ClientMatch
function Game1pChallengeScene:pauseChanged(match)
  self.statusPanel:setVisibility(not match.isPaused)
end

---@param stackHUD StackHUD
function Game1pChallengeScene:addStackParts(stackHUD)
  local player = stackHUD.stack.player
  local isHuman = player ~= nil and player.human
  if config.show_ingame_infos or not isHuman then
    stackHUD:addMultibar()
  end
  if config.show_ingame_infos and isHuman then
    stackHUD:addStatistics()
  end
end

function Game1pChallengeScene:isCommunityShown()
  return false
end

return Game1pChallengeScene
