local PATH = (...):gsub('%.[^%.]+$', '')
local Slider = require(PATH .. ".Slider")
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")

local BAR_WIDTH = 130
local BAR_HEIGHT = 10
-- the room between the amount and the track
local AMOUNT_GAP = 18
local AMOUNT_FONT_SIZE = 18

-- Draws the track of a menu slider from its theme's UI style file.
---@class MenuSliderBar : UiElement
local MenuSliderBar = class(function(self, options)
end, UiElement)
MenuSliderBar.TYPE = "MenuSliderBar"
MenuSliderBar.uiStyle = "MenuSliderBar"

-- Draws the part of a menu slider's track filled up to its value, and the knob at its end, from its theme's UI style file.
---@class MenuSliderFill : UiElement
local MenuSliderFill = class(function(self, options)
end, UiElement)
MenuSliderFill.TYPE = "MenuSliderFill"
MenuSliderFill.uiStyle = "MenuSliderFill"

-- Sets an amount at the right of a menu row by filling a track up to it, with the amount written out before the track.
---@class MenuSlider : Slider
---@field amount Label the value written out, left of the track
---@field bar MenuSliderBar the track
---@field fill MenuSliderFill the part of the track filled up to the value
---@overload fun(options: SliderOptions): MenuSlider
local MenuSlider = class(
---@param self MenuSlider
---@param options SliderOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.FIT})
  self:setLayoutRule("childGap", AMOUNT_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.amount = Label({text = tostring(self.value), translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = AMOUNT_FONT_SIZE,
                       textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
  self.bar = MenuSliderBar({layoutRules = {sizing = Layout.fixedSize(BAR_WIDTH, BAR_HEIGHT)}})
  self.fill = MenuSliderFill({})
  self.bar:addChild(self.fill)
  self:addChild(self.amount)
  self:addChild(self.bar)
  self:showValue()
end, Slider)

MenuSlider.TYPE = "MenuSlider"
-- its parts draw it, in place of the bar, handle and texts a slider draws
MenuSlider.drawSelf = UiElement.drawSelf

-- Writes out the value and fills the track up to it
function MenuSlider:showValue()
  self.amount:setText(tostring(self.value), nil, false)
  local range = self.max - self.min
  local filledFraction = range > 0 and (self.value - self.min) / range or 0
  self.fill:setFixedSize(filledFraction * BAR_WIDTH, BAR_HEIGHT)
end

-- Returns the value of the point of the track at the screen's x, the nearest end's left or right of the track
---@param x number
---@return number value
function MenuSlider:getValueForPos(x)
  local barX = self.bar:getScreenPos()
  return self:getBoundedValue(self.min + (x - barX) / BAR_WIDTH * (self.max - self.min))
end

---@param newValue number
---@param committed boolean? if the callback should get executed
function MenuSlider:setValue(newValue, committed)
  Slider.setValue(self, newValue, committed)
  self:showValue()
end

-- Writes the amount in the subtitle color, or the normal text color while the selection is on the slider's row
---@param isRowSelected boolean
function MenuSlider:colorForRowSelection(isRowSelected)
  local colorName = isRowSelected and Theme.TEXT_COLOR_NAMES.NORMAL or Theme.TEXT_COLOR_NAMES.SUBTITLE
  self.amount:setTextColorName(colorName)
end

return MenuSlider
