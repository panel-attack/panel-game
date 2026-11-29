local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class StepperMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field stepper Stepper the stepper that sets what the row is for

-- Lays out a row of a menu that sets one of a list of values with a stepper at its right.
---@class StepperMenuItem : MenuItem
---@field title Label
---@field stepper Stepper the stepper that sets what the row is for
---@overload fun(options: StepperMenuItemOptions): StepperMenuItem
local StepperMenuItem = class(function(self, options)
  assert(options.stepper ~= nil, "A stepper row needs a stepper")
  self.stepper = options.stepper
  self:addIconAndTexts(options)
  self:addControl(options.stepper)
end, MenuItem)

StepperMenuItem.TYPE = "StepperMenuItem"
StepperMenuItem.uiStyle = "StepperMenuItem"

return StepperMenuItem
