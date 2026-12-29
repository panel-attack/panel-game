local LanguageSelectSetupScene = require("client.src.scenes.LanguageSelectSetupScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")

local assertEqual = TestUtils.assertEqual

-- Runs the test on a new language screen without touching the config, the sounds or the navigation stack, putting the player's
-- language back afterwards
---@param testFunction fun(screen: LanguageSelectSetupScene, recording: SceneRecording)
local function withLanguageScreen(testFunction)
  local languageCode = Localization:get_language()
  local configLanguageCode = config.language_code
  local ok, err = pcall(SceneRecorder.run, function(recording)
    testFunction(SceneRecorder.show(LanguageSelectSetupScene({})), recording)
  end)
  config.language_code = configLanguageCode
  GAME:setLanguage(languageCode)
  assert(ok, err)
end

---@param screen LanguageSelectSetupScene
---@param languageCode LanguageCode
local function highlight(screen, languageCode)
  screen.menuRows.menu:setSelectedIndex(tableUtils.indexOf(Localization:get_list_codes(), languageCode))
end

-- A row for each language, named in its own language, at the bottom of the screen under a top bar asking for one
local function testTheRowsNameEachLanguageInItself()
  withLanguageScreen(function(screen)
    local languages = Localization:getLanguages()
    local items = screen.menuRows.menu.menuItems
    assertEqual(#items, #languages, "The rows")
    for i, language in ipairs(languages) do
      assertEqual(items[i].title.text, language.name, "The name of row " .. i)
      assert(not items[i].title.translate, "row " .. i .. "'s name is written as it is")
    end
    assertEqual(screen.menuRows.shown.rowsAlignment, "bottom", "Where the rows sit")
    local topBar = screen.page.topBar
    assertEqual(topBar.heading.text, "Select your language", "The top bar's heading")
    assert(not topBar.backButton.isVisible, "the top bar has no back arrow")
    assertEqual(table.concat(screen:getHintActions(), ","), "open", "The actions the screen offers")
    assert(screen.showsMenuBackground, "the language screen shows the menu background")
  end)
  logger.trace("passed test testTheRowsNameEachLanguageInItself")
end

-- The highlighted language is tried at once, so the screen and the card about its translation show in it
local function testHighlightingALanguageTriesIt()
  withLanguageScreen(function(screen)
    highlight(screen, "FR")
    assertEqual(Localization:get_language(), "FR", "The language tried")
    assert(screen.menuRows.card == screen.card, "the card about the translation shows")
    assertEqual(screen.disclaimer.shownText, loc("translation_disclaimer"), "The card's text, in French")
  end)
  logger.trace("passed test testHighlightingALanguageTriesIt")
end

-- English, the language the game is written in, has no card about its translation
local function testEnglishHasNoCard()
  withLanguageScreen(function(screen)
    highlight(screen, "FR")
    highlight(screen, "EN")
    assertEqual(Localization:get_language(), "EN", "The language tried")
    assert(screen.menuRows.card == nil, "English shows no card")
  end)
  logger.trace("passed test testEnglishHasNoCard")
end

-- Choosing a language keeps it, leaves, and shows every scene left in it
local function testChoosingALanguageKeepsIt()
  withLanguageScreen(function(screen, recording)
    local refreshes = 0
    GAME.navigationStack.scenes = {{refreshLocalization = function()
      refreshes = refreshes + 1
    end}}
    highlight(screen, "FR")
    screen.menuRows.menu.menuItems[tableUtils.indexOf(Localization:get_list_codes(), "FR")]:activate(TestInput.playerSource())
    assertEqual(config.language_code, "FR", "The language kept")
    assertEqual(recording.configWrites, 1, "The times the config was written")
    assertEqual(recording.pops, 1, "The times choosing left")
    assertEqual(refreshes, 1, "The times the scene left was shown in the language")
    assertEqual(recording.sounds[#recording.sounds], "validation", "The sound choosing played")
  end)
  logger.trace("passed test testChoosingALanguageKeepsIt")
end

-- The first run needs a language, so back does nothing and plays no sound
local function testBackDoesNothing()
  withLanguageScreen(function(screen, recording)
    TestInput.dispatchToScene(screen, UIKeyPress.BACK)
    assertEqual(recording.pops, 0, "The times back left")
    assertEqual(#recording.sounds, 0, "The sounds back played")
  end)
  logger.trace("passed test testBackDoesNothing")
end

logger.info("running LanguageSelectSetupTests")
testTheRowsNameEachLanguageInItself()
testHighlightingALanguageTriesIt()
testEnglishHasNoCard()
testChoosingALanguageKeepsIt()
testBackDoesNothing()
