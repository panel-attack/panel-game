local Label = require("client.src.ui.Label")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local logger = require("common.lib.logger")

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

testALabelWithAFontNameIsWrittenInThatFontOfTheTheme()
testALabelWithoutAFontNameIsWrittenInTheGlobalFont()
testALabelWithAFontNameFollowsTheLanguagesFont()
