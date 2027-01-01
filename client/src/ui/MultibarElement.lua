local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local StackLayout = require("client.src.graphics.StackLayout")
local Theme = require("client.src.mods.Theme")

local HEIGHT_AT_USUAL_SCALE = 589
local NUMBER_FONT_SIZE = 20
local NUMBER_DISTANCE_FROM_TOP = 18
local NUMBER_SHARE_OF_BAR_WIDTH = 0.92
local NUMBER_OUTLINE_COLOR = {0, 0, 0, 1}

---@class MultibarHeights
---@field shake number
---@field stop number
---@field preStop number
---@field leftoverSeconds number the stop time that doesn't fit

---@class MultibarElementOptions : UiElementOptions
---@field stack ClientStack

-- The multibar beside a stack, where its theme places it: how long the stack stays alive while topped out. It floats there in a
-- parent that covers the canvas, so it is created once the stack has its place.
---@class MultibarElement : UiElement
---@field stack ClientStack
---@field x number on the canvas
---@field y number on the canvas
---@field number Label the seconds of stop time that don't fit on the bars
---@field barQuad love.Quad of the part of an image that a bar shows
---@overload fun(options: MultibarElementOptions): MultibarElement
local MultibarElement = class(
---@param self MultibarElement
---@param options MultibarElementOptions
function(self, options)
  self.stack = options.stack
  self.barQuad = love.graphics.newQuad(0, 0, 1, 1, 1, 1)
  self:placeBesideStack()
end, UiElement)

MultibarElement.TYPE = "MultibarElement"

-- Returns how high the bars are, as fractions of its whole height.
---@param frameCount integer how many frames the whole height stands for
---@param stopTime integer
---@param shakeTime integer
---@param preStopTime integer
---@return MultibarHeights
function MultibarElement.getHeights(frameCount, stopTime, shakeTime, preStopTime)
  local heights = {shake = 0, stop = 0, preStop = 0, leftoverSeconds = 0}
  if shakeTime > stopTime + preStopTime then
    heights.shake = math.min(shakeTime / frameCount, 1)
  else
    heights.stop = math.min(stopTime / frameCount, 1)
    heights.preStop = math.min(preStopTime / frameCount, 1 - heights.stop)
    heights.leftoverSeconds = math.max(0, stopTime + preStopTime - frameCount) / consts.FRAMES_PER_SECOND
  end
  return heights
end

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
  local stackScale = self:getStackScale()
  local x = stack.origin_x * stack.gfxScale + themePosition[1] * stackScale * stack.mirror_x
  return x, stack.panelOriginY * stack.gfxScale + themePosition[2] * stackScale
end

-- Follows the stack to the place and size it has now
function MultibarElement:placeBesideStack()
  local stack = self.stack
  local frameWidth, frameHeight = stack.assets.multibar.frame:getDimensions()
  local scale = stack.theme.healthbar_frame_Scale * self:getStackScale()
  local x, y = self:getCanvasPosition(stack.theme.healthbar_frame_Pos)
  if stack.mirror_x == -1 then
    x = x - frameWidth * scale
  end
  self:setFixedSize(frameWidth * scale, frameHeight * scale)
  self:setLayoutRule("floating", Layout.floatAt("leftTop", x, y))
  self.x, self.y = x, y
  self:replaceNumber()
end

-- Returns the horizontal middle of the bars on the canvas, and how wide they are
---@return number centerX
---@return number width
function MultibarElement:getBarsCenter()
  local stack = self.stack
  local width = stack.assets.multibar.stop:getWidth() * stack.theme.multibar_Scale * self:getStackScale()
  local x = self:getCanvasPosition(stack.theme.multibar_Pos)
  if stack.mirror_x == 1 then
    return x - width / 2, width
  end
  return x + width / 2, width
end

-- Puts a number of the stack's size in the middle of the upper end of the bars. The layout moves edges to even points, so the
-- number is as wide as leaves its middle within half a point of theirs.
function MultibarElement:replaceNumber()
  if self.number then
    self.number:detach()
  end
  local stackScale = self:getStackScale()
  local centerX, barsWidth = self:getBarsCenter()
  local _, bottom = self:getCanvasPosition(self.stack.theme.multibar_Pos)
  local centerY = bottom - HEIGHT_AT_USUAL_SCALE * self.stack.theme.multibar_Scale * stackScale + NUMBER_DISTANCE_FROM_TOP * stackScale

  local halfWidth = math.floor(barsWidth * NUMBER_SHARE_OF_BAR_WIDTH / 2)
  if (math.round(centerX) - halfWidth) % 2 == 1 then
    halfWidth = halfWidth - 1
  end
  self.number = Label({
    text = "",
    translate = false,
    fontSize = math.round(NUMBER_FONT_SIZE * stackScale),
    shrinksToFit = true,
    textAlign = "center",
    layoutRules = {
      sizing = {horizontal = Layout.fixed(2 * halfWidth)},
      floating = Layout.floatAt("centerCenter", math.round(centerX) - self.x, centerY - self.y, "leftTop")
    }
  }, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  self.number:setOutlineColor(NUMBER_OUTLINE_COLOR)
  self.number:setVisibility(false)
  self:addChild(self.number)
end

---@return MultibarHeights # of the bars now
function MultibarElement:getCurrentHeights()
  return MultibarElement.getHeights(self.stack.multiBarFrameCount, self.stack:getSurvivalTimes())
end

-- Writes the seconds that don't fit on the bars
function MultibarElement:updateSelf()
  local leftoverSeconds = self:getCurrentHeights().leftoverSeconds
  self.number:setVisibility(leftoverSeconds > 0)
  self.number:setText(string.format("%." .. self.stack.theme.multibar_LeftoverTime_Decimals .. "f", leftoverSeconds))
end

-- Draws the lower part of the image as high as given, stretching the image if it is too short
---@param image love.Texture
---@param x number
---@param y number of the lower end
---@param height number
---@param scale number
---@param endsAtX boolean if the bar is left of x instead of right of it
function MultibarElement:drawBar(image, x, y, height, scale, endsAtX)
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
  GraphicsUtil.drawQuad(image, self.barQuad, left, y - height, 0, scale, height / shownHeight)
end

-- Draws the bars as long as their times are, one on top of the other
function MultibarElement:drawBars()
  local stack = self.stack
  local theme, images = stack.theme, stack.assets.multibar
  local x, y = self:getCanvasPosition(theme.multibar_Pos)
  local scale = theme.multibar_Scale * self:getStackScale()
  local fullHeight = HEIGHT_AT_USUAL_SCALE * scale
  local endsAtX = stack.mirror_x == 1
  local heights = self:getCurrentHeights()
  self:drawBar(images.shake, x, y, heights.shake * fullHeight, scale, endsAtX)
  self:drawBar(images.stop, x, y, heights.stop * fullHeight, scale, endsAtX)
  self:drawBar(images.preStop, x, y - heights.stop * fullHeight, heights.preStop * fullHeight, scale, endsAtX)
end

-- Draws the frame with the bars over it at the exact place of the stack, which can be odd while the layout only has even ones
function MultibarElement:drawSelf()
  local stack = self.stack
  local screenX, screenY = self:getScreenPos()
  local frameScale = stack.theme.healthbar_frame_Scale * self:getStackScale()
  love.graphics.push("transform")
  love.graphics.translate(-screenX, -screenY)
  GraphicsUtil.draw(stack.assets.multibar.frame, self.x, self.y, 0, frameScale, frameScale)
  self:drawBars()
  love.graphics.pop()
end

return MultibarElement
