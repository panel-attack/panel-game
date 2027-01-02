local class = require("common.lib.class")
local ImageContainer = require("client.src.ui.ImageContainer")
local Label = require("client.src.ui.Label")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UiElement = require("client.src.ui.UIElement")

local ICON_HEIGHT_SHARE = 0.85
local ICON_COLOR = {1, 1, 1, 0.8}
local ICON_GAP_SHARE = 0.25
local FIGURE_GAP_SHARE = 0.7
local TEXT_COLOR = {0.84, 0.87, 0.96}

---@param multiplier number
---@return string
local function formatAddedPercentage(multiplier)
  return "+" .. math.round((multiplier - 1) * 100) .. "%"
end

---@class BoostSummaryOptions : UiElementOptions
---@field boost Boost
---@field fontSize integer

-- A boost in small: a heart with how much health it adds, and garbage with how much it adds to attacks
---@class BoostSummary : UiElement
---@field fontSize integer
---@overload fun(options: BoostSummaryOptions): BoostSummary
local BoostSummary = class(
---@param self BoostSummary
---@param options BoostSummaryOptions
function(self, options)
  self.fontSize = options.fontSize
  self:setLayoutRule("childGap", self.fontSize * FIGURE_GAP_SHARE)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local boost = options.boost
  local health = formatAddedPercentage(boost.healthMultiplier)
  if boost.extraHealth then
    health = "+" .. boost.extraHealth
  end
  self:addFigure(GAME.theme.images.IMG_heart, health)
  self:addFigure(GAME.theme.images.IMG_gpm, formatAddedPercentage(boost.attackMultiplier))
end, UiElement)

BoostSummary.TYPE = "BoostSummary"

---@param icon love.Texture
---@param text string
function BoostSummary:addFigure(icon, text)
  local label = Label({
    text = text,
    translate = false,
    fontSize = self.fontSize,
    shrinksToFit = true
  }, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  label.textColor = TEXT_COLOR

  local figure = UiElement({
    layoutRules = {childGap = self.fontSize * ICON_GAP_SHARE, childAlignment = Layout.CENTER_VERTICALLY}
  })
  figure:addChild(ImageContainer({
    image = icon,
    scale = self.fontSize * ICON_HEIGHT_SHARE / icon:getHeight(),
    color = ICON_COLOR
  }))
  figure:addChild(label)
  self:addChild(figure)
end

return BoostSummary
