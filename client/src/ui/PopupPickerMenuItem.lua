local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that sets a value by picking one of a list of choices with a popup picker at its right.
---@class PopupPickerMenuItem : MenuItem
---@field title Label
---@field picker PopupPicker the picker whose picked choice is what the row sets
---@overload fun(options: MenuItemOptions, picker: PopupPicker): PopupPickerMenuItem
local PopupPickerMenuItem = class(
---@param self PopupPickerMenuItem
---@param options MenuItemOptions
---@param picker PopupPicker the picker whose picked choice is what the row sets
function(self, options, picker)
  assert(picker ~= nil, "A popup picker row needs a picker")
  self.picker = picker
  self:addIconAndTexts(options)
  self:addControl(picker)
end, MenuItem)

PopupPickerMenuItem.TYPE = "PopupPickerMenuItem"
PopupPickerMenuItem.uiStyle = "PopupPickerMenuItem"

-- A tap anywhere on the row opens its picker, as a select on the row does
PopupPickerMenuItem.activate = MenuItem.activateControl

return PopupPickerMenuItem
