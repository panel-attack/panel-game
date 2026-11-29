local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local GraphicsUtil = require("client.src.graphics.graphics_util")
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

-- Draws the row's UI style file, and while the row is selected the box around the item a slider of images has chosen
function SliderMenuItem:drawSelf()
  self:drawUIStyle()
  if self.isSelected and self.slider.getSelectedItemRect then
    local rect = self.slider:getSelectedItemRect()

    if rect then
      local baseOpacity = 0.15
      local selectedAdditionalOpacity = 0.5
      local fillOpacity = (math.cos(6 * love.timer.getTime()) + 1) / 16 + baseOpacity + selectedAdditionalOpacity
      local borderOpacity = (math.cos(6 * love.timer.getTime()) + 1) / 4 + baseOpacity + selectedAdditionalOpacity

      -- Convert slider-relative coordinates to this item's drawing coordinates
      local sliderRect = self.slider.layoutRect
      local absoluteX = sliderRect.x + rect.x
      local absoluteY = sliderRect.y + rect.y

      local bgColor = GAME.theme.colors.menuSelectedBackgroundColor
      GraphicsUtil.drawRectangle("fill", absoluteX, absoluteY, rect.width, rect.height,
        bgColor[1], bgColor[2], bgColor[3], fillOpacity)

      local borderColor = GAME.theme.colors.menuSelectedBorderColor
      GraphicsUtil.drawRectangle("line", absoluteX, absoluteY, rect.width, rect.height,
        borderColor[1], borderColor[2], borderColor[3], borderOpacity)
    end
  end
end

return SliderMenuItem
