local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

-- Lays out a row of a menu that sets a value with a slider at its right, its track ending where the other rows' controls end and
-- the knob of a full track reaching into the row's padding.
---@class SliderMenuItem : MenuItem
---@field title Label
---@field slider SliderControl the slider that sets what the row is for
---@overload fun(options: MenuItemOptions, slider: SliderControl, onActivate: fun()?): SliderMenuItem
local SliderMenuItem = class(
---@param self SliderMenuItem
---@param options MenuItemOptions
---@param slider SliderControl the slider that sets what the row is for
---@param onActivate fun()? what a select or a tap on the row does, such as finishing with the setting; nothing when nil
function(self, options, slider, onActivate)
  assert(slider ~= nil, "A slider row needs a slider")
  self.slider = slider
  self:addIconAndTexts(options)
  self:addControl(slider)
  if onActivate then
    self.activate = function()
      onActivate()
    end
  end
end, MenuItem)

SliderMenuItem.TYPE = "SliderMenuItem"
SliderMenuItem.uiStyle = "SliderMenuItem"

return SliderMenuItem
