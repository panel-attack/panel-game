local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class SwitchMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field switch MenuSwitch the switch that turns on or off what the row is for

-- Lays out a row of a menu that turns something on or off with a switch at its right.
---@class SwitchMenuItem : MenuItem
---@field title Label
---@field switch MenuSwitch the switch that turns on or off what the row is for
---@overload fun(options: SwitchMenuItemOptions): SwitchMenuItem
local SwitchMenuItem = class(function(self, options)
  assert(options.switch ~= nil, "A switch row needs a switch")
  self.switch = options.switch
  self:addIconAndTexts(options)
  self:addControl(options.switch)
end, MenuItem)

SwitchMenuItem.TYPE = "SwitchMenuItem"
SwitchMenuItem.uiStyle = "SwitchMenuItem"

-- A tap anywhere on the row flips its switch, as a select on the row does
SwitchMenuItem.activate = MenuItem.activateControl

return SwitchMenuItem
