local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local LayoutSolver = require(PATH .. ".LayoutSolver")
local NumberLabel = require(PATH .. ".NumberLabel")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local MatchPlates = require("client.src.graphics.MatchPlates")
local StackLayout = require("client.src.graphics.StackLayout")
local Theme = require("client.src.mods.Theme")

local MEASURING_FONT_SIZE = 100
local HEART_HEIGHT_SHARE = 0.5
local GAP = 2.5
local MOST_DIGITS_WITH_ROOM = 3

---@class HealthNumberOptions : UiElementOptions
---@field stack ClientStack
---@field width number of the part of the plate that it has room in, with the plate's padding
---@field plateHeight number
---@field heartSide "left"|"right"

-- A stack's health on its plate: a small heart at the end and a number as large as it may be.
---@class HealthNumber : UiElement
---@field PLATE_WIDTH_SHARE_BESIDE_NAME number of the width of a plate that its health may have beside a name
---@field stack ClientStack
---@field label NumberLabel
---@field heart ImageContainer
---@field digitCount integer? that the label's width was last set for
---@overload fun(options: HealthNumberOptions): HealthNumber
local HealthNumber = class(
---@param self HealthNumber
---@param options HealthNumberOptions
function(self, options)
  self.stack = options.stack
  local sizes = self:getFittingSizes(options.width, options.plateHeight)
  local heartImage = GAME.theme.images.IMG_heart
  local heartScale = sizes.heartHeight / heartImage:getHeight()
  self.heart = ImageContainer({image = heartImage, scale = heartScale})
  self.label = self:createLabel(sizes.fontSize, options.heartSide)
  self:addChild(self.label)
  self:addChild(self.heart)
  self:setVerticalSizing(Layout.GROW)
  self:setLayoutRule("childGap", GAP * self.stack.gfxScale)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  if options.heartSide == "left" then
    self:moveChild(self.heart, 1)
  end
  self:showHealth()
end, UiElement)

HealthNumber.TYPE = "HealthNumber"
HealthNumber.PLATE_WIDTH_SHARE_BESIDE_NAME = 0.5

---@class HealthNumberSizes
---@field fontSize integer
---@field heartHeight number

-- Returns the largest sizes that a number with room for its digits and its heart fit a part of a plate with
---@param scale number the gfxScale of the stack
---@param width number
---@param plateHeight number
---@return HealthNumberSizes
local function getLargestSizes(scale, width, plateHeight)
  local heart = GAME.theme.images.IMG_heart
  local innerHeight = plateHeight - 2 * MatchPlates.FRAME_EDGE * scale
  local heartHeight = innerHeight * HEART_HEIGHT_SHARE
  local heartWidth = heart:getWidth() * heartHeight / heart:getHeight()
  local digitsWidth = width - 2 * HealthNumber.getPlatePadding(scale) - GAP * scale - heartWidth

  local measuringFont = GAME.theme:getFont(Theme.FONT_NAMES.HEADING, MEASURING_FONT_SIZE)
  local _, _, digitTop, digitBottom = GraphicsUtil.getGlyphInk(measuringFont, "0")
  local fittingHeight = (innerHeight - 2 * scale) / (digitBottom - digitTop)
  local fittingWidth = digitsWidth / (MOST_DIGITS_WITH_ROOM * measuringFont:getWidth("0"))
  return {fontSize = math.floor(MEASURING_FONT_SIZE * math.min(fittingHeight, fittingWidth)), heartHeight = heartHeight}
end

-- Returns the sizes of the number and its heart in a part of a plate, never larger than those of a stack of the usual size
---@param width number
---@param plateHeight number
---@return HealthNumberSizes
function HealthNumber:getFittingSizes(width, plateHeight)
  local sizes = getLargestSizes(self.stack.gfxScale, width, plateHeight)
  local usualWidth, usualHeight = StackLayout.getHealthAreaSize(StackLayout.USUAL_SCALE)
  local usualSizes = getLargestSizes(StackLayout.USUAL_SCALE, usualWidth * HealthNumber.PLATE_WIDTH_SHARE_BESIDE_NAME, usualHeight)
  return {fontSize = math.min(sizes.fontSize, usualSizes.fontSize), heartHeight = math.min(sizes.heartHeight, usualSizes.heartHeight)}
end

-- Returns the room to leave free between the ends of a framed plate and what is written on it
---@param scale number the gfxScale of the stack
---@return number
function HealthNumber.getPlatePadding(scale)
  return (MatchPlates.FRAME_EDGE + GAP) * scale
end

-- Creates the label of the number, which needs no more height than its digits have
---@param fontSize integer
---@param heartSide "left"|"right" which the number is written towards
---@return NumberLabel
function HealthNumber:createLabel(fontSize, heartSide)
  local font = GAME.theme:getFont(Theme.FONT_NAMES.HEADING, fontSize)
  local _, _, digitTop, digitBottom = GraphicsUtil.getGlyphInk(font, "0")
  return NumberLabel({
    text = "",
    translate = false,
    fontSize = fontSize,
    shrinksToFit = true,
    textAlign = heartSide,
    paddingTop = -digitTop,
    paddingBottom = digitBottom - font:getHeight(),
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}
  }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
end

-- Writes the health the stack has now
function HealthNumber:showHealth()
  local text = tostring(math.ceil(self.stack.engine.health))
  if text ~= self.label.text then
    self:fitWidthToDigits(#text)
    self.label:setText(text)
  end
end

-- Makes the room of a number beside its heart the same for any number of as many digits, so that the name beside it stays put
---@param digitCount integer
function HealthNumber:fitWidthToDigits(digitCount)
  if digitCount ~= self.digitCount then
    self.digitCount = digitCount
    local digitWidth = self.label:getFont():getWidth("0")
    local width = math.min(digitCount, MOST_DIGITS_WITH_ROOM) * digitWidth
    self.label:setHorizontalSizing(Layout.fixed(LayoutSolver.toEvenPointsUp(width)))
  end
end

function HealthNumber:updateSelf()
  self:showHealth()
end

return HealthNumber
