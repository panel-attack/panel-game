local PATH = (...):gsub('%.[^%.]+$', '')
local HealthNumber = require(PATH .. ".HealthNumber")
local Layout = require(PATH .. ".Layout")
local StackPlate = require(PATH .. ".StackPlate")
local class = require("common.lib.class")
local MatchPlates = require("client.src.graphics.MatchPlates")
local StackLayout = require("client.src.graphics.StackLayout")

local NAME_FONT_SIZE = 26
local BOOST_FONT_SIZE = 14

---@class NameAndHealthPlateOptions : StackPlateOptions
---@field stack PlayerStack|ChallengeModePlayerStack

-- One plate below a large stack and its multibar, with its name over its boost and, if it has more than 1, its health
-- at the outer end. It floats there in a parent that covers the canvas, so it is created once the stack has its place.
---@class NameAndHealthPlate : StackPlate
---@field stack PlayerStack|ChallengeModePlayerStack
---@overload fun(options: NameAndHealthPlateOptions): NameAndHealthPlate
local NameAndHealthPlate = class(
---@param self NameAndHealthPlate
---@param options NameAndHealthPlateOptions
function(self, options)
  local shareOfUsualSize = options.stack.gfxScale / StackLayout.USUAL_SCALE
  self:addChild(self:createNameRoom(math.floor(NAME_FONT_SIZE * shareOfUsualSize), math.floor(BOOST_FONT_SIZE * shareOfUsualSize)))
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:placeBelowStack()
end, StackPlate)

NameAndHealthPlate.TYPE = "NameAndHealthPlate"

-- Follows the stack to the place and size it has now
function NameAndHealthPlate:placeBelowStack()
  local stack = self.stack
  local area = StackLayout.getHealthArea(stack)
  local padding = HealthNumber.getPlatePadding(stack.gfxScale)
  self:setFixedSize(area.width, area.height)
  self:setLayoutRule("floating", Layout.floatAt("leftTop", area.x, area.y))
  self:setLayoutRule("padding", {left = padding, right = padding})

  local previousHealthNumber = self.healthNumber
  if previousHealthNumber then
    previousHealthNumber:detach()
  end
  local outerSide = "right"
  if stack.mirror_x == 1 then
    outerSide = "left"
  end
  local healthNumber = HealthNumber({
    stack = stack,
    width = area.width * HealthNumber.PLATE_WIDTH_SHARE_BESIDE_NAME,
    plateHeight = area.height,
    heartSide = outerSide
  })
  self.healthNumber = healthNumber
  self:addChild(healthNumber)
  if outerSide == "left" then
    self:moveChild(healthNumber, 1)
  end
  self:updateSelf()
end

-- Draws the plate below the stack, whose frame can be at an odd place while the layout only has even ones
function NameAndHealthPlate:drawSelf()
  local stack = self.stack
  local area = StackLayout.getHealthArea(stack)
  local screenX, screenY = self:getScreenPos()
  local left, top = area.x - screenX, area.y - screenY
  if self:isShowingHealth() then
    MatchPlates.drawHealthPlate(stack, left, top, area.width, area.height)
  else
    MatchPlates.drawFramedPlate(stack, left, top, area.width, area.height)
  end
end

return NameAndHealthPlate
