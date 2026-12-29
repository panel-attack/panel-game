local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class SliderMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field slider SliderControl the slider that sets what the row is for
---@field onActivate fun()? what a select or a tap on the row does, such as finishing with the setting; nothing when nil

-- Lays out a row of a menu that sets a value with a slider at its right, its track ending where the other rows' controls end and
-- the knob of a full track reaching into the row's padding.
---@class SliderMenuItem : MenuItem
---@field title Label
---@field slider SliderControl the slider that sets what the row is for
---@overload fun(options: SliderMenuItemOptions): SliderMenuItem
local SliderMenuItem = class(
---@param self SliderMenuItem
---@param options SliderMenuItemOptions
function(self, options)
  assert(options.slider ~= nil, "A slider row needs a slider")
  self.slider = options.slider
  self:addIconAndTexts(options)
  self:addControl(options.slider)
  if options.onActivate then
    self.activate = function()
      options.onActivate()
    end
  end
end, MenuItem)

SliderMenuItem.TYPE = "SliderMenuItem"
SliderMenuItem.uiStyle = "SliderMenuItem"

return SliderMenuItem
