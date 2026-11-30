local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class ButtonGroupMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field buttonGroup MenuButtonGroup the group whose picked choice is what the row sets

-- Lays out a row of a menu that sets a value by picking one of a group of choices at its right.
---@class ButtonGroupMenuItem : MenuItem
---@field title Label
---@field buttonGroup MenuButtonGroup the group whose picked choice is what the row sets
---@overload fun(options: ButtonGroupMenuItemOptions): ButtonGroupMenuItem
local ButtonGroupMenuItem = class(function(self, options)
  assert(options.buttonGroup ~= nil, "A button group row needs a button group")
  self.buttonGroup = options.buttonGroup
  self:addIconAndTexts(options)
  self:addControl(options.buttonGroup, MenuItem.CONTROL_INSET_RIGHT)
end, MenuItem)

ButtonGroupMenuItem.TYPE = "ButtonGroupMenuItem"
ButtonGroupMenuItem.uiStyle = "ButtonGroupMenuItem"

return ButtonGroupMenuItem
