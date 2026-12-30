local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local ImageContainer = require(PATH .. ".ImageContainer")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local HEIGHT = 30
local ICON_SIZE = 24
local GAP_AFTER_ICON = 6
local FONT_SIZE = 20

---@class StatisticsRowOptions : UiElementOptions
---@field icon love.Texture? nil leaves its place empty, as for one the theme doesn't have

-- An icon in front of a number
---@class StatisticsRow : UiElement
---@field label Label
---@overload fun(options: StatisticsRowOptions): StatisticsRow
local StatisticsRow = class(
---@param self StatisticsRow
---@param options StatisticsRowOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(HEIGHT)})
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:setLayoutRule("childGap", GAP_AFTER_ICON)

  local iconBox = UiElement({layoutRules = {sizing = Layout.fixedSize(ICON_SIZE, ICON_SIZE)}})
  if options.icon then
    iconBox:addChild(ImageContainer({
      image = options.icon,
      layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, childAlignment = Layout.CENTER}
    }))
  end
  self:addChild(iconBox)

  self.label = Label.createBody({
    text = "",
    translate = false,
    fontSize = FONT_SIZE,
    shrinksToFit = true,
    layoutRules = {sizing = {horizontal = Layout.GROW}}
  })
  self:addChild(self.label)
end, UiElement)

StatisticsRow.TYPE = "StatisticsRow"

---@param text string|number
function StatisticsRow:setText(text)
  self.label:setText(tostring(text))
end

return StatisticsRow
