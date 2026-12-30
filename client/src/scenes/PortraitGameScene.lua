local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local StackLayout = require("client.src.graphics.StackLayout")
local ui = require("client.src.ui")
local system = require("client.src.system")
local DebugSettings = require("client.src.debug.DebugSettings")
local Layout = require("client.src.ui.Layout")

local TOUCHED_STACK_SCALE_AT_720_WIDE = 5
local ROOM_FOR_OPPONENT_AT_720_WIDE = 20
local BOTTOM_MARGIN = 2
local MAX_RAISE_BUTTON_WIDTH = 70
local RESULT_Y = 84
local RESULT_MAX_WIDTH = 460

local PortraitGameScene = class(function(self, sceneParams)
  self.hintCorner = "leftTop"
end,
GameBaseScene)

PortraitGameScene.name = "PortraitGameScene"

function PortraitGameScene:customLoad()
  local communityMessage = ui.Label.createBody({
    text = "join_community",
    replacements = {"\ndiscord." .. consts.SERVER_LOCATION},
    translate = true,
    layoutRules = {floating = Layout.floatAt("centerTop", 0, 10)},
  })
  self.uiRoot.communityMessage = communityMessage
  self.uiRoot:addChild(self.uiRoot.communityMessage)

  local timerScale = themes[config.theme].time_Scale
  self.uiRoot.timer = ui.PixelFontLabel({
    text = self.match:getTimeText(),
    fontMap = themes[config.theme].fontMaps.time,
    layoutRules = {floating = Layout.floatAt("centerTop", 0, 46)},
    xScale = timerScale,
    yScale = timerScale,
  })
  self.uiRoot:addChild(self.uiRoot.timer)
  self.uiRoot.result = ui.Label.createBody({
    text = "",
    translate = false,
    wraps = true,
    textAlign = "center",
    layoutRules = {
      sizing = {horizontal = Layout.grow(0, RESULT_MAX_WIDTH)},
      floating = Layout.floatAt("centerTop", 0, RESULT_Y)
    }
  })
  self.uiRoot:addChild(self.uiRoot.result)

  self:flipToPortrait()
  self.match:connectSignal("pauseChanged", self, PortraitGameScene.onPauseChanged)
end

-- Hides the name, health and multibar with the match, which isn't drawn while paused.
---@param match ClientMatch
function PortraitGameScene:onPauseChanged(match)
  local nameAndHealthPlate = self.uiRoot.nameAndHealthPlate
  if nameAndHealthPlate then
    nameAndHealthPlate:setVisibility(not match.isPaused)
    self.uiRoot.multibar:setVisibility(not match.isPaused)
  end
end

-- Leaves them out: this scene has its own in its ui root
function PortraitGameScene:showMatchParts()
end

function PortraitGameScene:draw()
  self:drawStageBackground()
  if not self.match.isPaused or self.match.renderDuringPause then
    for _, stack in ipairs(self.match.stacks) do
      if stack.player then
        -- don't render stacks that only have an attack engine
        stack:render()
      end
    end

    self.match.view:renderAttacksAndEffects()
  end

  self.uiRoot:draw()
end

-- Gives the match an upright canvas and lays it out on it. A canvas that follows the window keeps its size, as the phone is
-- turned by the player instead.
function PortraitGameScene:flipToPortrait()
  if not DebugSettings.doesCanvasMatchWindow() then
    GAME:setCanvasSize(consts.CANVAS_HEIGHT, consts.CANVAS_WIDTH)

    local width, height, _ = love.window.getMode()
    if system.isMobileOS() or DebugSettings.simulateMobileOS() then
      love.window.updateMode(height, width, {})
      love.window.setFullscreen(true)
    end
  end

  for _, player in ipairs(self.match.players) do
    if player:isLocalTouchPlayer() then
      local stack = self.match:getStackOfPlayer(player)
      self.uiRoot.multibar = ui.MultibarElement({stack = stack})
      self.uiRoot:addChild(self.uiRoot.multibar)
      self.uiRoot.nameAndHealthPlate = ui.NameAndHealthPlate({stack = stack})
      self.uiRoot:addChild(self.uiRoot.nameAndHealthPlate)
      self:addRaiseButton(stack)
    end
  end
  self:layOutStacks()
end

---@param stack PlayerStack
function PortraitGameScene:addRaiseButton(stack)
  local raiseButton = ui.TextButton({
    label = ui.Label.createBody({text = "raise", fontSize = 20}),
    -- the stack raises while the button is touched, so a tap is nothing more
    onClick = function() end,
    layoutRules = {floating = Layout.floatAt("rightBottom")}
  })
  raiseButton.onTouch = function(button, x, y)
    stack.touchInputDetector.touchingRaise = true
  end
  raiseButton.onDrag = function(button, x, y)
    stack.touchInputDetector.touchingRaise = button:inBounds(x, y)
  end
  ---@diagnostic disable-next-line: duplicate-set-field
  raiseButton.onRelease = function(button, x, y, timeHeld)
    stack.touchInputDetector.touchingRaise = false
  end
  self.uiRoot.raiseButton = raiseButton
  self.uiRoot:addChild(raiseButton)
end

-- Fits the touched stack to the canvas's width, at the bottom above its name and health, with the raise button right of it and
-- other stacks small at the top right
function PortraitGameScene:layOutStacks()
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  self.laidOutWidth, self.laidOutHeight = canvasWidth, canvasHeight
  local canvasScale = math.min(canvasWidth / consts.CANVAS_HEIGHT, canvasHeight / consts.CANVAS_WIDTH)

  for _, player in ipairs(self.match.players) do
    local stack = self.match:getStackOfPlayer(player)
    if player:isLocalTouchPlayer() then
      stack.gfxScale = TOUCHED_STACK_SCALE_AT_720_WIDE * canvasScale
      local frameX = (canvasWidth - stack:canvasWidth()) / 2 - ROOM_FOR_OPPONENT_AT_720_WIDE * canvasScale
      local heightWithHealth = (StackLayout.HEALTH_Y + StackLayout.HEALTH_AREA_HEIGHT) * stack.gfxScale
      stack:moveToPosition(frameX, canvasHeight - BOTTOM_MARGIN - heightWithHealth)
      self.uiRoot.nameAndHealthPlate:placeBelowStack()
      self.uiRoot.multibar:placeBesideStack()
      local raiseButtonWidth = math.min(canvasWidth - frameX - stack:canvasWidth(), MAX_RAISE_BUTTON_WIDTH)
      self.uiRoot.raiseButton:setLayoutRule("sizing", Layout.fixedSize(raiseButtonWidth, stack:canvasHeight() / 2))
    else
      stack.gfxScale = 1
      stack.canvas = true
      stack:moveToPosition(canvasWidth - stack:canvasWidth() - 12, 10)
    end
  end
end

function PortraitGameScene:update(dt)
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  if canvasWidth ~= self.laidOutWidth or canvasHeight ~= self.laidOutHeight then
    self:layOutStacks()
  end
  GameBaseScene.update(self, dt)
end

function PortraitGameScene:returnToLandscape()
  if not DebugSettings.doesCanvasMatchWindow() then
    GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
    local width, height, _ = love.window.getMode()
    if system.isMobileOS() or DebugSettings.simulateMobileOS() then
      love.window.updateMode(height, width, {})
      love.window.setFullscreen(false)
    end
  end
  for _, player in ipairs(self.match.players) do
    if player:isLocalTouchPlayer() then
      self.match:getStackOfPlayer(player).gfxScale = StackLayout.USUAL_SCALE
    end
  end
end

function PortraitGameScene:customRun()
  self.uiRoot.timer:setText(self.match:getTimeText())
end

-- Shows it below the time
function PortraitGameScene:showResult()
  self.uiRoot.result:setText(self.text)
end

function PortraitGameScene:startNextScene()
  self:returnToLandscape()
  GAME.navigationStack:pop()
end

return PortraitGameScene