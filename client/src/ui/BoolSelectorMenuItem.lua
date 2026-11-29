local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that turns something on or off with a switch at its right.
---@class BoolSelectorMenuItem : MenuItem
---@overload fun(options: MenuItemOptions): BoolSelectorMenuItem
local BoolSelectorMenuItem = class(function(self, options)
end, MenuItem)

BoolSelectorMenuItem.TYPE = "BoolSelectorMenuItem"
BoolSelectorMenuItem.uiStyle = "BoolSelectorMenuItem"

---Creates a row of a label of the text and the bool selector after it
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param boolSelector BoolSelector
---@return BoolSelectorMenuItem
function BoolSelectorMenuItem.create(text, replacements, translate, boolSelector)
  assert(boolSelector ~= nil)
  local menuItem = BoolSelectorMenuItem({})
  menuItem:setLabelAndControl(MenuItem.createLabel(text, replacements, translate), boolSelector)
  return menuItem
end

return BoolSelectorMenuItem
