local inputManager = require("client.src.inputManager")
local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local touchHandler = require("client.src.ui.touchHandler")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- Runs the test with the element at the size on top of everything at 0, 100, taking it away and letting go of the touch
-- afterwards
---@param element UiElement
---@param width number
---@param height number
---@param test fun()
local function withPlaced(element, width, height, test)
  element:setLayoutRule("sizing", Layout.fixedSize(width, height))
  element:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 100))
  GAME.uiRoot:addChild(element)
  GAME.uiRoot:layOut()
  local ok, err = pcall(test)
  touchHandler:release(0, 0)
  element:detach()
  if not ok then
    error(err, 0)
  end
end

-- Runs the test with the device type and configuration used last set, putting the ones before back afterwards
---@param deviceType InputDeviceType
---@param configurationIndex integer? the slot of the configuration used last
---@param test fun()
local function withLastDevice(deviceType, configurationIndex, test)
  local oldType, oldIndex = inputManager.lastDeviceType, inputManager.lastConfigurationIndex
  inputManager.lastDeviceType, inputManager.lastConfigurationIndex = deviceType, configurationIndex
  local ok, err = pcall(test)
  inputManager.lastDeviceType, inputManager.lastConfigurationIndex = oldType, oldIndex
  if not ok then
    error(err, 0)
  end
end

local TEST_CONTROLLER = "hintTestGuid:1:"

-- Runs the test with the first configuration's swap keys bound to the bindings, putting its keys back afterwards
---@param swap1 string
---@param swap2 string
---@param test fun(configuration: InputConfiguration)
local function withSwapsBound(swap1, swap2, test)
  local configuration = inputManager.inputConfigurations[1]
  local oldSwap1, oldSwap2 = configuration.Swap1, configuration.Swap2
  configuration.Swap1, configuration.Swap2 = swap1, swap2
  inputManager:updateKeyMaps()
  local ok, err = pcall(test, configuration)
  configuration.Swap1, configuration.Swap2 = oldSwap1, oldSwap2
  inputManager:updateKeyMaps()
  if not ok then
    error(err, 0)
  end
end

-- Returns the rect of the element on the screen
---@param element UiElement
---@return number x, number y, number width, number height
local function screenRect(element)
  local x, y = element:getScreenPos()
  return x, y, element.layoutRect.width, element.layoutRect.height
end

-- Taps the middle of the element
---@param element UiElement
local function tapMiddle(element)
  local x, y, width, height = screenRect(element)
  touchHandler:touch(x + width / 2, y + height / 2)
  touchHandler:release(x + width / 2, y + height / 2)
end

-- A scene offering the actions it is given, for the hint bar over it to name
---@class TestHintedScene : Scene
---@field actions HintAction[]
---@overload fun(actions: HintAction[]): TestHintedScene
local HintedScene = class(
---@param self TestHintedScene
---@param actions HintAction[]
function(self, actions)
  self.actions = actions
end, Scene)

HintedScene.name = "TestHintedScene"

---@return HintAction[]
function HintedScene:getHintActions()
  return self.actions
end

-- Returns a navigation stack showing a scene that offers the actions, and the stack's hint bar naming them
---@param actions HintAction[]
---@return NavigationStack stack, HintBar bar
local function hintsOver(actions)
  local stack = NavigationStack({})
  stack:push(HintedScene(actions))
  return stack, stack.hintBar
end

---@return NavigationStack stack, HintBar bar # a navigation stack whose hint bar names back and open
local function backAndOpenHints()
  return hintsOver({"back", "open"})
end

local function testARoundIconButtonShowsItsIconInsideIt()
  local button = ui.RoundIconButton({image = GAME.theme:loadMenuImage("icons/back")})
  withPlaced(button, 46, 46, function()
    local buttonX, buttonY = screenRect(button)
    local iconX, iconY, iconWidth, iconHeight = screenRect(button.imageContainer)
    assert(iconX == buttonX + 12 and iconY == buttonY + 12, "the icon is 12 inside the button")
    assert(iconWidth == 22 and iconHeight == 22, "the icon is 22 wide and high, got " .. iconWidth .. "x" .. iconHeight)
    assert(button.imageContainer.color == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE), "the icon is in the subtitle color")
  end)
  logger.trace("passed test testARoundIconButtonShowsItsIconInsideIt")
end

local function testTappingARoundIconButtonClicksIt()
  local clicks = 0
  local button = ui.RoundIconButton({image = GAME.theme:loadMenuImage("icons/back"), onClick = function()
    clicks = clicks + 1
  end})
  withPlaced(button, 46, 46, function()
    tapMiddle(button)
  end)
  assertEqual(clicks, 1, "The button's clicks")
  logger.trace("passed test testTappingARoundIconButtonClicksIt")
end

local PILL_PADDING = 20
local PILL_PADDING_RIGHT = 22

local function testTheTopBarAtHomeShowsTheGameName()
  local bar = ui.TopBar({})
  withPlaced(bar, 1200, 52, function()
    assert(bar.heading.text == "Panel Attack", "the heading is the game's name")
    assert(not bar.backButton.isVisible, "home has nowhere to go back to")
    assert(not bar.crumb.isVisible, "home has no menus above it")
    assertEqual(screenRect(bar.pathRow), 0, "The left of the heading's pill, the bar's")
    assertEqual(screenRect(bar.heading), PILL_PADDING, "The heading's left, inside its pill")
  end)
  logger.trace("passed test testTheTopBarAtHomeShowsTheGameName")
end

local function testOneMenuDownTheTopBarShowsTheBackArrowAndHeading()
  local bar = ui.TopBar({})
  bar:setPath({}, "Options", true)
  withPlaced(bar, 1200, 52, function()
    assert(bar.heading.text == "Options" and not bar.heading.translate, "the heading is the menu's title, already translated")
    assert(bar.backButton.isVisible, "the back arrow shows below home")
    assert(not bar.crumb.isVisible, "a menu below home has only home above it")
    assertEqual(screenRect(bar.backButton), 0, "The back arrow's left, the bar's")
    assertEqual(screenRect(bar.pathRow), 46 + 14, "The left of the heading's pill, 14 after the back arrow")
    assertEqual(screenRect(bar.heading), 46 + 14 + PILL_PADDING, "The heading's left, inside its pill")
  end)
  logger.trace("passed test testOneMenuDownTheTopBarShowsTheBackArrowAndHeading")
end

local function testDeeperTheTopBarShowsTheMenusAboveAsACrumb()
  local bar = ui.TopBar({})
  bar:setPath({"Options"}, "General", true)
  withPlaced(bar, 1200, 52, function()
    assert(bar.crumb.isVisible, "the crumb shows the menus above")
    assertEqual(bar.crumb.text, "Options  ›", "The crumb")
    assertEqual(bar.heading.text, "General", "The heading")
    local crumbX, _, crumbWidth = screenRect(bar.crumb)
    assertEqual(crumbX, 46 + 14 + PILL_PADDING, "The crumb's left, inside the pill 14 after the back arrow")
    assertEqual(screenRect(bar.heading), crumbX + crumbWidth + 10, "The heading's left, 10 after the crumb")
  end)
  logger.trace("passed test testDeeperTheTopBarShowsTheMenusAboveAsACrumb")
end

-- A path too long for a narrow bar shrinks its crumb and heading to fit inside the pill, never past the bar's right
local function testALongPathShrinksToFitTheBar()
  local bar = ui.TopBar({})
  bar:setPath({"Challenge"}, "Stormy (Very Hard)", true)
  withPlaced(bar, 366, 46, function()
    local pillX, _, pillWidth = screenRect(bar.pathRow)
    local headingX, _, headingWidth = screenRect(bar.heading)
    assert(pillX + pillWidth <= 366 + 2, "the pill ends inside the bar, at " .. pillX + pillWidth)
    assert(headingX + headingWidth <= pillX + pillWidth - PILL_PADDING_RIGHT, "the heading ends inside the pill's padding")
    assert(bar.heading.shownFontSize < 30, "the heading is written smaller")
    assertEqual(bar.heading.shownText, "Stormy (Very Hard)", "The shrunk heading's text, never cut short")
  end)
  logger.trace("passed test testALongPathShrinksToFitTheBar")
end

-- The crumb names at most two menus
local function testTheCrumbNamesAtMostTwoMenus()
  local bar = ui.TopBar({})
  bar:setPath({"Replays", "Browse by Folder"}, "v049", true)
  assertEqual(bar.crumb.text, "Replays  ›  Browse by Folder  ›", "The crumb")
  local ok = pcall(bar.setPath, bar, {"A", "B", "C"}, "D", true)
  assert(not ok, "a crumb of three menus is refused")
  logger.trace("passed test testTheCrumbNamesAtMostTwoMenus")
end

-- A first-run screen names itself but has nowhere to go back to
local function testTheTopBarCanNameAMenuWithoutABackArrow()
  local bar = ui.TopBar({})
  bar:setPath({}, "Select your language", false)
  withPlaced(bar, 1200, 52, function()
    assertEqual(bar.heading.text, "Select your language", "The heading")
    assert(not bar.backButton.isVisible, "there is no back arrow")
    assert(not bar.crumb.isVisible, "nothing is above the menu")
    assertEqual(screenRect(bar.pathRow), 0, "The left of the heading's pill, the bar's")
  end)
  logger.trace("passed test testTheTopBarCanNameAMenuWithoutABackArrow")
end

local function testTheTopBarCentersItsPartsDownIt()
  local bar = ui.TopBar({})
  bar:setPath({"Options"}, "General", true)
  withPlaced(bar, 1200, 52, function()
    local barCenter = 100 + 26
    assertEqual(bar.pathRow.layoutRect.height, bar.backButton.layoutRect.height, "The pill's height, the back arrow's")
    for _, part in ipairs({bar.backButton, bar.pathRow, bar.crumb, bar.heading}) do
      local _, y, _, height = screenRect(part)
      local center = y + height / 2
      assert(math.abs(center - barCenter) <= 1, "the part is centered at " .. center .. ", not within a point of " .. barCenter)
    end
  end)
  logger.trace("passed test testTheTopBarCentersItsPartsDownIt")
end

local function testTappingTheTopBarsBackArrowGoesBack()
  local backs = 0
  local bar = ui.TopBar({onBack = function()
    backs = backs + 1
  end})
  bar:setPath({}, "Options", true)
  withPlaced(bar, 1200, 52, function()
    tapMiddle(bar.backButton)
  end)
  assertEqual(backs, 1, "The backs")
  logger.trace("passed test testTappingTheTopBarsBackArrowGoesBack")
end

-- Presses and releases the key, then updates twice so later tests don't find it down
---@param key string
local function tapKey(key)
  inputManager:keyPressed(key, key, false)
  inputManager:keyReleased(key, key)
  inputManager:update(1 / 60)
  inputManager:update(1 / 60)
end

local function testTheDeviceAndConfigurationUsedLastAreKnown()
  withLastDevice(nil, nil, function()
    inputManager:mouseMoved(10, 10)
    assertEqual(inputManager.lastDeviceType, "touch", "The device used last after moving the mouse")
    tapKey("f13")
    assertEqual(inputManager.lastDeviceType, "keyboard", "The device used last after pressing a key")
  end)
  withLastDevice(nil, nil, function()
    withSwapsBound("f14", "f15", function()
      tapKey("f14")
      assertEqual(inputManager.lastConfigurationIndex, 1, "The configuration used last after pressing a key it binds")
      tapKey("f13")
      assertEqual(inputManager.lastConfigurationIndex, 1, "The configuration used last after pressing a key none binds")
    end)
  end)
  withSwapsBound(TEST_CONTROLLER .. "3", TEST_CONTROLLER .. "4", function()
    assertEqual(inputManager:findConfigurationIndexOf(TEST_CONTROLLER .. "9"), 1,
                "The configuration of a button of a controller it binds buttons of")
    assert(inputManager:findConfigurationIndexOf("hintTestUnconfiguredGuid:1:3") == nil, "a controller no configuration binds has none")
  end)
  logger.trace("passed test testTheDeviceAndConfigurationUsedLastAreKnown")
end

-- A key of a phone's keyboard, opened by touching a field, is still the touch's, so the hint bar doesn't show the keys of a keyboard
-- the player doesn't have
local function testAnOnScreenKeyboardsKeysLeaveTouchTheDeviceUsedLast()
  local hasScreenKeyboard, hasTextInput = love.keyboard.hasScreenKeyboard, love.keyboard.hasTextInput
  local isTyping = true
  love.keyboard.hasScreenKeyboard = function()
    return true
  end
  love.keyboard.hasTextInput = function()
    return isTyping
  end
  local typeWhileTyping, typeAfterTyping
  withLastDevice("touch", nil, function()
    tapKey("f13")
    typeWhileTyping = inputManager.lastDeviceType
    isTyping = false
    tapKey("f13")
    typeAfterTyping = inputManager.lastDeviceType
  end)
  love.keyboard.hasScreenKeyboard, love.keyboard.hasTextInput = hasScreenKeyboard, hasTextInput
  assertEqual(typeWhileTyping, "touch", "The device used last after a key while typing")
  assertEqual(typeAfterTyping, "keyboard", "The device used last after a key while not typing")
  logger.trace("passed test testAnOnScreenKeyboardsKeysLeaveTouchTheDeviceUsedLast")
end

local function testTheHintBarNamesTheKeyboardsKeys()
  local stack, bar = backAndOpenHints()
  withLastDevice("keyboard", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      assertEqual(bar.hints[1].glyphs[1].label.text, "Esc", "The back key")
      assertEqual(bar.hints[2].glyphs[1].label.text, "Enter", "The open key")
      assertEqual(bar.hints[1].glyphs[1]:getCurrentDrawState(), "keycap", "The draw state of a keyboard's button")
      assert(bar.hints[1].label.text == "back" and bar.hints[2].label.text == "menu_open", "each button is named by its action")
    end)
  end)
  withLastDevice(nil, nil, function()
    bar:update(0)
    assertEqual(bar.hints[1].glyphs[1].label.text, "Esc", "The back key before any device is used")
  end)
  logger.trace("passed test testTheHintBarNamesTheKeyboardsKeys")
end

local function testTheHintBarNamesTheKeysTheKeyboardsConfigurationBinds()
  local stack, bar = backAndOpenHints()
  withSwapsBound("z", "x", function()
    withLastDevice("keyboard", 1, function()
      withPlaced(stack, 1280, 48, function()
        bar:update(0)
        assertEqual(bar.hints[1].glyphs[1].label.text, "x", "The back key, the configuration's Swap2")
        assertEqual(bar.hints[2].glyphs[1].label.text, "z", "The open key, the configuration's Swap1")
        assertEqual(bar.hints[1].glyphs[1]:getCurrentDrawState(), "keycap", "The draw state of a configured key")
        assert(bar.hints[1].glyphs[1].label.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.KEY_BINDING),
               "a key's name is in the key binding color")
      end)
    end)
  end)
  logger.trace("passed test testTheHintBarNamesTheKeysTheKeyboardsConfigurationBinds")
end

local function testTheHintBarNamesTheButtonsTheControllersConfigurationBinds()
  local stack, bar = backAndOpenHints()
  withSwapsBound(TEST_CONTROLLER .. "3", TEST_CONTROLLER .. "4", function(configuration)
    withLastDevice("controller", 1, function()
      withPlaced(stack, 1280, 48, function()
        bar:update(0)
        assertEqual(bar.hints[1].glyphs[1].label.text, "4", "The back button, the configuration's Swap2")
        assertEqual(bar.hints[2].glyphs[1].label.text, "3", "The open button, the configuration's Swap1")
        assertEqual(bar.hints[1].glyphs[1]:getCurrentDrawState(), "controllerButton", "The draw state of a controller's button")
        assert(bar.hints[1].glyphs[1].label.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL),
               "a controller button's name is in the normal color")
        configuration.Swap1 = TEST_CONTROLLER .. "5"
        bar:update(0)
        assertEqual(bar.hints[2].glyphs[1].label.text, "5", "The open button after binding Swap1 again")
      end)
    end)
  end)
  logger.trace("passed test testTheHintBarNamesTheButtonsTheControllersConfigurationBinds")
end

local function testTheHintBarHidesForAControllerWithoutAConfiguration()
  local stack, bar = backAndOpenHints()
  withLastDevice("controller", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      assertEqual(bar:getCurrentDrawState(), "hidden", "The draw state for a controller no configuration binds")
    end)
  end)
  logger.trace("passed test testTheHintBarHidesForAControllerWithoutAConfiguration")
end

local function testTheHintBarsLastHintEndsShortOfItsRight()
  local stack, bar = backAndOpenHints()
  withLastDevice("keyboard", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      GAME.uiRoot:layOut()
      local labelX, _, labelWidth = screenRect(bar.hints[2].label)
      assertEqual(labelX + labelWidth, 1280 - 36, "The last hint's right, 36 short of the bar's")
      local glyphX, _, glyphWidth = screenRect(bar.hints[2].glyphs[1])
      assertEqual(glyphX + glyphWidth + 8, labelX, "The name's left, 8 after its button")
      local firstX, _, firstWidth = screenRect(bar.hints[1].label)
      assertEqual(firstX + firstWidth + 24, glyphX, "The second hint's left, 24 after the first")
    end)
  end)
  logger.trace("passed test testTheHintBarsLastHintEndsShortOfItsRight")
end

local function testAHintsButtonIsAtLeastRound()
  local stack, bar = backAndOpenHints()
  withSwapsBound(TEST_CONTROLLER .. "3", TEST_CONTROLLER .. "4", function()
    withLastDevice("controller", 1, function()
      withPlaced(stack, 1280, 48, function()
        bar:update(0)
        GAME.uiRoot:layOut()
        local _, _, width, height = screenRect(bar.hints[1].glyphs[1])
        assert(width == 28 and height == 28, "a one letter button is round, got " .. width .. "x" .. height)
      end)
    end)
  end)
  withLastDevice("keyboard", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      GAME.uiRoot:layOut()
      local glyph = bar.hints[2].glyphs[1]
      local font = GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 14)
      assertEqual(glyph.layoutRect.width, glyph.label.layoutRect.width + 14, "The key's width, its name and 7 either side")
      assert(glyph.label.layoutRect.width >= font:getWidth("Enter"), "the key's name is as wide as its text")
    end)
  end)
  logger.trace("passed test testAHintsButtonIsAtLeastRound")
end

local function testTheHintBarHidesForTouch()
  local stack, bar = backAndOpenHints()
  withLastDevice("touch", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      assertEqual(bar:getCurrentDrawState(), "hidden", "The draw state for touch")
      assert(not bar.hints[1].isVisible and not bar.hints[2].isVisible, "no hint is drawn")
    end)
  end)
  withLastDevice("keyboard", nil, function()
    bar:update(0)
    assert(bar:getCurrentDrawState() == "default" and bar.hints[1].isVisible, "the bar comes back for a keyboard")
  end)
  logger.trace("passed test testTheHintBarHidesForTouch")
end

local function testTheHintBarIsDrawnForTheDeviceOnTheFrameItChanges()
  local stack, bar = backAndOpenHints()
  withPlaced(stack, 1280, 48, function()
    withLastDevice("keyboard", nil, function()
      bar:update(0)
    end)
    withLastDevice("touch", nil, function()
      bar:update(0)
      assertEqual(assert(bar.loadedUIStyle).state, "hidden", "The drawn state on the frame touch is used")
    end)
    withLastDevice("keyboard", nil, function()
      bar:update(0)
      assertEqual(assert(bar.loadedUIStyle).state, "default", "The drawn state on the frame a keyboard is used again")
    end)
  end)
  logger.trace("passed test testTheHintBarIsDrawnForTheDeviceOnTheFrameItChanges")
end

-- The tab hint names the keys for the previous and the next tab, and shows only while a configuration binds them
local function testTheTabHintNamesBothWays()
  local stack, bar = hintsOver({"tab", "back"})
  local configuration = inputManager.inputConfigurations[1]
  local oldRaise1, oldRaise2 = configuration.Raise1, configuration.Raise2
  configuration.Raise1, configuration.Raise2 = "c", "v"
  local ok, err = pcall(function()
    withLastDevice("keyboard", 1, function()
      withPlaced(stack, 1280, 48, function()
        bar:update(0)
        local hint = bar.hints[1]
        assertEqual(hint.glyphs[1].label.text, "c", "The previous tab's key, the configuration's Raise1")
        assertEqual(hint.glyphs[2].label.text, "v", "The next tab's key, the configuration's Raise2")
        assertEqual(hint.label.text, "menu_tab", "The tab hint's name")
      end)
    end)
    withLastDevice("keyboard", nil, function()
      bar:update(0)
      assert(not bar.hints[1].isVisible, "the tab hint hides while no configuration binds its keys")
      assert(bar.hints[2].isVisible, "the back hint shows the keyboard's own key")
    end)
  end)
  configuration.Raise1, configuration.Raise2 = oldRaise1, oldRaise2
  if not ok then
    error(err, 0)
  end
  logger.trace("passed test testTheTabHintNamesBothWays")
end

-- Hints that don't fit the bar stop a debug build, so laying them out is the check
local function testTheHintsFitANarrowScreenInEveryLanguage()
  local languageCode = Localization:get_language()
  for _, code in ipairs(Localization:get_list_codes()) do
    GAME:setLanguage(code)
    local stack, bar = hintsOver({"leave", "open"})
    withLastDevice("keyboard", nil, function()
      withPlaced(stack, 320, 48, function()
        bar:update(0)
        GAME.uiRoot:layOut()
        assert(not bar.hints[1].label.isCut, "the whole name shows in " .. code)
      end)
    end)
  end
  GAME:setLanguage(languageCode)
  logger.trace("passed test testTheHintsFitANarrowScreenInEveryLanguage")
end

-- The hint bar writes its names again in a language picked, in that language's font, as the scenes do when the language changes
local function testTheHintBarFollowsTheLanguage()
  local stack, bar = backAndOpenHints()
  local languageCode = Localization:get_language()
  local ok, err = pcall(withLastDevice, "keyboard", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      GAME:setLanguage("JP")
      bar:update(0)
      GAME.uiRoot:layOut()
      local label = bar.hints[2].label
      assert(label.drawable:getFont() == label:getFont(), "the open hint's name is written in the font of the language picked")
    end)
  end)
  GAME:setLanguage(languageCode)
  assert(ok, err)
  logger.trace("passed test testTheHintBarFollowsTheLanguage")
end

-- A hint of an action no longer named is written in the language picked since when the action is named again
local function testAHintKeptFromBeforeFollowsTheLanguage()
  local stack, bar = backAndOpenHints()
  local languageCode = Localization:get_language()
  withLastDevice("keyboard", nil, function()
    withPlaced(stack, 1280, 48, function()
      bar:update(0)
      bar:setActions({"back"})
      GAME:setLanguage("JP")
      bar:update(0)
      bar:setActions({"back", "open"})
      GAME.uiRoot:layOut()
      local label = bar.hints[2].label
      local isInLanguage = label.drawable:getFont() == label:getFont()
      GAME:setLanguage(languageCode)
      assert(isInLanguage, "the open hint's name is written in the font of the language picked")
    end)
  end)
  logger.trace("passed test testAHintKeptFromBeforeFollowsTheLanguage")
end

-- A leaderboard's line on a phone held upright fits a rank and a rating of four digits at their full size, their columns' widths,
-- as a long leaderboard of every league reaches them, the name giving way to them, with the league's picture right of the rating
local function testALeaderboardLineFitsALongRank()
  local line = ui.LeaderboardMenuItem({rank = 9999, name = "AVeryLongPlayerName", rating = 9999,
                                       leaguePicture = GAME.theme:loadLeaguePicture("Gold")})
  line:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 100))
  line:setLayoutRule("sizing", {horizontal = Layout.fixed(340), vertical = Layout.fixed(Layout.TOUCH_TARGET_SIZE)})
  GAME.uiRoot:addChild(line)
  GAME.uiRoot:layOut()
  local rank, rating, picture = line.rankLabel, line.ratingLabel, line.leaguePicture
  local rankShownSize, ratingShownSize = rank.shownFontSize, rating.shownFontSize
  local rankWidth, rankColumnWidth = rank.layoutRect.width, rank.parent.layoutRect.width
  local ratingRight = rating:getScreenPos() + rating.layoutRect.width
  assert(picture)
  local pictureLeft = picture:getScreenPos()
  local pictureRight = pictureLeft + picture.layoutRect.width
  local ratingNeededWidth = rating:getFont():getWidth("9999")
  local ratingWidth = rating.layoutRect.width
  local lineInnerRight = line:getScreenPos() + line.layoutRect.width - assert(line.layoutRules.padding).right
  local name = line.title
  line:detach()
  for _, label in ipairs({rank, rating}) do
    assert(name)
    assert(label.fontName == name.fontName and label.fontSize == name.fontSize and label.textColor == name.textColor,
           "the rank and the rating are written as the name is")
  end
  assertEqual(rankShownSize, rank.fontSize, "The font size the rank 9999 is shown at")
  assert(rankWidth <= rankColumnWidth, "the rank is " .. rankWidth .. " wide in its " .. rankColumnWidth .. " wide column")
  assertEqual(ratingShownSize, rating.fontSize, "The font size the rating 9999 is shown at")
  assert(ratingWidth >= ratingNeededWidth, "the rating is " .. ratingWidth .. " wide for its " .. ratingNeededWidth .. " wide text")
  assert(pictureLeft >= ratingRight, "the league's picture starts at " .. pictureLeft .. ", left of the rating's end at " .. ratingRight)
  assert(pictureRight <= lineInnerRight, "the picture ends at " .. pictureRight .. " in a line whose room ends at " .. lineInnerRight)
end

testARoundIconButtonShowsItsIconInsideIt()
testTappingARoundIconButtonClicksIt()
testTheTopBarAtHomeShowsTheGameName()
testOneMenuDownTheTopBarShowsTheBackArrowAndHeading()
testDeeperTheTopBarShowsTheMenusAboveAsACrumb()
testTheTopBarCanNameAMenuWithoutABackArrow()
testTheTopBarCentersItsPartsDownIt()
testALongPathShrinksToFitTheBar()
testTheCrumbNamesAtMostTwoMenus()
testTappingTheTopBarsBackArrowGoesBack()
testTheDeviceAndConfigurationUsedLastAreKnown()
testAnOnScreenKeyboardsKeysLeaveTouchTheDeviceUsedLast()
testTheHintBarNamesTheKeyboardsKeys()
testTheHintBarNamesTheKeysTheKeyboardsConfigurationBinds()
testTheHintBarNamesTheButtonsTheControllersConfigurationBinds()
testTheHintBarHidesForAControllerWithoutAConfiguration()
testTheHintBarsLastHintEndsShortOfItsRight()
testALeaderboardLineFitsALongRank()
testAHintsButtonIsAtLeastRound()
testTheHintBarHidesForTouch()
testTheHintBarIsDrawnForTheDeviceOnTheFrameItChanges()
testTheTabHintNamesBothWays()
testTheHintsFitANarrowScreenInEveryLanguage()
testTheHintBarFollowsTheLanguage()
testAHintKeptFromBeforeFollowsTheLanguage()
