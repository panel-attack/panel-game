local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that sets a value by picking one of a group of choices at its right.
---@class ButtonGroupMenuItem : MenuItem
---@overload fun(options: MenuItemOptions): ButtonGroupMenuItem
local ButtonGroupMenuItem = class(function(self, options)
end, MenuItem)

ButtonGroupMenuItem.TYPE = "ButtonGroupMenuItem"
ButtonGroupMenuItem.uiStyle = "ButtonGroupMenuItem"

---Creates a row of a label of the text and the button group after it
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param buttonGroup ButtonGroup
---@return ButtonGroupMenuItem
function ButtonGroupMenuItem.create(text, replacements, translate, buttonGroup)
  assert(buttonGroup ~= nil)
  local menuItem = ButtonGroupMenuItem({})
  menuItem:setLabelAndControl(MenuItem.createLabel(text, replacements, translate), buttonGroup)
  return menuItem
end

return ButtonGroupMenuItem
