local MainMenuScene = require("client.src.scenes.MainMenuScene")
local Theme = require("client.src.mods.Theme")

-- the rows of the main menu the new main menu had no line under the title for
local ROWS_WITHOUT_A_LINE = {mm_options = true, mm_fullscreen = true}

-- Runs the test with a theme at the given path selected, putting the real theme back afterwards
local function withTheme(path, test)
  local originalTheme = config.theme
  themes.MainMenuTestTheme = setmetatable({path = path, images = themes[originalTheme].images}, {__index = Theme})
  config.theme = "MainMenuTestTheme"
  local ok, err = pcall(test)
  config.theme = originalTheme
  themes.MainMenuTestTheme = nil
  if not ok then
    error(err, 0)
  end
end

-- A theme without a main menu scene only draws its main menu image
local function testHasNoSceneWithoutAMainMenuScene()
  local mainMenu = MainMenuScene()

  assert(#mainMenu.sceneAnimation.drawables == 0, "There is no main menu scene to draw")
end

-- Switching in the options to a theme with a main menu scene shows it on returning to the main menu
local function testShowsTheSceneAfterSwitchingToAThemeWithOne()
  local mainMenu = MainMenuScene()

  themes.MainMenuTestTheme.path = Theme.defaultThemeDirectoryPath
  mainMenu:updateAnimations(0)

  assert(#mainMenu.sceneAnimation.drawables > 0, "The new theme's main menu scene should be drawn")
end

-- A theme with a main menu scene loads it to draw in place of its main menu image
local function testLoadsTheMainMenuScene()
  local mainMenu = MainMenuScene()

  assert(mainMenu.sceneAnimation ~= nil, "The main menu scene should be loaded")
  assert(#mainMenu.sceneAnimation.drawables > 0, "The main menu scene should have something to draw")
end

-- Returns whether drawing the main menu, after it became the active scene again, draws the theme's main menu image
local function drawsTheMainMenuImage(mainMenu)
  local theme = themes.MainMenuTestTheme
  local realImages = theme.images
  local drawn = false
  theme.images = setmetatable({bg_main = {draw = function() drawn = true end, play = function() end}}, {__index = realImages})
  local ok, err = pcall(function()
    mainMenu:refresh()
    mainMenu:drawSelf()
  end)
  theme.images = realImages
  if not ok then
    error(err, 0)
  end
  return drawn
end

-- The main menu scene replaces the main menu image, so the image isn't drawn under it
local function testDoesNotDrawTheImageUnderTheScene()
  assert(not drawsTheMainMenuImage(MainMenuScene()), "The main menu image should not be drawn under the scene")
end

local function testDrawsTheImageWithoutAScene()
  assert(drawsTheMainMenuImage(MainMenuScene()), "A theme without a main menu scene should draw its main menu image")
end

-- Switching in the options to a theme without a main menu scene shows its image on the first draw back in the main menu
local function testDrawsTheNewImageRightAfterSwitchingToAThemeWithoutAScene()
  local mainMenu = MainMenuScene()

  themes.MainMenuTestTheme.path = "client/tests/SceneAnimationTestData/FirstTheme"

  assert(drawsTheMainMenuImage(mainMenu), "The new theme's image should be drawn, not the old theme's scene")
end

-- Every row of the main menu shows an icon, as the new main menu's rows do, and the rows the new main menu had a line for show it
-- under their title; Options and Fullscreen had none
local function testEveryRowShowsItsIconAndItsLine()
  local mainMenu = MainMenuScene()

  for _, row in ipairs(mainMenu.menu.menuItems) do
    local title = row.title.text
    assert(row.icon ~= nil, "The row " .. title .. " should have an icon")
    if row.title.translate and not ROWS_WITHOUT_A_LINE[title] then
      assert(row.subtitle ~= nil, "The row " .. title .. " should have a line under its title")
      assert(loc(row.subtitle.text):sub(1, 1) ~= "#", "The line under " .. title .. " should be in the localization file")
    else
      assert(row.subtitle == nil, "The row " .. title .. " should have no line under its title")
    end
  end
  local endlessRow = mainMenu.menu.menuItems[1]
  assert(loc(endlessRow.subtitle.text) == "Play until you top out", "The line under 1P endless")
end

withTheme(Theme.defaultThemeDirectoryPath, testEveryRowShowsItsIconAndItsLine)
withTheme("client/tests/SceneAnimationTestData/FirstTheme", testHasNoSceneWithoutAMainMenuScene)
withTheme(Theme.defaultThemeDirectoryPath, testDoesNotDrawTheImageUnderTheScene)
withTheme("client/tests/SceneAnimationTestData/FirstTheme", testDrawsTheImageWithoutAScene)
withTheme(Theme.defaultThemeDirectoryPath, testLoadsTheMainMenuScene)
withTheme("client/tests/SceneAnimationTestData/FirstTheme", testShowsTheSceneAfterSwitchingToAThemeWithOne)
withTheme(Theme.defaultThemeDirectoryPath, testDrawsTheNewImageRightAfterSwitchingToAThemeWithoutAScene)
