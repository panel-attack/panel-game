local TitleScreenScene = require("client.src.scenes.TitleScreenScene")
local Theme = require("client.src.mods.Theme")
local InputSource = require("client.src.input.InputSource")
local inputManager = require("client.src.inputManager")
local logger = require("common.lib.logger")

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
testAnyKeyLeavesForTheMainMenu()
testNoKeyStaysOnTheTitleScreen()
testAClickLeavesForTheMainMenu()
