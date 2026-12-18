local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local MenuPage = require(PATH .. ".MenuPage")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local PADDING = {left = 22, right = 22, top = 18, bottom = 18}
local CHILD_GAP = 12
local HEADING_FONT_SIZE = 22
local SMALL_LABEL_FONT_SIZE = 13
local DESCRIPTION_FONT_SIZE = 17
local DESCRIPTION_MOST_WIDTH = MenuPage.COLUMN_MOST_WIDTH - PADDING.left - PADDING.right
local TILE_GAP = 8
local TEXT_CARD_PADDING = {left = 26, right = 26, top = 22, bottom = 22}
local TEXT_HEADING_FONT_SIZE = 28
local PARAGRAPH_FONT_SIZE = 18

-- A panel pinned above a menu page's rows showing what the open menu is about, such as a training pattern's picture and
-- numbers, drawn from its theme's UI style file. The screen fills it with what it shows, from the parts made here.
---@class MenuCard : UiElement
---@overload fun(options: UiElementOptions): MenuCard
local MenuCard = class(
---@param self MenuCard
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", CHILD_GAP)
end, UIElement)

MenuCard.TYPE = "MenuCard"
MenuCard.uiStyle = "MenuCard"

-- Returns the name of what the card shows, such as a puzzle, in the theme's heading font, shrinking to fit the card's width
---@param options LabelTextOptions
---@return Label
function MenuCard.createHeading(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.HEADING
  options.fontSize = HEADING_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.NORMAL
  options.shrinksToFit = true
  return Label(options)
end

-- Returns the small line over a heading naming what kind of thing it is, such as Garbage Pattern, in the theme's strong font
-- and accent color
---@param options LabelTextOptions
---@return Label
function MenuCard.createSmallLabel(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.STRONG
  options.fontSize = SMALL_LABEL_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.ACCENT
  return Label(options)
end

-- Returns a description of what the card shows in the theme's body font and subtitle color, wrapping at the card's width
---@param options LabelTextOptions
---@return Label
function MenuCard.createDescription(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.BODY
  options.fontSize = DESCRIPTION_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE
  options.wrapWidth = DESCRIPTION_MOST_WIDTH
  return Label(options)
end

-- Returns a card of text, such as a question or a welcome: 26 in from its sides and 22 from its top and bottom
---@return MenuCard
function MenuCard.createForText()
  local card = MenuCard({})
  card:setLayoutRule("padding", TEXT_CARD_PADDING)
  return card
end

-- Returns the heading of a card of text, such as a welcome, in the theme's heading font at 28, shrinking to fit the card's width
---@param options LabelTextOptions
---@return Label
function MenuCard.createTextHeading(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.HEADING
  options.fontSize = TEXT_HEADING_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.NORMAL
  options.shrinksToFit = true
  return Label(options)
end

-- Returns a label of the text that fills the width of the card it is in and wraps there
---@param options LabelOptions
---@return Label
local function createWrappingAtCardWidth(options)
  options.wrapWidth = math.huge
  local label = Label(options)
  label:setLayoutRule("sizing", {horizontal = Layout.GROW})
  return label
end

-- Returns a paragraph of a card of text in the theme's body font at 18 and subtitle color, wrapping at the card's width
---@param options LabelTextOptions
---@return Label
function MenuCard.createParagraph(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.BODY
  options.fontSize = PARAGRAPH_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE
  return createWrappingAtCardWidth(options)
end

-- Returns a warning in a card of text, such as what not to do with an ID: a paragraph in the theme's strong font and normal color
-- at 18, wrapping at the card's width
---@param options LabelTextOptions
---@return Label
function MenuCard.createWarning(options)
  ---@cast options LabelOptions
  options.fontName = Theme.FONT_NAMES.STRONG
  options.fontSize = PARAGRAPH_FONT_SIZE
  options.textColorName = Theme.TEXT_COLOR_NAMES.NORMAL
  return createWrappingAtCardWidth(options)
end

-- Returns a row holding the tiles side by side, 8 apart, sharing the card's width
---@param tiles MenuCardTile[]
---@return UiElement
function MenuCard.createTileRow(tiles)
  local row = UIElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.FIT}, childGap = TILE_GAP}})
  for _, tile in ipairs(tiles) do
    row:addChild(tile)
  end
  return row
end

return MenuCard
