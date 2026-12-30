local PATH = (...):gsub('%.[^%.]+$', '')
local Label = require(PATH .. ".Label")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local OUTLINE_SHARE_OF_FONT_SIZE = 0.08

-- A number that is centered by the shapes of its digits, as the room a font leaves around them isn't the same on every side.
---@class NumberLabel : Label
---@overload fun(options: LabelOptions, fontName: ThemeFontName, colorName: ThemeTextColorName): NumberLabel
local NumberLabel = class(
---@param self NumberLabel
function(self)
end, Label)

-- Returns how far the number is drawn from where a label writes it: its digits are in the middle of the height, and of the width
-- if it is aligned to the center
---@return number x
---@return number y
function NumberLabel:getTextShift()
  local font = self.drawable:getFont()
  local screenX, screenY = self:getScreenPos()
  local _, digitMiddleY = GraphicsUtil.getTextInkCenter(font, "0")
  local textY = self.layoutRect.height / 2 - digitMiddleY
  local shiftY = GraphicsUtil.snapToPixel(screenY + textY) - screenY - math.round(self.paddingTop)
  if self.textAlign ~= "center" or self.shownText == "" then
    return 0, shiftY
  end
  local middleX = (self.paddingLeft + self.layoutRect.width - self.paddingRight) / 2
  local textX = middleX - GraphicsUtil.getTextInkCenter(font, self.shownText)
  return GraphicsUtil.snapToPixel(screenX + textX) - screenX - math.round(self:getTextX()), shiftY
end

-- Returns how far the line around the digits reaches from them, less for smaller digits
---@return number
function NumberLabel:getOutlineWidth()
  return self.shownFontSize * OUTLINE_SHARE_OF_FONT_SIZE
end

function NumberLabel:drawSelf()
  love.graphics.push("transform")
  love.graphics.translate(self:getTextShift())
  Label.drawSelf(self)
  love.graphics.pop()
end

return NumberLabel
