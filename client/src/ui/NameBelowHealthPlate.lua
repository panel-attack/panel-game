local PATH = (...):gsub('%.[^%.]+$', '')
local HealthNumber = require(PATH .. ".HealthNumber")
local Layout = require(PATH .. ".Layout")
local StackPlate = require(PATH .. ".StackPlate")
local class = require("common.lib.class")
local MatchPlates = require("client.src.graphics.MatchPlates")

local FONT_HEIGHT_SHARE = 0.8
local BOOST_FONT_HEIGHT_SHARE = 0.7
local NAME_PADDING = 3

---@class NameBelowHealthPlateOptions : StackPlateOptions
---@field match ClientMatch
---@field width number
---@field healthHeight number 0 for no health
---@field nameHeight number 0 for no name
---@field boostHeight number 0 for no boost

-- The health below a small stack, large, and its name over its boost on a plate reaching out from under that, or only those
-- if the stack has only 1 health.
---@class NameBelowHealthPlate : StackPlate
---@field healthHeight number 0 for no health
---@overload fun(options: NameBelowHealthPlateOptions): NameBelowHealthPlate
local NameBelowHealthPlate = class(
---@param self NameBelowHealthPlate
---@param options NameBelowHealthPlateOptions
function(self, options)
  self.healthHeight = options.healthHeight
  self:setLayoutRule("sizing", Layout.fixedSize(options.width, options.healthHeight + options.nameHeight + options.boostHeight))
  self:setLayoutRule("layoutDirection", "topToBottom")
  if options.healthHeight > 0 then
    self.healthNumber = self:createHealthNumber(options.width)
    self:addChild(self.healthNumber)
  end
  if options.nameHeight > 0 then
    local nameRoom = self:createNameRoom(math.floor(options.nameHeight * FONT_HEIGHT_SHARE),
                                         math.floor(options.boostHeight * BOOST_FONT_HEIGHT_SHARE))
    local padding = NAME_PADDING * self.stack.gfxScale
    nameRoom:setLayoutRule("padding", {left = padding, right = padding})
    self:addChild(nameRoom)
  end
  self:updateSelf()
end, StackPlate)

NameBelowHealthPlate.TYPE = "NameBelowHealthPlate"
NameBelowHealthPlate.uiStyle = "BackingPanel"

---@param width number of the plate
---@return HealthNumber
function NameBelowHealthPlate:createHealthNumber(width)
  local healthNumber = HealthNumber({
    stack = self.stack,
    width = width,
    plateHeight = self.healthHeight,
    heartSide = "right",
    isCentered = true
  })
  healthNumber:setVerticalSizing(Layout.fixed(self.healthHeight))
  return healthNumber
end

-- Returns the plate of the name, whose upper end is behind the middle of the one with the health or place
---@return number, number, number, number
function NameBelowHealthPlate:getUIStyleArea()
  local top = 0
  if self:isShowingHealth() or self:isShowingPlaceForHealth() then
    top = self.healthHeight / 2
  end
  return 0, top, self.layoutRect.width, self.layoutRect.height - top
end

-- Draws the plate of the name, and over it the one with the health or place
function NameBelowHealthPlate:drawSelf()
  if self.nameLabel then
    self:drawUIStyle()
  end
  local width = self.layoutRect.width
  if self:isShowingHealth() then
    MatchPlates.drawHealthPlate(self.stack, 0, 0, width, self.healthHeight)
  elseif self:isShowingPlaceForHealth() then
    MatchPlates.drawFramedPlate(self.stack, 0, 0, width, self.healthHeight)
  end
end

return NameBelowHealthPlate
