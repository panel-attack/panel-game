local Label = require("client.src.ui.Label")
local Theme = require("client.src.mods.Theme")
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
  local label = Label({
    text = "Hi",
    translate = false,
    fontName = "strong",
    fontSize = 18,
    textColorName = Theme.TEXT_COLOR_NAMES.NORMAL
  })

  assert(label.drawable:getFont() == GAME.theme:getFont("strong", 18), "the label should be written in the theme's strong font")
  assert(label.contentHeight == GAME.theme:getFont("strong", 18):getHeight(), "the label should be as high as a line of the font")
  logger.trace("passed test testALabelWithAFontNameIsWrittenInThatFontOfTheTheme")
end

local function testALabelWithoutAFontNameIsWrittenInTheGlobalFont()
  local label = Label.createBody({text = "Hi", translate = false, fontSize = 18})

  assert(label.drawable:getFont() == GraphicsUtil.getGlobalFontWithSize(18), "the label should be written in the global font")
  logger.trace("passed test testALabelWithoutAFontNameIsWrittenInTheGlobalFont")
end

-- A theme font is another font file in a language with its own script, so a label is written again when the language changes,
-- translated or not
local function testALabelWithAFontNameFollowsTheLanguagesFont()
  keepingTheLanguage(function()
    GAME:setLanguage("EN")
    local translated = Label({
      text = "LANG",
      fontName = "body",
      fontSize = 16,
      textColorName = Theme.TEXT_COLOR_NAMES.NORMAL
    })
    local untranslated = Label({
      text = "Hi",
      translate = false,
      fontName = "body",
      fontSize = 16,
      textColorName = Theme.TEXT_COLOR_NAMES.NORMAL
    })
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

-- Returns the least and the most any of the pixels has of the channel
---@param pixels love.ImageData
---@param channel integer 1 for red, 2 for green, 3 for blue
---@return number least
---@return number most
local function channelRange(pixels, channel)
  local least, most = 1, 0
  for y = 0, pixels:getHeight() - 1 do
    for x = 0, pixels:getWidth() - 1 do
      local value = select(channel, pixels:getPixel(x, y))
      least, most = math.min(least, value), math.max(most, value)
    end
  end
  return least, most
end

-- Asserts the pixels have text written in pure red on the gray background
---@param pixels love.ImageData
local function assertTextIsRed(pixels)
  local _, mostRed = channelRange(pixels, 1)
  local leastGreen = channelRange(pixels, 2)
  assert(mostRed > 0.9 and leastGreen < 0.1,
         "the text should be written in red, the reddest pixel has red " .. mostRed .. " and the least green is " .. leastGreen)
end

-- Draws the label onto a mid gray canvas while the current text colors are a theme's whose dimmed text is pure red, then
-- makes the current theme's colors current again
---@param label Label
---@return love.ImageData
local function drawnOnGrayWithDimmedRed(label)
  local redTheme = Theme("themes/LabelTestTheme", "LabelTestTheme")
  redTheme.textColors = {[Theme.TEXT_COLOR_NAMES.DIMMED] = {1, 0, 0}}
  redTheme:applyTextColors()
  local pixels = drawnOnGray(label)
  GAME.theme:applyTextColors()
  return pixels
end

-- Red text drawn once only reddens a gray background; a black shadow under it would leave pixels beside the text with
-- less red than the background
local function testALabelsTextIsDrawnOnceInItsTextColor()
  local pixels = drawnOnGrayWithDimmedRed(Label.createDimmed({text = "Hi", translate = false, fontSize = 18}))

  assertTextIsRed(pixels)
  local leastRed = channelRange(pixels, 1)
  assert(leastRed > BACKGROUND_GRAY - 0.01, "no pixel should have less red than the background, the least is " .. leastRed)
  logger.trace("passed test testALabelsTextIsDrawnOnceInItsTextColor")
end

local function testALabelWithoutATextColorNameErrors()
  ---@type table a label's options without the textColorName they need
  local options = {text = "Hi", translate = false}

  local ok, err = pcall(Label, options)

  assert(not ok and tostring(err):find("textColorName", 1, true),
         "a label without a textColorName should be refused, got: " .. tostring(err))
  logger.trace("passed test testALabelWithoutATextColorNameErrors")
end

local function testABodyLabelIsInTheNormalTextColorAndADimmedOneInTheDimmedColor()
  local body = Label.createBody({text = "Hi", translate = false})
  local dimmed = Label.createDimmed({text = "Hi", translate = false})

  assert(body.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "a body label should be in the normal text color")
  assert(dimmed.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.DIMMED), "a dimmed label should be in the dimmed text color")
  logger.trace("passed test testABodyLabelIsInTheNormalTextColorAndADimmedOneInTheDimmedColor")
end

local function testSettingALabelsTextColorNameWritesItInThatColor()
  local label = Label.createBody({text = "Hi", translate = false})

  label:setTextColorName(Theme.TEXT_COLOR_NAMES.HIGHLIGHTED)

  assert(label.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.HIGHLIGHTED), "the label should be in the highlighted color")
  logger.trace("passed test testSettingALabelsTextColorNameWritesItInThatColor")
end

-- A menu sets a label's text each frame, so setting the text it already shows, without replacements, makes it no new text
local function testSettingTheTextALabelShowsKeepsItsText()
  local label = Label.createBody({text = "back"})
  local drawable = label.drawable

  label:setText("back")

  assert(label.drawable == drawable, "setting the text the label shows should keep its text")
  logger.trace("passed test testSettingTheTextALabelShowsKeepsItsText")
end

-- A label holds the theme's table of its text color, so it is drawn in the color of the theme that becomes current
local function testALabelIsDrawnInTheTextColorOfTheThemeThatBecomesCurrent()
  local label = Label.createDimmed({text = "Hi", translate = false, fontSize = 18})

  local pixels = drawnOnGrayWithDimmedRed(label)

  assertTextIsRed(pixels)
  logger.trace("passed test testALabelIsDrawnInTheTextColorOfTheThemeThatBecomesCurrent")
end

testALabelWithAFontNameIsWrittenInThatFontOfTheTheme()
testALabelWithoutAFontNameIsWrittenInTheGlobalFont()
testALabelWithAFontNameFollowsTheLanguagesFont()
testALabelWithoutATextColorNameErrors()
testABodyLabelIsInTheNormalTextColorAndADimmedOneInTheDimmedColor()
testSettingALabelsTextColorNameWritesItInThatColor()
testSettingTheTextALabelShowsKeepsItsText()
-- a label needs a window to draw on
if love.graphics.isActive() then
  testALabelsTextIsDrawnOnceInItsTextColor()
  testALabelIsDrawnInTheTextColorOfTheThemeThatBecomesCurrent()
end
