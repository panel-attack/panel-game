local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class SliderMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field slider Slider the slider that sets what the row is for

-- the room between the slider and the row's right padding, for the knob at the end of a full track
local SLIDER_INSET_RIGHT = 15

-- Lays out a row of a menu that sets a value with a slider at its right.
---@class SliderMenuItem : MenuItem
---@field title Label
---@field slider Slider the slider that sets what the row is for
---@overload fun(options: SliderMenuItemOptions): SliderMenuItem
local SliderMenuItem = class(function(self, options)
  assert(options.slider ~= nil, "A slider row needs a slider")
  self.slider = options.slider
  self:addIconAndTexts(options)
  self:addControl(options.slider, SLIDER_INSET_RIGHT)
end, MenuItem)

SliderMenuItem.TYPE = "SliderMenuItem"
SliderMenuItem.uiStyle = "SliderMenuItem"

return SliderMenuItem
