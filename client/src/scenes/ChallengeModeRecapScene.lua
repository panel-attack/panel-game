local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local input = require("client.src.inputManager")
local UIKeyPress = require("client.src.input.UIKeyPress")
local tableUtils = require("common.lib.tableUtils")
local ChallengeModeTimeSplitsUIElement = require("client.src.graphics.ChallengeModeTimeSplitsUIElement")
local Layout = require("client.src.ui.Layout")
local ui = require("client.src.ui")
local Theme = require("client.src.mods.Theme")

local PANEL_PADDING = {left = 40, right = 40, top = 24, bottom = 24}
local PANEL_CHILD_GAP = 12
local CONGRATULATIONS_FONT_SIZE = 30
local RESULT_FONT_SIZE = 22

-- Gives a summary of the recently completed challenge mode game: the difficulty beaten, the continues used and each stage's
-- time, on a dark panel in the middle of the menu background
---@class ChallengeModeRecapScene : Scene
---@field challengeMode ChallengeMode
---@field recapPanel BackingPanel
---@field continuesLabel Label how many continues the run used
---@field timeSplitElement UiElement
---@field recapStartTime number
---@field minDisplayTime number
local ChallengeModeRecapScene = class(
function(self, sceneParams)
  self:setMenuBackground()
  self.challengeMode = sceneParams.challengeMode
  self.recapPanel = ui.BackingPanel({layoutRules = {floating = Layout.floatAt("centerCenter"), layoutDirection = "topToBottom",
                                                    childAlignment = Layout.CENTER_HORIZONTALLY, padding = PANEL_PADDING,
                                                    childGap = PANEL_CHILD_GAP}})
  self.recapPanel:addChild(ui.Label({text = "challenge_congratulations", fontName = Theme.FONT_NAMES.HEADING,
                                     textColorName = Theme.TEXT_COLOR_NAMES.NORMAL, fontSize = CONGRATULATIONS_FONT_SIZE}))
  self.recapPanel:addChild(ui.Label({text = "challenge_beaten", replacements = {self.challengeMode.difficultyName},
                                     fontName = Theme.FONT_NAMES.STRONG, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL,
                                     fontSize = RESULT_FONT_SIZE}))
  self.recapPanel:addChild(ui.Label.createDimmed({text = "challenge_continues"}))
  self.continuesLabel = ui.Label({text = tostring(self.challengeMode.run:getContinues()), translate = false,
                                  fontName = Theme.FONT_NAMES.STRONG, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL,
                                  fontSize = RESULT_FONT_SIZE})
  self.recapPanel:addChild(self.continuesLabel)
  local splitsHeight = (self.challengeMode.run.stageIndex + 1) * ChallengeModeTimeSplitsUIElement.ROW_HEIGHT
  self.timeSplitElement = ChallengeModeTimeSplitsUIElement({layoutRules = {sizing = Layout.fixedSize(0, splitsHeight)}},
                                                           self.challengeMode)
  self.recapPanel:addChild(self.timeSplitElement)
  self.uiRoot:addChild(self.recapPanel)
  self.recapStartTime = love.timer.getTime()
  self.minDisplayTime = 2 -- the minimum amount of seconds the scene will be displayed for
end, Scene)

ChallengeModeRecapScene.name = "ChallengeModeRecapScene"

------------------------------
-- scene core functionality --
------------------------------

function ChallengeModeRecapScene:updateSelf(dt)
  if tableUtils.length(input.mouse.isDown) > 0 then
    self:leaveIfShownLongEnough()
  end
end

local HINT_ACTIONS = {"next"}

-- The select button leaves the recap, which the hint bar names
---@return HintAction[]
function ChallengeModeRecapScene:getHintActions()
  return HINT_ACTIONS
end

-- The select button leaves the recap, as a click does
---@param inputSource InputSource
---@param dt number
---@return boolean
function ChallengeModeRecapScene:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.SELECT) then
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
    GAME.navigationStack:popTo(self.challengeMode.openedFromScene, nil, function() self.challengeMode:shutdown() end)
  end
end

return ChallengeModeRecapScene
