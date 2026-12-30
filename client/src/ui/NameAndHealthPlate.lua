local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local HealthNumber = require(PATH .. ".HealthNumber")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local MatchPlates = require("client.src.graphics.MatchPlates")
local StackLayout = require("client.src.graphics.StackLayout")
local Theme = require("client.src.mods.Theme")

local NAME_FONT_SIZE = 26

---@class NameAndHealthPlateOptions : UiElementOptions
---@field stack PlayerStack|ChallengeModePlayerStack

-- One plate below a stack of the usual size and its multibar, with its name and, if it has more than 1, its health at the outer
-- end. It floats there in a parent that covers the canvas, so it is created once the stack has its place.
---@class NameAndHealthPlate : UiElement
---@field stack PlayerStack|ChallengeModePlayerStack
---@field nameLabel Label
---@field healthNumber HealthNumber?
---@overload fun(options: NameAndHealthPlateOptions): NameAndHealthPlate
local NameAndHealthPlate = class(
---@param self NameAndHealthPlate
---@param options NameAndHealthPlateOptions
function(self, options)
  self.stack = options.stack
  self.nameLabel = Label({
    text = self.stack.player.name,
    translate = false,
    fontSize = NAME_FONT_SIZE,
    shrinksToFit = true,
    textAlign = "center",
    layoutRules = {sizing = {horizontal = Layout.GROW}}
  }, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  self:addChild(self.nameLabel)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:placeBelowStack()
end, UiElement)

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
    self.healthNumber = nil
  end
  if stack:hasHealthToSpare() then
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
  end
end

-- Dims the name of a stack that is out
function NameAndHealthPlate:updateSelf()
  if self.stack:game_ended() then
    self.nameLabel:setTextColorName(Theme.TEXT_COLOR_NAMES.DIMMED)
  else
    self.nameLabel:setTextColorName(Theme.TEXT_COLOR_NAMES.NORMAL)
  end
end

-- Draws the plate below the stack, whose frame can be at an odd place while the layout only has even ones
function NameAndHealthPlate:drawSelf()
  local stack = self.stack
  local area = StackLayout.getHealthArea(stack)
  local screenX, screenY = self:getScreenPos()
  local left, top = area.x - screenX, area.y - screenY
  if stack:hasHealthToSpare() then
    MatchPlates.drawHealthPlate(stack, left, top, area.width, area.height)
  else
    MatchPlates.drawFramedPlate(stack, left, top, area.width, area.height)
  end
end

return NameAndHealthPlate
