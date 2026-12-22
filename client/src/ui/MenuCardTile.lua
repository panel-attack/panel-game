local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local PADDING = {left = 12, right = 12, top = 8, bottom = 8}
local CAPTION_FONT_SIZE = 13
local VALUE_FONT_SIZE = 20

-- Returns a small line of the tile, over or under its value
---@param options LabelTextOptions
---@return Label
local function createSmallLine(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.STRONG
  options.fontSize = CAPTION_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE
  options.shrinksToFit = true
  return Label(options)
end

---@class MenuCardTileOptions : UiElementOptions
---@field caption string localization key of the line naming the value, such as Size
---@field value string the already translated value
---@field detail string? the already translated small line under the value, such as a difficulty's level
---@field centersText boolean? centers the lines in the tile, left aligned if not given

-- One number of a menu card, such as a training pattern's size, its caption over it on a tile drawn from its theme's UI style
-- file.
---@class MenuCardTile : UiElement
---@field captionLabel Label
---@field valueLabel Label
---@field detailLabel Label?
---@overload fun(options: MenuCardTileOptions): MenuCardTile
local MenuCardTile = class(
---@param self MenuCardTile
---@param options MenuCardTileOptions
function(self, options)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", PADDING)
  if options.centersText then
    self:setLayoutRule("childAlignment", Layout.CENTER_HORIZONTALLY)
  end
  self.captionLabel = createSmallLine({text = options.caption})
  self.valueLabel = Label({text = options.value, translate = false, fontName = Theme.FONT_NAMES.HEADING, fontSize = VALUE_FONT_SIZE,
                           textColorName = Theme.TEXT_COLOR_NAMES.NORMAL, shrinksToFit = true})
  self:addChild(self.captionLabel)
  self:addChild(self.valueLabel)
  if options.detail then
    self.detailLabel = createSmallLine({text = options.detail, translate = false})
    self:addChild(self.detailLabel)
  end
end, UIElement)

MenuCardTile.TYPE = "MenuCardTile"
MenuCardTile.uiStyle = "MenuCardTile"
MenuCardTile.NARROW_PADDING = {left = 6, right = 6, top = 8, bottom = 8}

-- Shows the value
---@param value string already translated
function MenuCardTile:setValue(value)
  self.valueLabel:setText(value, nil, false)
end

return MenuCardTile
