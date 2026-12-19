local MenuCard = require("client.src.ui.MenuCard")
local MenuCardTile = require("client.src.ui.MenuCardTile")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local TEXT_COLOR_NAMES = Theme.TEXT_COLOR_NAMES

-- Returns a card of the width holding the parts, laid out
---@param width number
---@param parts UiElement[]
---@return MenuCard
local function layOutCard(width, parts)
  local card = MenuCard({})
  card:setLayoutRule("sizing", {horizontal = Layout.fixed(width), vertical = Layout.FIT})
  for _, part in ipairs(parts) do
    card:addChild(part)
  end
  card:layOut()
  return card
end

-- A card's parts are 22 from its sides and 18 from its top and bottom, 12 apart
local function aCardsPartsAreInsideItsPadding()
  local first = MenuCard.createHeading({text = "Combo Storm", translate = false})
  local second = MenuCard.createSmallLabel({text = "Garbage Pattern", translate = false})
  local card = layOutCard(392, {first, second})
  local firstX, firstY = first:getPositionRelativeToElement(card)
  local _, secondY = second:getPositionRelativeToElement(card)

  assertEqual(firstX, 22, "The first part's distance from the card's left")
  assertEqual(firstY, 18, "The first part's distance from the card's top")
  assertEqual(secondY, firstY + first.layoutRect.height + 12, "The second part's top, 12 under the first")
  assertEqual(card.layoutRect.height, secondY + second.layoutRect.height + 18, "The card's height, 18 under its last part")
end

-- The heading is in the heading font, the small label in the strong font and accent color, and the description in the body font
-- and subtitle color
local function theCardsTextsAreInTheirFontsAndColors()
  local heading = MenuCard.createHeading({text = "Combo Storm", translate = false})
  local smallLabel = MenuCard.createSmallLabel({text = "Garbage Pattern", translate = false})
  local description = MenuCard.createDescription({text = "Fifty blocks", translate = false})

  assert(heading.fontName == Theme.FONT_NAMES.HEADING and heading.fontSize == 22, "the heading is in the heading font at 22")
  assert(heading.shrinksToFit, "the heading shrinks to fit the card")
  assert(smallLabel.fontName == Theme.FONT_NAMES.STRONG and smallLabel.fontSize == 13, "the small label is in the strong font at 13")
  assert(smallLabel.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.ACCENT), "the small label is in the accent color")
  assert(description.fontName == Theme.FONT_NAMES.BODY and description.fontSize == 17, "the description is in the body font at 17")
  assert(description.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE), "the description is in the subtitle color")
end

-- A description longer than a narrow card's width wraps at it onto more lines
local function aDescriptionWrapsAtTheCardsWidth()
  local text = "Fifty 4 by 1 blocks, one a frame, from 2.5 seconds in and again every 15 seconds."
  local description = MenuCard.createDescription({text = text, translate = false})
  local oneLineHeight = description.layoutRect.height
  local card = layOutCard(300, {description})

  assert(description.layoutRect.width <= 300 - 44, "the description fits inside the card's padding, " .. description.layoutRect.width
         .. " wide")
  assert(description.layoutRect.height > oneLineHeight, "the description wraps onto more lines")
  assertEqual(description.drawable:getWidth() <= description.layoutRect.width, true, "Whether the wrapped lines fit its width")
  assertEqual(card.layoutRect.height, description.layoutRect.height + 36, "The card's height, the wrapped description's")
end

-- A tile's caption is over its value, 12 from its left and 8 from its top, and the tiles of a row share its width 8 apart
local function aTilesCaptionIsOverItsValue()
  local size = MenuCardTile({caption = "Size", value = "4 × 1"})
  local blocks = MenuCardTile({caption = "Blocks", value = "50"})
  local every = MenuCardTile({caption = "Again every", value = "15 s"})
  local row = MenuCard.createTileRow({size, blocks, every})
  layOutCard(392, {row})
  local captionX, captionY = size.captionLabel:getPositionRelativeToElement(size)
  local valueX, valueY = size.valueLabel:getPositionRelativeToElement(size)
  local blocksX = blocks:getPositionRelativeToElement(row)
  local everyX = every:getPositionRelativeToElement(row)

  assert(captionX == 12 and captionY == 8, "the caption is 12 from the tile's left and 8 from its top, at " .. captionX .. ", "
         .. captionY)
  assertEqual(valueX, 12, "The value's distance from the tile's left")
  assertEqual(valueY, captionY + size.captionLabel.layoutRect.height, "The value's top, under the caption")
  assert(size.captionLabel.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE), "the caption is in the subtitle color")
  assert(size.valueLabel.fontName == Theme.FONT_NAMES.HEADING, "the value is in the heading font")
  assertEqual(blocksX, size.layoutRect.width + 8, "The second tile's left, 8 past the first")
  assertEqual(everyX + every.layoutRect.width, row.layoutRect.width, "The last tile's right, the row's")
  assertEqual(row.layoutRect.width, 392 - 44, "The row's width, the card's inside its padding")

  size:setValue("6 × 2")

  assertEqual(size.valueLabel.text, "6 × 2", "The value shown after setting it")
end

-- A card of text, such as a question, is 26 in from its sides and 22 from its top and bottom, its heading in the heading font
-- at 28 and its paragraphs in the body font at 18 and subtitle color, wrapping at its width
local function aCardOfTextIsRoomierWithLargerTexts()
  local heading = MenuCard.createTextHeading({text = "Graphics Problem", translate = false})
  local paragraph = MenuCard.createParagraph({text = "The graphics driver stopped working with Vulkan, so Panel Attack restarted.",
                                              translate = false})
  local card = MenuCard.createForText()
  card:setLayoutRule("sizing", {horizontal = Layout.fixed(366), vertical = Layout.FIT})
  card:addChild(heading)
  card:addChild(paragraph)
  card:layOut()
  local headingX, headingY = heading:getPositionRelativeToElement(card)
  local _, paragraphY = paragraph:getPositionRelativeToElement(card)

  assert(headingX == 26 and headingY == 22, "the heading is 26 from the card's left and 22 from its top, at " .. headingX .. ", "
         .. headingY)
  assertEqual(card.layoutRect.height, paragraphY + paragraph.layoutRect.height + 22, "The card's height, 22 under its last part")
  assert(heading.fontName == Theme.FONT_NAMES.HEADING and heading.fontSize == 28, "the heading is in the heading font at 28")
  assert(heading.shrinksToFit, "the heading shrinks to fit the card")
  assert(paragraph.fontName == Theme.FONT_NAMES.BODY and paragraph.fontSize == 18, "the paragraph is in the body font at 18")
  assert(paragraph.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE), "the paragraph is in the subtitle color")
  assert(paragraph.layoutRect.width <= 366 - 52, "the paragraph wraps inside the card's padding, " .. paragraph.layoutRect.width
         .. " wide")
end

aCardsPartsAreInsideItsPadding()
aCardOfTextIsRoomierWithLargerTexts()
theCardsTextsAreInTheirFontsAndColors()
aDescriptionWrapsAtTheCardsWidth()
aTilesCaptionIsOverItsValue()
