local PATH = (...):gsub('%.[^%.]+$', '')
local SliderControl = require(PATH .. ".SliderControl")
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")

local BAR_WIDTH = 130
local BAR_LEAST_WIDTH = 72
local BAR_HEIGHT = 10
-- the room between the amount and the track
local AMOUNT_GAP = 18
local AMOUNT_FONT_SIZE = 18
local TOUCH_MARGIN = 12

-- Draws the track of a menu slider from its theme's UI style file.
---@class MenuSliderBar : UiElement
local MenuSliderBar = class(function(self, options)
end, UiElement)
MenuSliderBar.TYPE = "MenuSliderBar"
MenuSliderBar.uiStyle = "MenuSliderBar"

---@return number # the track's width where the row has room
---@return number # the narrowest a row too narrow for it shrinks the track to
function MenuSliderBar:measureContentWidth()
  return BAR_WIDTH, BAR_LEAST_WIDTH
end

-- Draws the part of a menu slider's track filled up to its value, and the knob at its end, from its theme's UI style file. It
-- covers the whole track, whose width the row decides, and draws its style file only as wide as the filled part.
---@class MenuSliderFill : UiElement
---@field filledFraction number how much of the track is filled, from 0 to 1
local MenuSliderFill = class(function(self, options)
  self.filledFraction = 0
end, UiElement)
MenuSliderFill.TYPE = "MenuSliderFill"
MenuSliderFill.uiStyle = "MenuSliderFill"

---@return number # the width of the filled part of the track
function MenuSliderFill:getFilledWidth()
  return self.filledFraction * self.layoutRect.width
end

-- Fills the fraction of the track
---@param filledFraction number from 0 to 1
function MenuSliderFill:setFilledFraction(filledFraction)
  self.filledFraction = filledFraction
  self:fitStyleToFilledPart()
end

-- Gives the style file the filled part's size, where the layout and its update give it the whole track's
function MenuSliderFill:fitStyleToFilledPart()
  local loadedUIStyle = self.loadedUIStyle
  if loadedUIStyle then
    loadedUIStyle:resize(self:getFilledWidth(), self.layoutRect.height)
  end
end

function MenuSliderFill:onResize()
  self:fitStyleToFilledPart()
end

---@param dt number
function MenuSliderFill:updateUIStyle(dt)
  UiElement.updateUIStyle(self, dt)
  self:fitStyleToFilledPart()
end

-- Sets an amount at the right of a menu row by filling a track up to it, with the amount written out before the track.
---@class MenuSlider : SliderControl
---@field amount Label the value written out, left of the track
---@field bar MenuSliderBar the track
---@field fill MenuSliderFill the part of the track filled up to the value
---@overload fun(options: SliderControlOptions): MenuSlider
local MenuSlider = class(
---@param self MenuSlider
---@param options SliderControlOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.FIT})
  self.touchMargin = TOUCH_MARGIN
  self:setLayoutRule("childGap", AMOUNT_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.amount = Label({text = self.formatValue(self.value), translate = false, fontSize = AMOUNT_FONT_SIZE},
                      Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  self.bar = MenuSliderBar({layoutRules = {sizing = {horizontal = Layout.FIT, vertical = Layout.fixed(BAR_HEIGHT)}}})
  self.fill = MenuSliderFill({layoutRules = {floating = Layout.OUT_OF_FLOW, sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}})
  self.bar:addChild(self.fill)
  self:addChild(self.amount)
  self:addChild(self.bar)
  self:showValue()
end, SliderControl)

MenuSlider.TYPE = "MenuSlider"

-- Writes out the value and fills the track up to it
function MenuSlider:showValue()
  self.amount:setText(self.formatValue(self.value), nil, false)
  local range = self.max - self.min
  local filledFraction = range > 0 and (self.value - self.min) / range or 0
  self.fill:setFilledFraction(filledFraction)
end

-- Returns the value of the point of the track at the screen's x, the nearest end's left or right of the track
---@param x number
---@return number value
function MenuSlider:getValueForPos(x)
  local barX = self.bar:getScreenPos()
  return self:getBoundedValue(self.min + (x - barX) / self.bar.layoutRect.width * (self.max - self.min))
end

-- Writes the amount in the subtitle color, or the normal text color while the selection is on the slider's row
---@param isRowSelected boolean
function MenuSlider:applyRowSelectionColors(isRowSelected)
  local colorName = isRowSelected and Theme.TEXT_COLOR_NAMES.NORMAL or Theme.TEXT_COLOR_NAMES.SUBTITLE
  self.amount:setTextColorName(colorName)
end

return MenuSlider
