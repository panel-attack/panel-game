local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ChallengeModeTimeSplitsUIElement = require("client.src.graphics.ChallengeModeTimeSplitsUIElement")
local ChallengeModeRecapScene = require("client.src.scenes.ChallengeModeRecapScene")
local Layout = require("client.src.ui.Layout")

-- Scene for one battle in a challenge mode game
local Game1pChallengeScene = class(function(self, sceneParams)
  self.stageIndex = GAME.battleRoom.run.stageIndex
  self.timeSplitElement = ChallengeModeTimeSplitsUIElement(
    {layoutRules = {floating = {attachTo = "parent", attachPoints = {element = "leftTop", parent = "centerTop"}, offset = {x = 0, y = 280}}}},
    GAME.battleRoom,
    self.stageIndex
  )
  self.uiRoot:addChild(self.timeSplitElement)

end, GameBaseScene)

Game1pChallengeScene.name = "Game1pChallengeScene"


function Game1pChallengeScene:customLoad()
  self.match:connectSignal("matchEnded", self, self.onMatchEnded)
  self.match:connectSignal("pauseChanged", self, self.pauseChanged)
end

function Game1pChallengeScene:startNextScene()
  -- match:deinit is the responsibility of the one switching out of the game scene
  if GAME.battleRoom.run.complete then
    GAME.navigationStack:replace(ChallengeModeRecapScene({challengeMode = GAME.battleRoom}), nil, function() self.match:deinit() end)
  else
    GAME.navigationStack:pop(nil, function() self.match:deinit() end)
  end
end

---@param match ClientMatch
function Game1pChallengeScene:pauseChanged(match)
  if match.isPaused then
    self.timeSplitElement.isVisible = false
  else
    self.timeSplitElement.isVisible = true
  end
end

function Game1pChallengeScene:drawHUD()
  if GAME.battleRoom then
    local drawX = consts.CANVAS_WIDTH / 2
    local drawY = 110
    local width = 200
    local height = consts.CANVAS_HEIGHT - drawY

    GraphicsUtil.drawRectangle("fill", drawX - width / 2, drawY, width, height, 0, 0, 0, 0.5)

    drawY = 110
    self:drawDifficultyName(drawX, drawY)

    drawY = drawY + 60
    self:drawStageInfo(drawX, drawY)

    drawY = drawY + 60
    self:drawContinueInfo(drawX, drawY)

    self.uiRoot:draw()

    if not self.match.isPaused then
      for i, stack in ipairs(self.match.stacks) do
        if stack.player and stack.player.human then
          if config.show_ingame_infos then
            stack:drawMultibar()
            stack:drawAnalyticData()
          end
        else
          stack:drawMultibar()
        end
      end
    end
  end
end

function Game1pChallengeScene:drawDifficultyName(drawX, drawY)
  local limit = 400
  GraphicsUtil.printf(loc("difficulty"), drawX - limit / 2, drawY, limit, "center", nil, nil, 10)
  GraphicsUtil.printf(GAME.battleRoom.difficultyName, drawX - limit / 2, drawY + 26, limit, "center", nil, nil, 10)
end

function Game1pChallengeScene:drawStageInfo(drawX, drawY)
  local limit = 400
  GraphicsUtil.printf(loc("challenge_stage"), drawX - limit / 2, drawY, limit, "center", nil, nil, 10)
  GraphicsUtil.drawPixelFont(self.stageIndex, themes[config.theme].fontMaps.numbers[2], drawX, drawY + 26,
                           themes[config.theme].win_Scale, themes[config.theme].win_Scale, "center", 0)
end

function Game1pChallengeScene:drawContinueInfo(drawX, drawY)
  local limit = 400
  GraphicsUtil.printf(loc("challenge_continues"), drawX - limit / 2, drawY, limit, "center", nil, nil, 4)
  GraphicsUtil.printf(GAME.battleRoom.run:getContinues(), drawX - limit / 2, drawY + 20, limit, "center", nil, nil, 4)
end

return Game1pChallengeScene
