local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that sets one of a list of values with a stepper at its right.
---@class StepperMenuItem : MenuItem
---@overload fun(options: MenuItemOptions): StepperMenuItem
local StepperMenuItem = class(function(self, options)
end, MenuItem)

StepperMenuItem.TYPE = "StepperMenuItem"
StepperMenuItem.uiStyle = "StepperMenuItem"

---Creates a row of a label of the text and the stepper after it
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param stepper Stepper
---@return StepperMenuItem
function StepperMenuItem.create(text, replacements, translate, stepper)
  assert(stepper ~= nil)
  local menuItem = StepperMenuItem({})
  menuItem:setLabelAndControl(MenuItem.createLabel(text, replacements, translate), stepper)
  return menuItem
end

return StepperMenuItem
