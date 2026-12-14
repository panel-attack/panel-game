local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")

---@class ToggleControlOptions : UiElementOptions
---@field startValue boolean? whether it starts on, off when nil
---@field onValueChange fun(control: ToggleControl, value: boolean)? called with the new value each time it changes

-- Turns something on or off, toggled by a click, a tap or a select, as a bool selector and a menu switch do; each draws and
-- sizes itself.
---@class ToggleControl : UiElement
---@operator call(ToggleControlOptions): ToggleControl
---@field value boolean whether it is on
---@field onValueChange fun(control: ToggleControl, value: boolean) called with the new value each time it changes
local ToggleControl = class(function(self, options)
  self.value = options.startValue or false
  self.onValueChange = options.onValueChange or function() end
end,
UiElement)

ToggleControl.TYPE = "ToggleControl"

---A click, a tap or a select toggles the value
---@param inputSource InputSource
function ToggleControl:activate(inputSource)
  self:playValidationSfx()
  self:setValue(not self.value)
end

-- Sets the value, reporting it to onValueChange when it changed
---@param value boolean
function ToggleControl:setValue(value)
  local old = self.value
  self.value = value
  if old ~= value then
    self:onValueChange(self.value)
  end
end

return ToggleControl
