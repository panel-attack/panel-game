local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that sets a value by picking one of a group of choices at its right.
---@class ButtonGroupMenuItem : MenuItem
---@field title Label
---@field buttonGroup MenuButtonGroup the group whose picked choice is what the row sets
---@overload fun(options: MenuItemOptions, buttonGroup: MenuButtonGroup): ButtonGroupMenuItem
local ButtonGroupMenuItem = class(
---@param self ButtonGroupMenuItem
---@param options MenuItemOptions
---@param buttonGroup MenuButtonGroup the group whose picked choice is what the row sets
function(self, options, buttonGroup)
  assert(buttonGroup ~= nil, "A button group row needs a button group")
  self.buttonGroup = buttonGroup
  self:addIconAndTexts(options)
  self:addControl(buttonGroup)
end, MenuItem)

ButtonGroupMenuItem.TYPE = "ButtonGroupMenuItem"
ButtonGroupMenuItem.uiStyle = "ButtonGroupMenuItem"

return ButtonGroupMenuItem
