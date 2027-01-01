local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local LayoutSolver = require(PATH .. ".LayoutSolver")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

---@class PixelFontLabelOptions : UiElementOptions
---@field text (string|number)?
---@field charSpacing integer?
---@field xScale number?
---@field yScale number?
---@field fontMap PixelFontMap?

local NO_ALIGNMENT = {}

-- Text in a pixel font. It is as large as its text at its scale. With sizing that grows both ways the layout gives it its box, and
-- it writes the text placed in there by its childAlignment, smaller if it wouldn't fit.
---@class PixelFontLabel : UiElement
---@field text string
---@field charSpacing integer
---@field xScale number
---@field yScale number
---@field fontMap PixelFontMap
---@field charDistanceScaled number
---@overload fun(options: PixelFontLabelOptions): PixelFontLabel
local PixelFontLabel = class(
---@param self PixelFontLabel
---@param options PixelFontLabelOptions
function(self, options)
  if options.text then
    self.text = tostring(options.text):upper()
  else
    self.text = ""
  end

  self.charSpacing = options.charSpacing or 2
  self.xScale = options.xScale or 1
  self.yScale = options.yScale or 1
  self.fontMap = options.fontMap or themes[config.theme].fontMaps.pixelFontBlue

  self.charDistanceScaled = (self.fontMap.charWidth + self.charSpacing) * self.xScale

  self:fitSizeToText()
end,
UiElement)

-- Makes the label as large as its text, unless the layout gives it its size
function PixelFontLabel:fitSizeToText()
  if not self:hasGrowingSize() then
    self:setFixedSize(self.text:len() * self.charDistanceScaled, self.fontMap.charHeight * self.yScale)
  end
end

function PixelFontLabel:setText(text)
  if text then
    text = tostring(text):upper()
  else
    text = ""
  end

  self.text = text
  self:fitSizeToText()
end

-- Returns where the text is written in the label, and how much smaller than at its scale
---@return number x
---@return number y
---@return number shrinkage from 0 to 1
function PixelFontLabel:getTextPlacement()
  local width, height = self.layoutRect.width, self.layoutRect.height
  local textWidth, textHeight = self.text:len() * self.charDistanceScaled, self.fontMap.charHeight * self.yScale
  local shrinkage = math.min(1, width / math.max(1, textWidth), height / textHeight)
  local alignment = self.layoutRules.childAlignment or NO_ALIGNMENT
  local x = (width - textWidth * shrinkage) * LayoutSolver.ALIGN_SHARES[alignment.x or "left"]
  local y = (height - textHeight * shrinkage) * LayoutSolver.ALIGN_SHARES[alignment.y or "top"]
  return x, y, shrinkage
end

function PixelFontLabel:drawSelf()
  local x, y, shrinkage = 0, 0, 1
  if self:hasGrowingSize() then
    x, y, shrinkage = self:getTextPlacement()
  end
  for i = 1, self.text:len(), 1 do
    local char = self.text:sub(i, i)
    if char ~= " " then
      local characterX = x + (i - 1) * self.charDistanceScaled * shrinkage

      GraphicsUtil.drawQuad(self.fontMap.atlas, self.fontMap.charToQuad[char], characterX, y, 0, self.xScale * shrinkage,
                            self.yScale * shrinkage)
    end
  end
end

return PixelFontLabel
