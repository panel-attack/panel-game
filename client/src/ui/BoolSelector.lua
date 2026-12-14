local PATH = (...):gsub('%.[^%.]+$', '')

local ToggleControl = require(PATH .. ".ToggleControl")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local DebugSettings = require("client.src.debug.DebugSettings")

--- A BoolSelector is a UIElement that shows if a setting is on or off and lets you toggle it.
---@class BoolSelector : ToggleControl
---@operator call(ToggleControlOptions): BoolSelector
---@field vertical boolean
---@field circleRadius number
---@field extraDistance number
---@field lengthPadding number
---@field widthPadding number
local BoolSelector = class(function(self, options)
  self.vertical = false
  self.circleRadius = 10
  self.extraDistance = 16
  self.lengthPadding = 2
  self.widthPadding = 2

  self:setFixedSize(self:calculateWidth(), self:calculateHeight())
end,
ToggleControl)

BoolSelector.TYPE = "BoolSelector"

---@return number
function BoolSelector:calculateWidth()
  local width = self.circleRadius * 2 + 2 * self.widthPadding
  if not self.vertical then
    width = width + self.extraDistance
  end
  return width
end

---@return number
function BoolSelector:calculateHeight()
  local height = self.circleRadius * 2 + 2 * self.lengthPadding
  if self.vertical then
    height = height + self.extraDistance
  end
  return height
end

function BoolSelector:drawSelf()
  if DebugSettings.showUIElementBorders() then
    GraphicsUtil.setColor(0, 0, 1, 1)
    GraphicsUtil.drawRectangle("line", 1, 1, self.layoutRect.width - 2, self.layoutRect.height - 2)
    GraphicsUtil.setColor(1, 1, 1, 1)
  end

  local drawX = self.widthPadding
  local drawY = self.lengthPadding
  local drawWidth = self.layoutRect.width - 2 * self.widthPadding
  local drawHeight = self.layoutRect.height - 2 * self.lengthPadding

  local circleX = self.circleRadius
  local circleY = self.circleRadius

  if self.vertical then
    if self.value == false then
      circleY = circleY + self.extraDistance
    end
  else
    if self.value then
      circleX = circleX + self.extraDistance
    end
  end

  if self.value then
    GraphicsUtil.setColor(30/255, 190/255, 67/255, 1)
    GraphicsUtil.drawRectangle("fill", drawX, drawY, drawWidth, drawHeight, nil, nil, nil, nil, self.circleRadius, self.circleRadius)
    GraphicsUtil.setColor(1, 1, 1, 1)
  end

  GraphicsUtil.drawRectangle("line", drawX, drawY, drawWidth, drawHeight, nil, nil, nil, nil, self.circleRadius, self.circleRadius)
  love.graphics.circle("fill", drawX + circleX, drawY + circleY, self.circleRadius)
end

return BoolSelector