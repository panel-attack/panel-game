local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ui = require("client.src.ui")
local system = require("client.src.system")
local DebugSettings = require("client.src.debug.DebugSettings")
local Layout = require("client.src.ui.Layout")

local TOUCHED_STACK_SCALE_AT_720_WIDE = 5
local MAX_RAISE_BUTTON_WIDTH = 70

local PortraitGameScene = class(function(self, sceneParams)
end,
GameBaseScene)

PortraitGameScene.name = "PortraitGameScene"

---@param player Player
---@return boolean
local function isPlayedByTouch(player)
  return player.isLocal and player.human and player.settings.inputMethod == "touch"
end

---@param match ClientMatch
local function getTimer(match)
  local frames = 0
  local stack = match.stacks[1]
  if stack ~= nil and stack.engine.stopWatch ~= nil and tonumber(stack.engine.stopWatch) ~= nil then
    frames = stack.engine.stopWatch
  end

  if match.engine.timeLimit then
    frames = (match.engine.timeLimit * 60) - frames
    if frames < 0 then
      frames = 0
    end
  end

  return frames_to_time_string(frames, match.engine.ended)
end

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
    text = getTimer(self.match),
    fontMap = themes[config.theme].fontMaps.time,
    layoutRules = {floating = Layout.floatAt("centerTop", 0, 60)},
    xScale = timerScale,
    yScale = timerScale,
  })
  self.uiRoot:addChild(self.uiRoot.timer)

  self:flipToPortrait()
end

function PortraitGameScene:drawBar(stack, image, quad, themePositionOffset, height, yOffset, rotate, scale)
  local imageWidth, imageHeight = image:getDimensions()
  local barYScale = height / imageHeight
  local quadY = 0
  if barYScale < 1 then
    barYScale = 1
    quadY = imageHeight - height
  end
  local x = (stack.frameOriginX + stack.panelOriginXOffset + themePositionOffset[1] / 3) * stack.gfxScale
  local y = (stack.panelOriginY + themePositionOffset[2] / 3) * stack.gfxScale
  quad:setViewport(0, quadY, imageWidth, imageHeight - quadY)
  GraphicsUtil.drawQuad(image, quad, x, y - height - yOffset, rotate, scale * stack.gfxScale / 3, scale * barYScale, 0, 0, 1)
end

-- when using the stack function, the multibar ends up somewhere
-- so just force absolute multibar with a somewhat fixed draw
---@param stack PlayerStack
function PortraitGameScene:drawMultibar(stack)
  local stop_time = stack.engine.stop_time
  local shake_time = stack.engine.shake_time

  framePos = framePos or themes[config.theme].healthbar_frame_Pos
  barPos = barPos or themes[config.theme].multibar_Pos
  overtimePos = overtimePos or themes[config.theme].multibar_LeftoverTime_Pos

  local scale = themes[config.theme].healthbar_frame_Scale * (stack.gfxScale / 3)

  GraphicsUtil.draw(stack.assets.multibar.frameAbsolute,
                    math.floor((stack.frameOriginX + stack.panelOriginXOffset + framePos[1] / 3) * stack.gfxScale),
                    stack.frameOriginY * stack.gfxScale,
                    0,
                    scale,
                    scale)

  local multiBarFrameCount = stack.multiBarFrameCount
  local multiBarMaxHeight = 589 * (stack.gfxScale / 3) * themes[config.theme].multibar_Scale
  local bottomOffset = 0

  scale = themes[config.theme].multibar_Scale
  local healthHeight = (stack.engine.health / multiBarFrameCount) * multiBarMaxHeight
  self:drawBar(stack, stack.assets.multibar.health, stack.healthQuad, barPos, healthHeight, 0, 0, scale)

  bottomOffset = healthHeight

  local stopHeight = 0
  local preStopHeight = 0

  if shake_time > 0 and shake_time > (stop_time + stack.engine.pre_stop_time) then
    -- shake is only drawn if it is greater than prestop + stop
    -- shake is always guaranteed to fit
    local shakeHeight = (shake_time / multiBarFrameCount) * multiBarMaxHeight
    self:drawBar(stack, stack.assets.multibar.shake, stack.multi_shakeQuad, barPos, shakeHeight, bottomOffset, 0, scale)
  else
    -- stop/prestop are only drawn if greater than shake
    if stop_time > 0 then
      stopHeight = math.min(stop_time, multiBarFrameCount - stack.engine.health) / multiBarFrameCount * multiBarMaxHeight
      self:drawBar(stack, stack.assets.multibar.stop, stack.multi_stopQuad, barPos, stopHeight, bottomOffset, 0, scale)

      bottomOffset = bottomOffset + stopHeight
    end
    if stack.engine.pre_stop_time and stack.engine.pre_stop_time > 0 then
      local totalInvincibility = stack.engine.health + stack.engine.stop_time + stack.engine.pre_stop_time
      local remainingSeconds = 0
      if totalInvincibility > multiBarFrameCount then
        -- total invincibility exceeds what the multibar can display -> fill only the remaining space with prestop
        preStopHeight = (1 - (stack.engine.health + stop_time) / multiBarFrameCount) * multiBarMaxHeight
        remainingSeconds = (totalInvincibility - multiBarFrameCount) / 60
      else
        preStopHeight = stack.engine.pre_stop_time / multiBarFrameCount * multiBarMaxHeight
      end

      self:drawBar(stack, stack.assets.multibar.preStop, stack.multi_prestopQuad, barPos, preStopHeight, bottomOffset, 0, scale)

      if remainingSeconds > 0 then
        local formattedSeconds = string.format("%." .. themes[config.theme].multibar_LeftoverTime_Decimals .. "f", remainingSeconds)
        local x = math.floor((stack.frameOriginX + stack.panelOriginXOffset + overtimePos[1] / 3) * stack.gfxScale)
        local y = stack.panelOriginY * stack.gfxScale

        local limit = GAME.globalCanvas:getWidth() - x
        local alignment = "right"
        limit = x - GraphicsUtil.getGlobalFont():getWidth(formattedSeconds) / 2
        x = 0
        local fontDelta = 20 - GraphicsUtil.fontSize

        GraphicsUtil.printf(formattedSeconds, x, y, limit, alignment, nil, nil, fontDelta)
      end
    end
  end
end

function PortraitGameScene:draw()
  self:drawStageBackground()
  if not self.match.isPaused or self.match.renderDuringPause then
    for _, stack in ipairs(self.match.stacks) do
      if stack.player then
        -- don't render stacks that only have an attack engine
        stack:render()
        if stack.engine.is_local and stack.player.human and stack.inputMethod == "touch" then
          self:drawMultibar(stack)
        end
      end
    end

    self.match:renderAttacksAndEffects()
  end

  if self.match.ended then
    local winners = self.match:getWinners()
    local pos = themes[config.theme].gameover_text_Pos
    local message
    if #winners == 1 then
      message = loc("ss_p_wins", winners[1].name)
    else
      message = loc("ss_draw")
    end
    GraphicsUtil.printf(message, 0, pos[2], (GAME:getCanvasSize()), "center")
  end

  if self.match.isPaused then
    self.match:draw_pause(self.pauseTitle, self.pauseSubtitle)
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
    if isPlayedByTouch(player) then
      self:addRaiseButton(self.match:getStackOfPlayer(player))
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

-- Fits the touched stack to the canvas's width, at the bottom, with the raise button right of it and other stacks small at the
-- top right
function PortraitGameScene:layOutStacks()
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  self.laidOutWidth, self.laidOutHeight = canvasWidth, canvasHeight
  local canvasScale = math.min(canvasWidth / consts.CANVAS_HEIGHT, canvasHeight / consts.CANVAS_WIDTH)

  for _, player in ipairs(self.match.players) do
    local stack = self.match:getStackOfPlayer(player)
    if isPlayedByTouch(player) then
      stack.gfxScale = TOUCHED_STACK_SCALE_AT_720_WIDE * canvasScale
      local frameX = (canvasWidth - stack:canvasWidth()) / 2
      stack:moveToPosition(frameX, canvasHeight - stack:canvasHeight())
      self.uiRoot.raiseButton:setLayoutRule("sizing", Layout.fixedSize(math.min(frameX, MAX_RAISE_BUTTON_WIDTH), stack:canvasHeight() / 2))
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
    if isPlayedByTouch(player) then
      self.match:getStackOfPlayer(player).gfxScale = 3
    end
  end
end

function PortraitGameScene:customRun()
  self.uiRoot.timer:setText(getTimer(self.match))
end

function PortraitGameScene:startNextScene()
  self:returnToLandscape()
  GAME.navigationStack:pop()
end

return PortraitGameScene