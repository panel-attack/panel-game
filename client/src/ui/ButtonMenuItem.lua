local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

---@class ButtonMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does

-- Makes a whole row of a menu a button, running its action when the row is selected or tapped.
---@class ButtonMenuItem : MenuItem
---@field title Label
---@field onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does
---@field backgroundColor number[]? red, green, blue and alpha the row's code fills it with, nil while it has none
---@overload fun(options: ButtonMenuItemOptions): ButtonMenuItem
local ButtonMenuItem = class(function(self, options)
  self.onClick = options.onClick
  self:addIconAndTexts(options)
end, MenuItem)

ButtonMenuItem.TYPE = "ButtonMenuItem"
ButtonMenuItem.uiStyle = "ButtonMenuItem"

-- Returns a row of the main menu, its title, subtitle and icon of the main menu's larger sizes
---@param options ButtonMenuItemOptions
---@return ButtonMenuItem
function ButtonMenuItem.createMainMenuRow(options)
  options.textSizes = MenuItem.MAIN_MENU_TEXT_SIZES
  return ButtonMenuItem(options)
end

-- Returns a button for a row of a few side by side (see ButtonRowMenuItem), its title centered in it
---@param options ButtonMenuItemOptions
---@return ButtonMenuItem
function ButtonMenuItem.createForButtonRow(options)
  options.centersTexts = true
  return ButtonMenuItem(options)
end

---A select, a click or a tap runs the row
---@param inputSource InputSource whose select it was; the any-player source for a click or a tap
---@param secondsHeld number? how long the click or tap was held
function ButtonMenuItem:activate(inputSource, secondsHeld)
  self:onClick(inputSource, secondsHeld)
end

-- Draws the row's UI style file, and the fill its code gave it over that
function ButtonMenuItem:drawSelf()
  self:drawUIStyle()
  local color = self.backgroundColor
  if color then
    GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height, color[1], color[2], color[3], color[4])
  end
end

return ButtonMenuItem
