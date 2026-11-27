local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local input = require("client.src.inputManager")
local tableUtils = require("common.lib.tableUtils")
local ChallengeModeTimeSplitsUIElement = require("client.src.graphics.ChallengeModeTimeSplitsUIElement")
local Layout = require("client.src.ui.Layout")

-- Gives a summary of the recently completed challenge mode game
---@class ChallengeModeRecapScene : Scene
---@field challengeMode ChallengeMode
---@field timeSplitElement UiElement
---@field recapStartTime number
---@field minDisplayTime number
---@field backgroundImg UpdatingImage
local ChallengeModeRecapScene = class(
function(self, sceneParams)
  self.backgroundImg = GAME.theme.images.bg_main
  self.challengeMode = sceneParams.challengeMode
  self.timeSplitElement = ChallengeModeTimeSplitsUIElement(
    {layoutRules = {floating = Layout.floatAt("leftTop", consts.CANVAS_WIDTH / 2, 200)}},
    self.challengeMode
  )
  self.uiRoot:addChild(self.timeSplitElement)
  self.recapStartTime = love.timer.getTime()
  self.minDisplayTime = 2 -- the minimum amount of seconds the scene will be displayed for
end, Scene)

ChallengeModeRecapScene.name = "ChallengeModeRecapScene"

------------------------------
-- scene core functionality --
------------------------------

function ChallengeModeRecapScene:updateSelf(dt)
  self.backgroundImg:play(self.animator)
  if tableUtils.length(input.mouse.isDown) > 0 then
    self:leaveIfShownLongEnough()
  end
end

-- Any key leaves the recap
---@param inputSource InputSource
---@param dt number
---@return boolean
function ChallengeModeRecapScene:handlePress(inputSource, dt)
  if inputSource:isAnyPressed() then
    self:leaveIfShownLongEnough()
    return true
  end
  return false
end

-- Leaves the recap once it has been on display for its minimum time
function ChallengeModeRecapScene:leaveIfShownLongEnough()
  if love.timer.getTime() - self.recapStartTime >= self.minDisplayTime then
    self:playValidationSfx()
    -- a direction held from here would otherwise keep scrolling the main menu
    input:ignoreHeldKeysUntilReleased()
    GAME.navigationStack:popToTop(nil, function() self.challengeMode:shutdown() end)
  end
end

function ChallengeModeRecapScene:drawSelf()
  self.backgroundImg:draw()

  local drawX = consts.CANVAS_WIDTH / 2
  local drawY = 20

  local limit = consts.CANVAS_WIDTH
  local message = loc("challenge_congratulations") .. "\n" .. loc("challenge_beaten", self.challengeMode.difficultyName)
  GraphicsUtil.printf(message, 0, drawY, limit, "center", nil, nil, 30)
  self.uiRoot:draw()

  local limit = 400
  drawY = drawY + 120
  GraphicsUtil.printf(loc("challenge_continues"), drawX - limit / 2, drawY, limit, "center", nil, nil, 4)
  drawY = drawY + 20
  GraphicsUtil.printf(self.challengeMode.run:getContinues(), drawX - limit / 2, drawY, limit, "center", nil, nil, 4)

  local font = GraphicsUtil.getGlobalFont()
  GraphicsUtil.print(loc("continue_button"), (consts.CANVAS_WIDTH - font:getWidth(loc("continue_button"))) / 2, consts.CANVAS_HEIGHT - 60)
end

return ChallengeModeRecapScene
