local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local util = require("common.lib.util")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local UIKeyPress = require("client.src.input.UIKeyPress")

local handleRadius = 7.5
local xPadding = 8
local yPadding = 2
local valueBackgroundPaddingX = 2
local valueBackgroundPaddingY = -1 -- textHeight isn't a tight bounds
local sliderBarThickness = 6

---@class SliderOptions : UiElementOptions
---@field min number? minimum value
---@field max number? maximum value
---@field tickLength integer? how many pixels represent a value change of tickAmount
---@field tickAmount number? the minimum delta the value can change by
---@field value number? initial value
---@field onValueChange fun(slider:Slider)? callback for whenever the value is changed
---@field onlyChangeOnRelease boolean? flag to control when onValueChange is called; set it to true for sliders that have a callback that takes a long time
---@field width nil width is calculated internally based on min, max, tickLength and tickAmount
---@field height nil height is calculated internally based on min, max, tickLength and tickAmount

-- A horizontal Slider element
---@class Slider: UiElement
---@field min number minimum value
---@field max number maximum value
---@field tickLength integer how many pixels represent a value change of tickAmount
---@field tickAmount number the minimum delta the value can change by
---@field value number current value
---@field onValueChange fun(slider:Slider) callback for whenever the value is changed
---@field onlyChangeOnRelease boolean flag to control when onValueChange is called; set it to true for sliders that have a callback that takes a long time
---@field minText love.TextBatch
---@field maxText love.TextBatch
---@field valueText love.TextBatch
---@overload fun(options: SliderOptions): Slider
local Slider = class(
---@param self Slider
---@param options SliderOptions
  function(self, options)
    self.min = options.min or 1
    self.max = options.max or 99
    -- pixels per value change
    self.tickLength = options.tickLength or 1
    self.tickAmount = options.tickAmount or 1
    self.onValueChange = options.onValueChange or function() end
    local value = options.value or math.floor((self.max - self.min) / 2)
    self.value = self:getBoundedValue(value) -- don't use set value as not everything is setup yet
    self.onlyChangeOnRelease = options.onlyChangeOnRelease or false

    local currentFont = love.graphics.getFont()
    self.minText = GraphicsUtil.newText(currentFont, tostring(self.min))
    self.maxText = GraphicsUtil.newText(currentFont, tostring(self.max))
    self.valueText = GraphicsUtil.newText(currentFont, tostring(self.value))

    local valueTextWidth, valueTextHeight = self.valueText:getDimensions()
    local textWidth, textHeight = self.maxText:getDimensions()
    self:setFixedSize(self.tickLength * self:tickCount() + xPadding + math.max(xPadding, textWidth / 2),
                      yPadding * 2 + handleRadius * 2 + valueTextHeight + textHeight)
  end,
  UIElement
)
Slider.TYPE = "Slider"

function Slider:onTouch(x, y)
  self:setValueFromPos(x, false)
end

function Slider:onDrag(x, y)
  self:setValueFromPos(x, false)
end

function Slider:onRelease(x, y)
  self:setValueFromPos(x, true)
end

function Slider:receiveInputsSelf(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    self:setValue(self.value - self.tickAmount, true)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    self:setValue(self.value + self.tickAmount, true)
  elseif self.isFocusable and (inputSource:isPressed(UIKeyPress.BACK) or inputSource:isPressed(UIKeyPress.SELECT)) then
    self:yieldFocus(inputSource)
  end
end

---@param value number
---@return number boundedValue
function Slider:getBoundedValue(value)
  local v = math.round((value - self.min) / self.tickAmount) * self.tickAmount + self.min
  v = util.bound(self.min, v, self.max)
  return v
end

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

---@param x number
---@param committed boolean? if the callback should get executed
function Slider:setValueFromPos(x, committed)
  self:setValue(self:getValueForPos(x), committed)
end

---@param newValue number
---@param committed boolean? if the callback should get executed
function Slider:setValue(newValue, committed)
  if self.value ~= newValue then
    self.value = util.bound(self.min, newValue, self.max)
    self.valueText:set(tostring(self.value))
    if committed or self.onlyChangeOnRelease == false then
      self:onValueChange()
    end
  end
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

  -- Slider bar
  GraphicsUtil.setColor(gray, gray, gray, alpha)
  GraphicsUtil.drawRectangle("fill", xPadding, yPadding + valueTextHeight, barWidth, sliderBarThickness)

  -- Slider circle
  GraphicsUtil.setColor(unpack(SLIDER_CIRCLE_COLOR))
  love.graphics.circle("fill", currentX, yPadding + valueTextHeight + sliderBarThickness / 2, handleRadius, 32)

  -- Value background
  GraphicsUtil.setColor(gray, gray, gray, alpha)
  GraphicsUtil.drawRectangle("fill", currentX - valueTextWidth / 2 - valueBackgroundPaddingX, yPadding - valueBackgroundPaddingY, valueTextWidth + valueBackgroundPaddingX*2, valueTextHeight + valueBackgroundPaddingY*2)

  -- Value centered at top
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
