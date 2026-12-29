local PATH = (...):gsub('%.[^%.]+$', '')
local SliderControl = require(PATH .. ".SliderControl")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local handleRadius = 7.5
local xPadding = 8
local yPadding = 2
local valueBackgroundPaddingX = 2
local valueBackgroundPaddingY = -1 -- textHeight isn't a tight bounds
local sliderBarThickness = 6

---@class SliderOptions : SliderControlOptions
---@field tickLength integer? how many pixels represent a value change of tickAmount
---@field width nil width is calculated internally based on min, max, tickLength and tickAmount
---@field height nil height is calculated internally based on min, max, tickLength and tickAmount

-- A horizontal Slider element
---@class Slider: SliderControl
---@field tickLength integer how many pixels represent a value change of tickAmount
---@field minText love.TextBatch
---@field maxText love.TextBatch
---@field valueText love.TextBatch
---@overload fun(options: SliderOptions): Slider
local Slider = class(
---@param self Slider
---@param options SliderOptions
  function(self, options)
    -- pixels per value change
    self.tickLength = options.tickLength or 1

    local currentFont = love.graphics.getFont()
    self.minText = GraphicsUtil.newText(currentFont, tostring(self.min))
    self.maxText = GraphicsUtil.newText(currentFont, tostring(self.max))
    self.valueText = GraphicsUtil.newText(currentFont, tostring(self.value))

    local valueTextWidth, valueTextHeight = self.valueText:getDimensions()
    local textWidth, textHeight = self.maxText:getDimensions()
    self:setFixedSize(self.tickLength * self:tickCount() + xPadding + math.max(xPadding, textWidth / 2),
                      yPadding * 2 + handleRadius * 2 + valueTextHeight + textHeight)
  end,
  SliderControl
)
Slider.TYPE = "Slider"

---@param x number
---@return number value
function Slider:getValueForPos(x)
  local screenX, screenY = self:getScreenPos()
  local v = self:getBoundedValue((x - (screenX + xPadding)) / self.tickLength * self.tickAmount + self.min)
  return v
end

---@return number x the handle's x, measured from the slider's left
function Slider:getCurrentXForValue()
  local x = xPadding + (self.value - self.min) * self.tickLength / self.tickAmount
  return x
end

-- Writes the value over the handle
function Slider:showValue()
  self.valueText:set(tostring(self.value))
end

-- Ticks are 0 indexed
---@return number
function Slider:tickCount()
  return (self.max - self.min) / self.tickAmount
end

---@return integer
function Slider:currentTickForValue()
  local currentTick = math.round(self.value - self.min) * self.tickAmount
  return currentTick
end

local SLIDER_CIRCLE_COLOR = {0.5, 0.5, 1, 0.8}
function Slider:drawSelf()
  local valueTextWidth, valueTextHeight = self.valueText:getDimensions()

  local gray = .5
  local lightGray = .65
  local alpha = .7
  local barWidth = self:tickCount() * self.tickLength
  local currentX = self:getCurrentXForValue()

  GraphicsUtil.setColor(gray, gray, gray, alpha)
  GraphicsUtil.drawRectangle("fill", xPadding, yPadding + valueTextHeight, barWidth, sliderBarThickness)

  GraphicsUtil.setColor(unpack(SLIDER_CIRCLE_COLOR))
  love.graphics.circle("fill", currentX, yPadding + valueTextHeight + sliderBarThickness / 2, handleRadius, 32)

  GraphicsUtil.setColor(gray, gray, gray, alpha)
  GraphicsUtil.drawRectangle("fill", currentX - valueTextWidth / 2 - valueBackgroundPaddingX, yPadding - valueBackgroundPaddingY, valueTextWidth + valueBackgroundPaddingX*2, valueTextHeight + valueBackgroundPaddingY*2)

  GraphicsUtil.setColor(1, 1, 1, 1)
  GraphicsUtil.draw(self.valueText, currentX - valueTextWidth / 2, yPadding, 0, 1, 1, 0, 0)

  GraphicsUtil.setColor(lightGray, lightGray, lightGray, 1)

  local textWidth, textHeight = self.minText:getDimensions()
  GraphicsUtil.draw(self.minText, xPadding - textWidth / 2, yPadding + sliderBarThickness + textHeight, 0, 1, 1, 0, 0)

  textWidth, textHeight = self.maxText:getDimensions()
  GraphicsUtil.draw(self.maxText, xPadding + barWidth - textWidth / 2, yPadding + sliderBarThickness + textHeight, 0, 1, 1, 0, 0)

  GraphicsUtil.setColor(1, 1, 1, 1)

end

return Slider
