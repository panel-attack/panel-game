local Label = require("client.src.ui.Label")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local logger = require("common.lib.logger")

local BACKGROUND_GRAY = 0.5

-- Runs the test, putting the player's language back afterwards
local function keepingTheLanguage(test)
  local language = Localization:get_language()
  local ok, err = pcall(test)
  GAME:setLanguage(language)
  if not ok then
    error(err, 0)
  end
end

local function testALabelWithAFontNameIsWrittenInThatFontOfTheTheme()
  local label = Label({text = "Hi", translate = false, fontName = "strong", fontSize = 18})

  assert(label.drawable:getFont() == GAME.theme:getFont("strong", 18), "the label should be written in the theme's strong font")
  assert(label.contentHeight == GAME.theme:getFont("strong", 18):getHeight(), "the label should be as high as a line of the font")
  logger.trace("passed test testALabelWithAFontNameIsWrittenInThatFontOfTheTheme")
end

local function testALabelWithoutAFontNameIsWrittenInTheGlobalFont()
  local label = Label({text = "Hi", translate = false, fontSize = 18})

  assert(label.drawable:getFont() == GraphicsUtil.getGlobalFontWithSize(18), "the label should be written in the global font")
  logger.trace("passed test testALabelWithoutAFontNameIsWrittenInTheGlobalFont")
end

-- A theme font is another font file in a language with its own script, so a label is written again when the language changes,
-- translated or not
local function testALabelWithAFontNameFollowsTheLanguagesFont()
  keepingTheLanguage(function()
    GAME:setLanguage("EN")
    local translated = Label({text = "LANG", fontName = "body", fontSize = 16})
    local untranslated = Label({text = "Hi", translate = false, fontName = "body", fontSize = 16})
    local englishFont = GAME.theme:getFont("body", 16)

    GAME:setLanguage("JP")
    translated:refreshLocalization()
    untranslated:refreshLocalization()

    local japaneseFont = GAME.theme:getFont("body", 16)
    assert(japaneseFont ~= englishFont, "Japanese should have another body font than English")
    assert(translated.drawable:getFont() == japaneseFont, "the translated label should be written in the Japanese body font")
    assert(untranslated.drawable:getFont() == japaneseFont, "the untranslated label should be written in the Japanese body font")
  end)
  logger.trace("passed test testALabelWithAFontNameFollowsTheLanguagesFont")
end

-- Lays the label out, draws it onto a mid gray canvas of its size and returns the pixels
---@param label Label
---@return love.ImageData
local function drawnOnGray(label)
  label:layOut()
  local canvas = love.graphics.newCanvas(label.layoutRect.width, label.layoutRect.height, {dpiscale = 1})
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(BACKGROUND_GRAY, BACKGROUND_GRAY, BACKGROUND_GRAY, 1)
  label:draw()
  love.graphics.pop()
  return GraphicsUtil.readbackTexture(canvas)
end

-- Returns the least and the most red any of the pixels has
---@param pixels love.ImageData
---@return number leastRed
---@return number mostRed
local function redRange(pixels)
  local leastRed, mostRed = 1, 0
  for y = 0, pixels:getHeight() - 1 do
    for x = 0, pixels:getWidth() - 1 do
      local red = pixels:getPixel(x, y)
      leastRed, mostRed = math.min(leastRed, red), math.max(mostRed, red)
    end
  end
  return leastRed, mostRed
end

-- White text drawn once only brightens a gray background; a black shadow under it would darken pixels beside the text
local function testALabelsTextIsDrawnWithoutAShadow()
  local leastRed, mostRed = redRange(drawnOnGray(Label({text = "Hi", translate = false, fontSize = 18})))

  assert(mostRed > 0.9, "the text should be written in white, the brightest pixel has red " .. mostRed)
  assert(leastRed > BACKGROUND_GRAY - 0.01, "no pixel should be darker than the background, the darkest has red " .. leastRed)
  logger.trace("passed test testALabelsTextIsDrawnWithoutAShadow")
end

testALabelWithAFontNameIsWrittenInThatFontOfTheTheme()
testALabelWithoutAFontNameIsWrittenInTheGlobalFont()
testALabelWithAFontNameFollowsTheLanguagesFont()
-- a label needs a window to draw on
if love.graphics.isActive() then
  testALabelsTextIsDrawnWithoutAShadow()
end
