local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that turns something on or off with a switch at its right.
---@class SwitchMenuItem : MenuItem
---@field title Label
---@field switch MenuSwitch the switch that turns on or off what the row is for
---@overload fun(options: MenuItemOptions, switch: MenuSwitch): SwitchMenuItem
local SwitchMenuItem = class(
---@param self SwitchMenuItem
---@param options MenuItemOptions
---@param switch MenuSwitch the switch that turns on or off what the row is for
function(self, options, switch)
  assert(switch ~= nil, "A switch row needs a switch")
  self.switch = switch
  self:addIconAndTexts(options)
  self:addControl(switch)
end, MenuItem)

SwitchMenuItem.TYPE = "SwitchMenuItem"
SwitchMenuItem.uiStyle = "SwitchMenuItem"

-- A tap anywhere on the row flips its switch, as a select on the row does
SwitchMenuItem.activate = MenuItem.activateControl

return SwitchMenuItem
