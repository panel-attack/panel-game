local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

---@class ButtonMenuItemOptions : MenuItemOptions
---@field label Label the row's text, centered in it
---@field onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does
---@field width number? how wide the row is at least inside its edge padding, 140 when nil

-- Makes a whole row of a menu a button, running its action when the row is selected or tapped.
---@class ButtonMenuItem : MenuItem
---@field label Label the row's text, centered in it
---@field onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does
---@field backgroundColor number[]? red, green, blue and alpha the row's code fills it with, nil while it has none
---@overload fun(options: ButtonMenuItemOptions): ButtonMenuItem
local ButtonMenuItem = class(function(self, options)
  assert(options.label ~= nil)
  self.onClick = options.onClick
  self.label = options.label
  self.label.textAlign = "center"
  self.label:refreshFormatting()
  self:setLayoutRule("padding", MenuItem.rowPadding(self.TEXT_PADDING))
  self:setLayoutRule("childAlignment", Layout.CENTER)
  local width = options.width or self.WIDTH
  self:setLayoutRule("sizing", {horizontal = Layout.fit(width + 2 * MenuItem.PADDING)})
  MenuItem.raiseToTouchHeight(self)
  self:addChild(self.label)
end, MenuItem)

ButtonMenuItem.TYPE = "ButtonMenuItem"
ButtonMenuItem.uiStyle = "ButtonMenuItem"
-- how wide a row is at least inside its edge padding
ButtonMenuItem.WIDTH = 140
-- the room the row keeps around its label inside its edge padding
ButtonMenuItem.TEXT_PADDING = 3

---Creates a row that runs the function, showing the text
---@param text string the text to display on the row
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does
---@param width number? how wide the row is at least inside its edge padding, 140 when nil
---@return ButtonMenuItem
function ButtonMenuItem.create(text, replacements, translate, onClick, width)
  return ButtonMenuItem({label = MenuItem.createLabel(text, replacements, translate), onClick = onClick, width = width})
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
