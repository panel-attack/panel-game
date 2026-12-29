local Scene = require("client.src.scenes.Scene")
local MenuBackground = require("client.src.graphics.MenuBackground")
local UpdatingImage = require("client.src.graphics.UpdatingImage")
local Theme = require("client.src.mods.Theme")
local logger = require("common.lib.logger")

local SCROLL_PIXELS_PER_SECOND = 10
local THEME_WITHOUT_A_SCENE = "client/tests/SceneAnimationTestData/FirstTheme"

-- Runs the test with a theme at the path selected, its main menu image tiled and scrolling at SCROLL_PIXELS_PER_SECOND, putting the real
-- theme and the game's time back afterwards
---@param path string
---@param test fun(image: UpdatingImage)
local function withTheme(path, test)
  local originalTheme = config.theme
  local timer = GAME.timer
  local image = UpdatingImage(love.graphics.newImage(love.image.newImageData(1000, 4)), true, SCROLL_PIXELS_PER_SECOND, 0, 1280, 720)
  local images = setmetatable({bg_main = image}, {__index = themes[originalTheme].images})
  themes.MenuBackgroundTestTheme = setmetatable({path = path, images = images}, {__index = Theme})
  config.theme = "MenuBackgroundTestTheme"
  local ok, err = pcall(test, image)
  config.theme = originalTheme
  themes.MenuBackgroundTestTheme = nil
  GAME.timer = timer
  if not ok then
    error(err, 0)
  end
end

-- Moves the game's time on to a frame of its own
local function startAFrame()
  GAME.timer = GAME.timer + 1 / 60
end

---@return Scene
local function sceneShowingIt()
  local scene = Scene({})
  scene:setMenuBackground()
  return scene
end

---@param image UpdatingImage
---@return number # how far the image has scrolled
local function scrollOf(image)
  return image.drawables[1].scrollX
end

-- In a transition both scenes update, and the background moves on as far as in any other frame
local function testTwoScenesShowingItInOneFrameMoveItOnOnce()
  withTheme(THEME_WITHOUT_A_SCENE, function(image)
    local oldScene, newScene = sceneShowingIt(), sceneShowingIt()
    startAFrame()
    oldScene:updateAnimations(0)
    local start = scrollOf(image)
    startAFrame()
    oldScene:updateAnimations(0.5)
    newScene:updateAnimations(0.5)
    local scrolled = scrollOf(image) - start
    assert(math.abs(scrolled - SCROLL_PIXELS_PER_SECOND * 0.5) < 1e-6, "the background scrolled " .. scrolled .. " in half a second")
  end)
  logger.trace("passed test testTwoScenesShowingItInOneFrameMoveItOnOnce")
end

-- The next scene showing the background carries on its scene where the scene before it left it, rather than starting it over
local function testTheNextSceneCarriesTheSceneOn()
  withTheme(Theme.defaultThemeDirectoryPath, function()
    local firstScene = sceneShowingIt()
    startAFrame()
    firstScene:updateAnimations(0.5)
    local animation = MenuBackground.get()
    local drawables = animation.drawables
    assert(#drawables > 0, "the default theme has a main menu scene")
    local secondScene = sceneShowingIt()
    startAFrame()
    secondScene:updateAnimations(0.5)
    assert(MenuBackground.get() == animation and animation.drawables == drawables, "the next scene loaded the scene again")
  end)
  logger.trace("passed test testTheNextSceneCarriesTheSceneOn")
end

-- Without a main menu scene the background is the theme's main menu image, drawn only by the scenes that show it
local function testAThemeWithoutASceneShowsItsMainMenuImage()
  withTheme(THEME_WITHOUT_A_SCENE, function(image)
    local drawn = 0
    image.draw = function()
      drawn = drawn + 1
    end
    sceneShowingIt():drawBackground()
    Scene({}):drawBackground()
    assert(drawn == 1, "the image was drawn " .. drawn .. " times by a scene showing the background and one that doesn't")
  end)
  logger.trace("passed test testAThemeWithoutASceneShowsItsMainMenuImage")
end

logger.info("running MenuBackgroundTests")
testTwoScenesShowingItInOneFrameMoveItOnOnce()
testTheNextSceneCarriesTheSceneOn()
testAThemeWithoutASceneShowsItsMainMenuImage()
