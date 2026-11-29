local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local class = require("common.lib.class")

-- Lays out a row of a menu that sets a value with a slider at its right.
---@class SliderMenuItem : MenuItem
---@field slider Slider the row's control
---@overload fun(options: MenuItemOptions): SliderMenuItem
local SliderMenuItem = class(function(self, options)
end, MenuItem)

SliderMenuItem.TYPE = "SliderMenuItem"
SliderMenuItem.uiStyle = "SliderMenuItem"

---Creates a row of a label of the text and the slider after it
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param slider Slider
---@return SliderMenuItem
function SliderMenuItem.create(text, replacements, translate, slider)
  assert(slider ~= nil)
  local menuItem = SliderMenuItem({})
  menuItem.slider = slider
  menuItem:setLabelAndControl(MenuItem.createLabel(text, replacements, translate), slider)
  return menuItem
end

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
