local TitleScreenScene = require("client.src.scenes.TitleScreenScene")
local Theme = require("client.src.mods.Theme")
local InputSource = require("client.src.input.InputSource")
local inputManager = require("client.src.inputManager")
local logger = require("common.lib.logger")
local consts = require("common.engine.consts")
local TestUtils = require("common.tests.TestUtils")
local TestScreen = require("client.tests.TestScreen")

local assertEqual = TestUtils.assertEqual

local TITLE_IMAGE = {}

-- Runs the test with a theme at the given path selected, putting the real theme back afterwards
local function withTheme(path, test)
  local originalTheme = config.theme
  themes.TitleScreenTestTheme = setmetatable({path = path, images = {bg_title = TITLE_IMAGE}}, {__index = Theme})
  config.theme = "TitleScreenTestTheme"
  local ok, err = pcall(test)
  config.theme = originalTheme
  themes.TitleScreenTestTheme = nil
  if not ok then
    error(err, 0)
  end
end

-- A theme without a title scene shows its title image
local function testDrawsTheTitleImageWithoutATitleScene()
  local titleScreen = TitleScreenScene()

  assert(titleScreen.sceneAnimation == nil, "There is no title scene to animate")
  assert(titleScreen.backgroundImg == TITLE_IMAGE, "The title image should be the background")
end

-- A theme with both draws its title image with the title scene on top, each is optional
local function testDrawsTheTitleImageAndTheTitleScene()
  local titleScreen = TitleScreenScene()

  assert(titleScreen.sceneAnimation ~= nil, "The title scene should be loaded")
  assert(titleScreen.backgroundImg == TITLE_IMAGE, "The title image should still be the background")
end

-- A theme with only a title scene has no background image to draw
local function testDrawsNoBackgroundImageWithoutATitleImage()
  themes[config.theme].images.bg_title = nil
  local titleScreen = TitleScreenScene()

  assert(titleScreen.sceneAnimation ~= nil, "The title scene should be loaded")
  assert(titleScreen.backgroundImg == nil, "There is no title image to draw")
end

-- Runs the test on a title screen laid out on a canvas of the size, its logo updated, which loads the logo's style file, putting
-- the canvas's size back afterwards
---@param width number
---@param height number
---@param test fun(titleScreen: TitleScreenScene)
local function withTitleScreenAt(width, height, test)
  GAME:setCanvasSize(width, height)
  local ok, err = pcall(function()
    local titleScreen = TestScreen.layOutScene(TitleScreenScene())
    titleScreen.logo:update(0)
    test(titleScreen)
  end)
  GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  if not ok then
    error(err, 0)
  end
end

-- Returns the left, top, width and height the logo is drawn at on the screen
---@param titleScreen TitleScreenScene
---@return number x, number y, number width, number height
local function drawnLogoRect(titleScreen)
  local logo = assert(titleScreen.logo)
  local style = assert(logo.loadedUIStyle)
  local x, y = logo:getScreenPos()
  local offsetX, offsetY, scale = style:getSizedFilePlacement()
  return x + offsetX, y + offsetY, style.file.size.width * scale, style.file.size.height * scale
end

-- On a phone the logo is as wide as the screen less 24 each side, centered above press start, both on the screen
local function testOnAPhoneTheLogoFitsCenteredOverPressStart()
  withTitleScreenAt(390, 844, function(titleScreen)
    local logoX, logoY, logoWidth, logoHeight = drawnLogoRect(titleScreen)
    assert(math.abs(logoX - 24) < 0.5 and math.abs(logoWidth - 342) < 0.5, "the logo spans 24 to 366, not " .. logoX .. " +" .. logoWidth)
    assert(logoY >= 0, "the logo starts on the screen")
    local labelX, labelY = titleScreen.pressStartLabel:getScreenPos()
    local label = titleScreen.pressStartLabel.layoutRect
    assert(math.abs(labelX + label.width / 2 - 195) <= 1, "press start is centered")
    assert(labelY >= logoY + logoHeight, "press start is under the logo")
    assertEqual(labelY + label.height, 844 - 160, "The bottom of press start, 160 over the screen's")
  end)
  logger.trace("passed test testOnAPhoneTheLogoFitsCenteredOverPressStart")
end

-- On a screen of the canvas's shape the logo is at its size, centered across the screen, as the title scene draws it
local function testAtTheCanvasSizeTheLogoIsAtItsSize()
  withTitleScreenAt(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, function(titleScreen)
    local _, _, scale = assert(titleScreen.logo).loadedUIStyle:getSizedFilePlacement()
    assertEqual(scale, 1, "The logo's scale")
    local logoX, _, logoWidth = drawnLogoRect(titleScreen)
    assertEqual(logoX + logoWidth / 2, consts.CANVAS_WIDTH / 2, "The middle of the logo")
  end)
  logger.trace("passed test testAtTheCanvasSizeTheLogoIsAtItsSize")
end

-- Press start is written 16 larger than the language's text, as the title screen has always written it
local function testPressStartIsTheLanguagesTextSizeAndSixteen()
  local GraphicsUtil = require("client.src.graphics.graphics_util")
  local titleScreen = TitleScreenScene()
  assertEqual(titleScreen.pressStartLabel.fontSize, GraphicsUtil.fontSize + 16, "Press start's font size")
  logger.trace("passed test testPressStartIsTheLanguagesTextSizeAndSixteen")
end

-- Returns the name of the scene the title screen replaced itself with while the action ran, if any
---@param action function
---@return string?
local function sceneReplacedWhile(action)
  local navigationStack = GAME.navigationStack
  local replacedWith
  GAME.navigationStack = {replace = function(_, scene, _transition, _callback) replacedWith = scene.name end}
  local ok, err = pcall(action)
  GAME.navigationStack = navigationStack
  assert(ok, err)
  return replacedWith
end

local function testAnyKeyLeavesForTheMainMenu()
  local titleScreen = TitleScreenScene()
  local replacedWith = sceneReplacedWhile(function()
    inputManager.mappedKeys.isDown.q = 1
    local ok, err = pcall(titleScreen.uiRoot.dispatchPresses, titleScreen.uiRoot, InputSource.anyPlayer, 0)
    inputManager.mappedKeys.isDown.q = nil
    inputManager.ignoredKeys.q = nil
    assert(ok, err)
  end)
  assert(replacedWith == "MainMenuScene", "any key goes on to the main menu")
  logger.trace("passed test testAnyKeyLeavesForTheMainMenu")
end

local function testNoKeyStaysOnTheTitleScreen()
  local titleScreen = TitleScreenScene()
  local replacedWith = sceneReplacedWhile(function()
    titleScreen.uiRoot:dispatchPresses(InputSource.anyPlayer, 0)
  end)
  assert(replacedWith == nil, "the title screen waits for a key")
  logger.trace("passed test testNoKeyStaysOnTheTitleScreen")
end

local function testAClickLeavesForTheMainMenu()
  local titleScreen = TitleScreenScene()
  local replacedWith = sceneReplacedWhile(function()
    titleScreen.uiRoot:activate(InputSource.anyPlayer)
  end)
  assert(replacedWith == "MainMenuScene", "a click or tap anywhere goes on to the main menu")
  logger.trace("passed test testAClickLeavesForTheMainMenu")
end

withTheme("client/tests/SceneAnimationTestData/FirstTheme", testDrawsTheTitleImageWithoutATitleScene)
withTheme(Theme.defaultThemeDirectoryPath, testDrawsTheTitleImageAndTheTitleScene)
withTheme(Theme.defaultThemeDirectoryPath, testDrawsNoBackgroundImageWithoutATitleImage)
testOnAPhoneTheLogoFitsCenteredOverPressStart()
testAtTheCanvasSizeTheLogoIsAtItsSize()
testPressStartIsTheLanguagesTextSizeAndSixteen()
testAnyKeyLeavesForTheMainMenu()
testNoKeyStaysOnTheTitleScreen()
testAClickLeavesForTheMainMenu()
