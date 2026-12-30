local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local PixelFontLabel = require(PATH .. ".PixelFontLabel")
local class = require("common.lib.class")

local PADDING = 6

---@class TimePlateOptions : UiElementOptions
---@field match ClientMatch

-- The time of a match in the theme's time numbers, smaller if they wouldn't fit the plate.
---@class TimePlate : UiElement
---@field match ClientMatch
---@field label PixelFontLabel
---@overload fun(options: TimePlateOptions): TimePlate
local TimePlate = class(
---@param self TimePlate
---@param options TimePlateOptions
function(self, options)
  self.match = options.match
  local theme = themes[config.theme]
  self.label = PixelFontLabel({
    text = self.match:getTimeText(),
    fontMap = theme.fontMaps.time,
    charSpacing = 0,
    xScale = theme.time_Scale,
    yScale = theme.time_Scale,
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, childAlignment = Layout.CENTER}
  })
  self:setLayoutRule("padding", {left = PADDING, right = PADDING})
  self:addChild(self.label)
end, UiElement)

TimePlate.TYPE = "TimePlate"
TimePlate.uiStyle = "BackingPanel"
TimePlate.WIDTH = 170
TimePlate.HEIGHT = 40

-- Writes the match's time as it is now
function TimePlate:updateSelf()
  self.label:setText(self.match:getTimeText())
end

return TimePlate
