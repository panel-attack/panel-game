local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local NumberLabel = require(PATH .. ".NumberLabel")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local PLATE_SIZE_SHARE = 0.86
local FONT_SIZE_SHARE = 0.56
local SIDE_PADDING_SHARE = 0.15
local TEXT_COLOR = {1, 1, 1}
local TEXT_OUTLINE_COLOR = {0, 0, 0, 1}

---@class HiddenAttacksBadgeOptions : UiElementOptions
---@field width number
---@field height number

-- How many attacks on a stack its telegraph has no place for, on a pile of two blank telegraph icons. Hidden while there are none.
---@class HiddenAttacksBadge : UiElement
---@field label NumberLabel over the front icon
---@field plateImage love.Texture? the blank telegraph icon of the character whose attack the badge is in the place of
---@overload fun(options: HiddenAttacksBadgeOptions): HiddenAttacksBadge
local HiddenAttacksBadge = class(
---@param self HiddenAttacksBadge
---@param options HiddenAttacksBadgeOptions
function(self, options)
  self:setFixedSize(options.width, options.height)
  self:setLayoutRule("childAlignment", {x = "left", y = "bottom"})
  local plateWidth, plateHeight = options.width * PLATE_SIZE_SHARE, options.height * PLATE_SIZE_SHARE
  self.label = NumberLabel({
    text = "",
    translate = false,
    fontSize = math.round(plateHeight * FONT_SIZE_SHARE),
    shrinksToFit = true,
    textAlign = "center",
    paddingLeft = plateWidth * SIDE_PADDING_SHARE,
    paddingRight = plateWidth * SIDE_PADDING_SHARE,
    layoutRules = {sizing = Layout.fixedSize(plateWidth, plateHeight)}
  }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  self.label.textColor = TEXT_COLOR
  self.label:setOutlineColor(TEXT_OUTLINE_COLOR)
  self:addChild(self.label)
  self:setVisibility(false)
end, UiElement)

HiddenAttacksBadge.TYPE = "HiddenAttacksBadge"

---@param count integer of the attacks
---@param character Character who sent the attack the badge is in the place of
function HiddenAttacksBadge:showCount(count, character)
  self.plateImage = assert(character.telegraph_garbage_images[1])[6]
  self.label:setText("+" .. count)
  self:setVisibility(true)
end

-- Draws the icon at the top right, then once more in front of it at the bottom left
function HiddenAttacksBadge:drawSelf()
  local image = self.plateImage
  if not image then
    return
  end
  local width, height = self.layoutRect.width, self.layoutRect.height
  local xScale = width * PLATE_SIZE_SHARE / image:getWidth()
  local yScale = height * PLATE_SIZE_SHARE / image:getHeight()
  GraphicsUtil.draw(image, width * (1 - PLATE_SIZE_SHARE), 0, 0, xScale, yScale)
  GraphicsUtil.draw(image, 0, height * (1 - PLATE_SIZE_SHARE), 0, xScale, yScale)
end

return HiddenAttacksBadge
