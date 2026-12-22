local Game = require("client.src.Game")
local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local InputConfigMenuScene = require("client.src.scenes.InputConfigMenuScene")
local class = require("common.lib.class")
local TestScreen = require("client.tests.TestScreen")
local UIElement = require("client.src.ui.UIElement")
local Theme = require("client.src.mods.Theme")
local Character = require("client.src.mods.Character")
local Stage = require("client.src.mods.Stage")
local StageLoader = require("client.src.mods.StageLoader")

-- Returns a stand-in updater running versionString of a release stream that has installedVersionStrings on disk
-- and lists availableVersionStrings on the server, recording every version it is asked to remove
---@param versionString string the running version
---@param installedVersionStrings string[]
---@param availableVersionStrings string[]
local function createUpdater(versionString, installedVersionStrings, availableVersionStrings)
  local releaseStream = {name = "beta", installedVersions = {}, availableVersions = {}}
  for _, installedVersionString in ipairs(installedVersionStrings) do
    releaseStream.installedVersions[installedVersionString] = {
      version = installedVersionString,
      releaseStream = releaseStream,
      path = "updater/beta/" .. installedVersionString .. "/game.love",
    }
  end
  for _, availableVersionString in ipairs(availableVersionStrings) do
    releaseStream.availableVersions[#releaseStream.availableVersions + 1] = {version = availableVersionString, releaseStream = releaseStream}
  end

  return {
    state = 0,
    activeReleaseStream = releaseStream,
    activeVersion = releaseStream.installedVersions[versionString],
    removedVersionStrings = {},
    getAvailableVersions = function() end,
    update = function() end,
    removeInstalledVersion = function(updater, versionInfo)
      updater.removedVersionStrings[#updater.removedVersionStrings + 1] = versionInfo.version
      return true
    end,
  }
end

-- Runs Game:cleanupOldVersions for a game using updater to its end, with the updater states the updater defines
local function cleanupOldVersions(updater)
  local updaterStates = GAME_UPDATER_STATES
  GAME_UPDATER_STATES = {idle = 0, checkingForUpdates = 1, downloading = 2}
  local cleanup = coroutine.create(Game.cleanupOldVersions)
  local ok, err = coroutine.resume(cleanup, {updater = updater})
  while ok and coroutine.status(cleanup) ~= "dead" do
    ok, err = coroutine.resume(cleanup)
  end
  GAME_UPDATER_STATES = updaterStates
  assert(ok, err)
end

local function testCleanupKeepsTheRunningVersionTheServerNoLongerLists()
  local updater = createUpdater("2025-07-15_00-00-00", {"2025-07-01_00-00-00", "2025-07-15_00-00-00"}, {"2025-08-01_00-00-00"})

  cleanupOldVersions(updater)

  assert(#updater.removedVersionStrings == 1, "only the version that isn't running should be removed, but "
    .. #updater.removedVersionStrings .. " were: " .. table.concat(updater.removedVersionStrings, ", "))
  assert(updater.removedVersionStrings[1] == "2025-07-01_00-00-00", "the version that isn't running should be removed")
end

testCleanupKeepsTheRunningVersionTheServerNoLongerLists()

local function testCleanupKeepsVersionsTheServerStillLists()
  local updater = createUpdater("2025-08-01_00-00-00", {"2025-07-01_00-00-00", "2025-08-01_00-00-00"}, {"2025-07-01_00-00-00", "2025-08-01_00-00-00"})

  cleanupOldVersions(updater)

  assert(#updater.removedVersionStrings == 0, "no listed version should be removed, but "
    .. table.concat(updater.removedVersionStrings, ", ") .. " were")
end

testCleanupKeepsVersionsTheServerStillLists()

-- A saved language the game doesn't know, such as one a newer build wrote, starts the game in the language it was in, in that
-- language's font, before the themes load
local function testAnUnknownLanguageBeforeTheThemesLoadKeepsTheLanguage()
  local theme, languageCode = GAME.theme, Localization:get_language()
  GAME.theme = nil
  local ok, err = pcall(GAME.setLanguage, GAME, "ZH")
  local languageAfter = Localization:get_language()
  GAME.theme = theme
  GAME:setLanguage(languageCode)
  assert(ok, err)
  assert(languageAfter == languageCode, "the language became " .. tostring(languageAfter))
end
testAnUnknownLanguageBeforeTheThemesLoadKeepsTheLanguage()

local HomeScene = class(function(self) end, Scene)
HomeScene.name = "HomeScene"

-- A second controller that isn't set up, plugged in while the controls screen is open, keeps the one controls screen
local function testTwoNewControllersOpenOneControlsScreen()
  local discordCommunityShown, languageCode = config.discordCommunityShown, config.language_code
  config.discordCommunityShown, config.language_code = true, "EN"
  local home = HomeScene({})
  local game = {
    input = {onJoystickAdded = function() return true end},
    navigationStack = NavigationStack({}),
    hasOngoingMatch = function() return false end,
  }
  game.navigationStack:push(home)

  local ok, err = pcall(function()
    Game.onJoystickAdded(game, {})
    Game.onJoystickAdded(game, {})
  end)
  config.discordCommunityShown, config.language_code = discordCommunityShown, languageCode

  assert(ok, err)
  local scenes = game.navigationStack.scenes
  assert(#scenes == 2, "one controls screen should open, but the stack holds " .. #scenes .. " scenes")
  assert(getmetatable(scenes[2]) == InputConfigMenuScene, "the controls screen is on top")
end

testTwoNewControllersOpenOneControlsScreen()

-- The updater numbers a version by reading the UTC time in its file name as local time,
-- so the same build gets a different number in every timezone
local function testReleaseVersionNameIsTheBuildTimeInTheFileName()
  local updater = createUpdater("2026-05-07_12-45-08", {"2026-05-07_12-45-08"}, {})
  updater.activeVersion.version = os.time({year = 2026, month = 5, day = 7, hour = 12, min = 45, sec = 8})

  local game = {updater = updater}

  local releaseVersionName = Game.releaseVersionName(game)

  assert(releaseVersionName == "beta 2026-05-07_12-45-08", "expected the build's file name time, got " .. tostring(releaseVersionName))
end

testReleaseVersionNameIsTheBuildTimeInTheFileName()

local function testReleaseVersionNameWithoutAnUpdaterIsUnknown()
  local game = {}
  assert(Game.releaseVersionName(game) == "Unknown")
end

testReleaseVersionNameWithoutAnUpdaterIsUnknown()

-- On a screen too short for all its rows the debug menu stays inside the overlay's padding and scrolls the rows
local function testTheDebugMenuScrollsOnAShortScreen()
  local Layout = require("client.src.ui.Layout")
  local SHORT_HEIGHT = 300
  local overlay = GAME.debugOverlay
  local menu = overlay.content
  local sizing = GAME.uiRoot.layoutRules.sizing
  GAME.uiRoot:setLayoutRule("sizing", Layout.fixedSize(GAME.uiRoot.layoutRect.width, SHORT_HEIGHT))
  overlay:open()
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local rowsHeight = 0
    for _, item in ipairs(menu.menuItems) do
      rowsHeight = rowsHeight + item.layoutRect.height
    end
    assert(rowsHeight > SHORT_HEIGHT, "the debug menu's rows should not fit the short screen, but they take " .. rowsHeight)
    assert(menu.layoutRect.height <= SHORT_HEIGHT - 40, "the debug menu should fit inside the overlay's padding, but is " .. menu.layoutRect.height .. " tall")
  end)
  overlay:close()
  GAME.uiRoot:setLayoutRule("sizing", sizing)
  GAME.uiRoot:layOut()
  assert(ok, err)
end

testTheDebugMenuScrollsOnAShortScreen()

-- Runs the test on a system standing in for this one: under LÖVE 12 or 11, on the operating system with the graphics card's vendor
---@param isLove12 boolean
---@param os string
---@param vendor string
---@param test function
local function onSystem(isLove12, os, vendor, test)
  local system = require("client.src.system")
  local meetsLoveVersionRequirement, getOS, getRendererInfo = system.meetsLoveVersionRequirement, love.system.getOS, love.graphics.getRendererInfo
  system.meetsLoveVersionRequirement = function(major, minor)
    return isLove12 or major < 12
  end
  love.system.getOS = function()
    return os
  end
  love.graphics.getRendererInfo = function()
    return "OpenGL", "4.1", vendor, "Card"
  end
  local ok, err = pcall(test)
  system.meetsLoveVersionRequirement, love.system.getOS, love.graphics.getRendererInfo = meetsLoveVersionRequirement, getOS, getRendererInfo
  assert(ok, err)
end

-- Returns whether a game run by an updater of the version would call it outdated
---@param major integer
---@param minor integer
---@return boolean
local function isUpdaterOutdated(major, minor)
  local game = {updater = {version = {major = major, minor = minor}}}
  return Game.isUpdaterOutdated(game)
end

local function testUnderLove12AnUpdaterBefore2IsOutdated()
  onSystem(true, "OS X", "Apple", function()
    assert(isUpdaterOutdated(1, 9), "updater 1.9 can't run games on LÖVE 12")
    assert(not isUpdaterOutdated(2, 0), "updater 2.0 runs games on LÖVE 12")
  end)
end

testUnderLove12AnUpdaterBefore2IsOutdated()

local function testUnderLove11AnUpdaterBefore1Point2IsOutdatedOnlyOnWindowsWithAnAMDCard()
  onSystem(false, "Windows", "AMD", function()
    assert(isUpdaterOutdated(1, 1), "updater 1.1 lacks the startup fix for Windows with an AMD card")
    assert(not isUpdaterOutdated(1, 2), "updater 1.2 has the startup fix")
  end)
  onSystem(false, "Windows", "ATI Technologies Inc.", function()
    assert(isUpdaterOutdated(1, 1), "an ATI card is an AMD card")
  end)
  onSystem(false, "Windows", "NVIDIA Corporation", function()
    assert(not isUpdaterOutdated(1, 1), "other cards don't need the startup fix")
  end)
  onSystem(false, "OS X", "AMD", function()
    assert(not isUpdaterOutdated(1, 1), "other systems don't need the startup fix")
  end)
end

testUnderLove11AnUpdaterBefore1Point2IsOutdatedOnlyOnWindowsWithAnAMDCard()

local function testWithoutAnUpdaterNoUpdaterIsOutdated()
  local game = {}
  assert(not Game.isUpdaterOutdated(game), "a game run without the updater has no updater to call outdated")
end

testWithoutAnUpdaterNoUpdaterIsOutdated()

-- A window shrunk to a sliver, as one saved at 87x1 points crashed the game at boot making a canvas 0 high
local function testTheCanvasFollowingTheWindowKeepsBothAtLeast320Square()
  local DebugSettings = require("client.src.debug.DebugSettings")
  local consts = require("common.engine.consts")
  local isCanvasFollowingWindow = DebugSettings.doesCanvasMatchWindow()
  local getMode, updateMode = love.window.getMode, love.window.updateMode
  local minimumSizes = {}
  love.window.getMode = function()
    return 87, 1, {}
  end
  love.window.updateMode = function(width, height, flags)
    minimumSizes[#minimumSizes + 1] = flags.minwidth .. "x" .. flags.minheight
    return true
  end
  local ok, err = pcall(function()
    DebugSettings.set("canvasMatchesWindow", true)
    GAME:resizeCanvasForDebugSetting()
    local canvasWidth, canvasHeight = GAME:getCanvasSize()
    assert(canvasWidth == 320 and canvasHeight == 320, "the canvas should be 320x320, but is " .. canvasWidth .. "x" .. canvasHeight)
    assert(minimumSizes[1] == "320x320", "the window should not shrink below 320x320, but its minimum is " .. tostring(minimumSizes[1]))

    DebugSettings.set("canvasMatchesWindow", false)
    GAME:resizeCanvasForDebugSetting()
    assert(minimumSizes[2] == "1x1", "turned off, the window should shrink to any size again, but its minimum is " .. tostring(minimumSizes[2]))
  end)
  love.window.getMode, love.window.updateMode = getMode, updateMode
  DebugSettings.set("canvasMatchesWindow", isCanvasFollowingWindow)
  GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  GAME.isCanvasSizedToWindow = false
  assert(ok, err)
end

testTheCanvasFollowingTheWindowKeepsBothAtLeast320Square()

-- The updater starts the game inside its own frame on Windows with AMD graphics, so the game is drawn before its first update
local function testTheBootSceneCanBeDrawnBeforeTheFirstUpdate()
  local font = love.graphics.getFont()
  local navigationStack = NavigationStack({})
  local game = {navigationStack = navigationStack, uiRoot = TestScreen.put(navigationStack), setupRoutine = function() end}

  Game.openBootScene(game)
  game.uiRoot:draw()

  love.graphics.setFont(font)
  assert(navigationStack:getActiveScene().name == "BootScene", "the boot scene is shown")
end

testTheBootSceneCanBeDrawnBeforeTheFirstUpdate()

-- The boot scene loads the game again once it has copied an old install's save folder
local function testLoadingAgainReplacesTheNavigationStack()
  local game = {uiRoot = UIElement({}), notificationCenter = UIElement({})}
  Game.resetNavigationStack(game)
  local firstStack = game.navigationStack

  Game.resetNavigationStack(game)

  assert(game.navigationStack ~= firstStack, "the game has a new navigation stack")
  assert(#game.uiRoot.children == 2, "the first stack is off the screen, but the screen has " .. #game.uiRoot.children .. " children")
  assert(game.uiRoot.children[1] == game.navigationStack, "the new stack is on the screen")
  assert(game.uiRoot.children[2] == game.notificationCenter, "the notifications are drawn over it")
end

testLoadingAgainReplacesTheNavigationStack()

-- What mods show of the theme follows the theme the player switches to: Random's tiles, the pictures a stage leaves out and the
-- tile made of those for a bundle of such stages
local function testSwitchingThemesChangesTheModsThemePictures()
  local stage = Stage("stages/GameTestsNoPictures", "GameTestsNoPictures")
  stage:load(true)
  local bundle = Stage("stages/GameTestsBundle", "GameTestsBundle")
  bundle.subIds = {stage.id}
  allStages[stage.id], allStages[bundle.id] = stage, bundle
  stages[stage.id] = stage
  StageLoader.loadBundleThumbnails()
  local bundleThumbnail = bundle.images.thumbnail
  local originalThemeId, otherThemeId = config.theme, "GameTestsTheme"
  themes[otherThemeId] = Theme(GAME.theme.path, otherThemeId)

  GAME:switchTheme(otherThemeId)

  local otherTheme = themes[otherThemeId]
  for what, images in pairs({
    ["the random character's tile"] = {Character.getRandom().images.icon, otherTheme.images.IMG_random_character},
    ["the random stage's tile"] = {Stage.getRandom().images.thumbnail, otherTheme.images.IMG_random_stage},
    ["a left out thumbnail"] = {stage.images.thumbnail, otherTheme.defaultStage.images.thumbnail},
    ["a left out background"] = {stage.images.background, otherTheme.defaultStage.images.background},
  }) do
    assert(images[2], "the theme switched to should have a picture for " .. what)
    assert(images[1] == images[2], what .. " should be the picture of the theme switched to")
  end
  assert(bundle.images.thumbnail ~= bundleThumbnail, "a bundle's tile should be made again of the new theme's pictures")

  allStages[stage.id], allStages[bundle.id], stages[stage.id] = nil, nil, nil
  GAME:switchTheme(originalThemeId)
  themes[otherThemeId] = nil
end

testSwitchingThemesChangesTheModsThemePictures()
