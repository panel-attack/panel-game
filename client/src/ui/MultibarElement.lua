local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local StackLayout = require("client.src.graphics.StackLayout")

local HEIGHT_AT_USUAL_SCALE = 589
local LEFTOVER_FONT_SIZE = 20
local LONGEST_SHAKE_IN_IMAGE_HEIGHTS = 3
local LONGEST_STOP_IN_IMAGE_HEIGHTS = 1.5

---@class MultibarElementOptions : UiElementOptions
---@field stack ClientStack

-- The multibar beside a stack, where its theme places it: how long the stack stays alive while topped out. It floats there in a
-- parent that covers the canvas, so it is created once the stack has its place.
---@class MultibarElement : UiElement
---@field stack ClientStack
---@field x number on the canvas
---@field y number on the canvas
---@field barQuad love.Quad of the part of an image that a bar shows
---@field longestStopTime integer since the stack last had none
---@field longestPreStopTime integer since the stack last had none
---@overload fun(options: MultibarElementOptions): MultibarElement
local MultibarElement = class(
---@param self MultibarElement
---@param options MultibarElementOptions
function(self, options)
  self.stack = options.stack
  self.barQuad = love.graphics.newQuad(0, 0, 1, 1, 1, 1)
  self.longestStopTime = 0
  self.longestPreStopTime = 0
  self:placeBesideStack()
end, UiElement)

MultibarElement.TYPE = "MultibarElement"

-- Returns how large the stack is compared to the usual size, which themes give their positions and scales for
---@return number
function MultibarElement:getStackScale()
  return self.stack.gfxScale / StackLayout.USUAL_SCALE
end

-- Returns where on the canvas a position is that the theme gives for a part of the multibar, which goes where the stack is,
-- unlike the labels
---@param themePosition number[]
---@return number x
---@return number y
function MultibarElement:getCanvasPosition(themePosition)
  local stack = self.stack
  local position = themePosition
  if stack.theme:offsetsAreFixed() then
    local stackScale = self:getStackScale()
    position = {themePosition[1] * stackScale, themePosition[2] * stackScale}
  end
  local distanceFromLabels = (stack.panelOriginY - stack.labelOriginY) * stack.gfxScale
  return stack:elementOriginXWithOffset(position, false), stack:elementOriginYWithOffset(position, false) + distanceFromLabels
end

---@return love.Texture
function MultibarElement:getFrameImage()
  local images = self.stack.assets.multibar
  if self.stack.theme.multibar_is_absolute then
    return images.frameAbsolute
  end
  return images.frameRelative
end

-- Follows the stack to the place and size it has now
function MultibarElement:placeBesideStack()
  local stack = self.stack
  local frameWidth, frameHeight = self:getFrameImage():getDimensions()
  local scale = stack.theme.healthbar_frame_Scale * self:getStackScale()
  local x, y = self:getCanvasPosition(stack.theme.healthbar_frame_Pos)
  if stack.mirror_x == -1 then
    x = x - frameWidth * scale
  end
  self:setFixedSize(frameWidth * scale, frameHeight * scale)
  self:setLayoutRule("floating", Layout.floatAt("leftTop", x, y))
  self.x, self.y = x, y
end

-- Keeps the longest times, which the bars of a relative multibar are measured against
function MultibarElement:updateSelf()
  local stopTime, _, preStopTime = self.stack:getSurvivalTimes()
  if stopTime == 0 then
    self.longestStopTime = 0
  end
  if preStopTime == 0 then
    self.longestPreStopTime = 0
  end
  self.longestStopTime = math.max(self.longestStopTime, stopTime)
  self.longestPreStopTime = math.max(self.longestPreStopTime, preStopTime)
end

-- Draws the lower part of the image as high as given, stretching the image if it is too short
---@param image love.Texture
---@param x number
---@param y number of the lower end
---@param height number
---@param scale number
---@param endsAtX boolean if the bar is left of x instead of right of it
---@param rotation number? in radians, around the upper left corner
function MultibarElement:drawBar(image, x, y, height, scale, endsAtX, rotation)
  if height <= 0 then
    return
  end
  local imageWidth, imageHeight = image:getDimensions()
  local shownHeight = math.min(imageHeight, height / scale)
  self.barQuad:setViewport(0, imageHeight - shownHeight, imageWidth, shownHeight, imageWidth, imageHeight)
  local left = x
  if endsAtX then
    left = x - imageWidth * scale
  end
  GraphicsUtil.drawQuad(image, self.barQuad, left, y - height, rotation or 0, scale, height / shownHeight)
end

-- Draws the bars as long as their times are, one on top of the other, and the seconds that don't fit as a number
function MultibarElement:drawAbsoluteBars()
  local stack = self.stack
  local theme, images, frameCount = stack.theme, stack.assets.multibar, stack.multiBarFrameCount
  local stopTime, shakeTime, preStopTime = self.stack:getSurvivalTimes()
  local x, y = self:getCanvasPosition(theme.multibar_Pos)
  local scale = theme.multibar_Scale * self:getStackScale()
  local heightPerFrame = HEIGHT_AT_USUAL_SCALE * scale / frameCount
  local endsAtX = stack.mirror_x == 1

  local health = math.min(stack.engine.health, frameCount)
  self:drawBar(images.health, x, y, health * heightPerFrame, scale, endsAtX)
  y = y - health * heightPerFrame

  if shakeTime > stopTime + preStopTime then
    self:drawBar(images.shake, x, y, shakeTime * heightPerFrame, scale, endsAtX)
    return
  end

  local shownStopTime = math.min(stopTime, frameCount - health)
  self:drawBar(images.stop, x, y, shownStopTime * heightPerFrame, scale, endsAtX)
  y = y - shownStopTime * heightPerFrame
  self:drawBar(images.preStop, x, y, math.min(preStopTime, frameCount - health - shownStopTime) * heightPerFrame, scale, endsAtX)

  local leftoverTime = health + stopTime + preStopTime - frameCount
  if leftoverTime > 0 then
    self:drawLeftoverSeconds(leftoverTime / consts.FRAMES_PER_SECOND)
  end
end

-- Writes the seconds that don't fit on the bars where the theme places them
---@param seconds number
function MultibarElement:drawLeftoverSeconds(seconds)
  local theme = self.stack.theme
  local x, y = self:getCanvasPosition(theme.multibar_LeftoverTime_Pos)
  local text = string.format("%." .. theme.multibar_LeftoverTime_Decimals .. "f", seconds)
  local left, width, alignment = x, consts.CANVAS_WIDTH, "left"
  if theme:offsetsAreFixed() and self.stack.mirror_x == 1 then
    left, width, alignment = 0, x, "right"
  end
  GraphicsUtil.printf(text, left, y, width, alignment, nil, nil, LEFTOVER_FONT_SIZE - GraphicsUtil.fontSize)
end

-- Draws the health, whose distance down themes give before the labels' origin is scaled, and the other bars as long as their
-- times are compared to the longest they were
function MultibarElement:drawRelativeBars()
  local stack = self.stack
  local theme, images = stack.theme, stack.assets.multibar
  local stopTime, shakeTime, preStopTime, peakShakeTime = stack:getSurvivalTimes()
  local endsAtX = stack.mirror_x == -1

  local healthScale = theme.healthbar_Scale * stack.gfxScale
  local healthX = self:getCanvasPosition(theme.healthbar_Pos)
  local distanceFromLabels = (stack.panelOriginY - stack.labelOriginY) * stack.gfxScale
  local healthY = stack:elementOriginYWithOffset(theme.healthbar_Pos, false) * stack.gfxScale + distanceFromLabels
  local fullHealthHeight = images.health:getHeight() * healthScale
  local healthHeight = fullHealthHeight * stack.engine.health / stack:getMaxHealth()
  self:drawBar(images.health, healthX, healthY + fullHealthHeight, healthHeight, healthScale, endsAtX, theme.healthbar_Rotate)

  local scale = theme.multibar_Scale * self:getStackScale()
  local x, top = self:getCanvasPosition(theme.multibar_Pos)
  local y = top + images.shake:getHeight() * scale
  if shakeTime >= stopTime + preStopTime then
    local fullShakeHeight = images.shake:getHeight() * scale * LONGEST_SHAKE_IN_IMAGE_HEIGHTS
    self:drawBar(images.shake, x, y, fullShakeHeight * shakeTime / math.max(1, peakShakeTime), scale, endsAtX)
    return
  end
  local stopHeight = images.stop:getHeight() * scale * LONGEST_STOP_IN_IMAGE_HEIGHTS * stopTime / math.max(1, self.longestStopTime)
  self:drawBar(images.stop, x, y, stopHeight, scale, endsAtX)
  local fullPreStopHeight = images.preStop:getHeight() * scale * LONGEST_STOP_IN_IMAGE_HEIGHTS
  self:drawBar(images.preStop, x, y + stopHeight, fullPreStopHeight * preStopTime / math.max(1, self.longestPreStopTime), scale, endsAtX)
end

-- Draws the frame with the bars over it at the exact place of the stack, which can be odd while the layout only has even ones
function MultibarElement:drawSelf()
  local stack = self.stack
  local screenX, screenY = self:getScreenPos()
  local frameScale = stack.theme.healthbar_frame_Scale * self:getStackScale()
  love.graphics.push("transform")
  love.graphics.translate(-screenX, -screenY)
  GraphicsUtil.draw(self:getFrameImage(), self.x, self.y, 0, frameScale, frameScale)
  if stack.theme.multibar_is_absolute then
    self:drawAbsoluteBars()
  else
    self:drawRelativeBars()
  end
  love.graphics.pop()
end

return MultibarElement
