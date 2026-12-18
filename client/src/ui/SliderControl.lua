local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local util = require("common.lib.util")
local UIKeyPress = require("client.src.input.UIKeyPress")

---@class SliderControlOptions : UiElementOptions
---@field min number? minimum value
---@field max number? maximum value
---@field tickAmount number? the minimum delta the value can change by
---@field value number? initial value
---@field onValueChange fun(slider: SliderControl)? callback for whenever the value is changed
---@field onlyChangeOnRelease boolean? flag to control when onValueChange is called; set it to true for sliders that have a callback
--- that takes a long time
---@field formatValue (fun(value: number): string)? writes the value out where the slider shows it, tostring when nil

-- Sets a number from min to max in steps of tickAmount by dragging along a track or pressing left and right, as a slider and a
-- menu slider do; each draws its track and says which value a point on it stands for.
---@class SliderControl : UiElement
---@field min number minimum value
---@field max number maximum value
---@field tickAmount number the minimum delta the value can change by
---@field value number current value
---@field onValueChange fun(slider: SliderControl) callback for whenever the value is changed
---@field onlyChangeOnRelease boolean flag to control when onValueChange is called; set it to true for sliders that have a callback
--- that takes a long time
---@field formatValue fun(value: number): string writes the value out where the slider shows it
---@overload fun(options: SliderControlOptions): SliderControl
local SliderControl = class(
---@param self SliderControl
---@param options SliderControlOptions
  function(self, options)
    self.min = options.min or 1
    self.max = options.max or 99
    self.tickAmount = options.tickAmount or 1
    self.onValueChange = options.onValueChange or function() end
    local value = options.value or math.floor((self.max - self.min) / 2)
    self.value = self:getBoundedValue(value)
    self.onlyChangeOnRelease = options.onlyChangeOnRelease or false
    self.formatValue = options.formatValue or tostring
  end,
  UIElement
)
SliderControl.TYPE = "SliderControl"

function SliderControl:onTouch(x, y)
  self:setValueFromPos(x, false)
end

function SliderControl:onDrag(x, y)
  self:setValueFromPos(x, false)
end

function SliderControl:onRelease(x, y)
  self:setValueFromPos(x, true)
end

-- Left and right move the value by a tick
---@param inputSource InputSource
---@param dt number
---@return boolean
function SliderControl:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    self:setValue(self.value - self.tickAmount, true)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    self:setValue(self.value + self.tickAmount, true)
  else
    return false
  end
  return true
end

---@param value number
---@return number boundedValue
function SliderControl:getBoundedValue(value)
  local v = math.round((value - self.min) / self.tickAmount) * self.tickAmount + self.min
  v = util.bound(self.min, v, self.max)
  return v
end

-- Returns the value of the point of the track at the screen's x; each slider says so for the track it draws
---@param x number
---@return number value
function SliderControl:getValueForPos(x)
  error(self.TYPE .. " says which value a point of its track stands for")
end

---@param x number
---@param committed boolean? if the callback should get executed
function SliderControl:setValueFromPos(x, committed)
  self:setValue(self:getValueForPos(x), committed)
end

-- Shows the value; each slider draws it its own way
function SliderControl:showValue()
end

---@param newValue number
---@param committed boolean? if the callback should get executed
function SliderControl:setValue(newValue, committed)
  if self.value ~= newValue then
    self.value = util.bound(self.min, newValue, self.max)
    self:showValue()
    if committed or self.onlyChangeOnRelease == false then
      self:onValueChange()
    end
  end
end

return SliderControl
