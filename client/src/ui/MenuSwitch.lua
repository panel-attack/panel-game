local PATH = (...):gsub('%.[^%.]+$', '')
local ToggleControl = require(PATH .. ".ToggleControl")
local class = require("common.lib.class")

local WIDTH = 52
local HEIGHT = 28

-- Turns something on or off at the right of a menu row, drawn from its theme's UI style file.
---@class MenuSwitch : ToggleControl
---@operator call(ToggleControlOptions): MenuSwitch
local MenuSwitch = class(function(self, options)
  self:setFixedSize(WIDTH, HEIGHT)
end, ToggleControl)

MenuSwitch.TYPE = "MenuSwitch"
MenuSwitch.uiStyle = "MenuSwitch"
local DRAW_STATES = {"default", "on", "pressed", "onPressed"}

---@return string[]
function MenuSwitch:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the on state while the switch is on, and the pressed state of its value while a touch holds it down
---@return string
function MenuSwitch:getCurrentDrawState()
  if self.value then
    return self.isPressed and "onPressed" or "on"
  end
  return self.isPressed and "pressed" or "default"
end

return MenuSwitch
