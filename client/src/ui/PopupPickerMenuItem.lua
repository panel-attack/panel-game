local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class PopupPickerMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field picker PopupPicker the picker whose picked choice is what the row sets

-- Lays out a row of a menu that sets a value by picking one of a list of choices with a popup picker at its right.
---@class PopupPickerMenuItem : MenuItem
---@field title Label
---@field picker PopupPicker the picker whose picked choice is what the row sets
---@overload fun(options: PopupPickerMenuItemOptions): PopupPickerMenuItem
local PopupPickerMenuItem = class(function(self, options)
  assert(options.picker ~= nil, "A popup picker row needs a picker")
  self.picker = options.picker
  self:addIconAndTexts(options)
  self:addControl(options.picker)
end, MenuItem)

PopupPickerMenuItem.TYPE = "PopupPickerMenuItem"
PopupPickerMenuItem.uiStyle = "PopupPickerMenuItem"

-- A tap anywhere on the row opens its picker, as a select on the row does
PopupPickerMenuItem.activate = MenuItem.activateControl

return PopupPickerMenuItem
