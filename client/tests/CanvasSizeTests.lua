local Scene = require("client.src.scenes.Scene")
local NavigationStack = require("client.src.NavigationStack")
local DebugSettings = require("client.src.debug.DebugSettings")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local class = require("common.lib.class")

-- A scene with nothing in it, named as the navigation stack needs
local EmptyScene = class(function(self, sceneParams) end, Scene)
EmptyScene.name = "EmptyScene"

-- Returns the width and height the layout of the game's ui gave the element
---@param element UiElement
---@return number width
---@return number height
local function laidOutSizeOf(element)
  GAME.uiRoot:layOut()
  return element.layoutRect.width, element.layoutRect.height
end

-- Runs the test with a navigation stack of its own in the game's ui holding one scene, putting the stack, the canvas and the
-- debug setting back after
---@param test fun(scene: Scene)
local function withSceneOnStack(test)
  local navigationStack = GAME.navigationStack
  local isCanvasSizedToWindow = DebugSettings.doesCanvasMatchWindow()
  navigationStack:detach()
  GAME.navigationStack = NavigationStack({})
  GAME.uiRoot:addChild(GAME.navigationStack)
  GAME.uiRoot:moveChild(GAME.navigationStack, 1)
  local ok, err = pcall(function()
    local scene = EmptyScene({})
    GAME.navigationStack:push(scene)
    GAME.navigationStack:updateSelf(1 / 60)
    test(scene)
  end)
  DebugSettings.set("canvasMatchesWindow", isCanvasSizedToWindow)
  GAME.navigationStack:detach()
  GAME.navigationStack = navigationStack
  GAME.uiRoot:addChild(navigationStack)
  GAME.uiRoot:moveChild(navigationStack, 1)
  GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  GAME.isCanvasSizedToWindow = false
  assert(ok, err)
end

local function testResizingTheCanvasResizesTheScenesAndANewSceneTakesItsSize()
  withSceneOnStack(function(scene)
    GAME:setCanvasSize(390, 844)

    assert(select(1, GAME:getCanvasSize()) == 390, "the canvas is as wide as asked")
    assert(select(2, GAME:getCanvasSize()) == 844, "the canvas is as high as asked")
    local width, height = laidOutSizeOf(scene.uiRoot)
    assert(width == 390, "the scene on the stack is as wide as the canvas")
    assert(height == 844, "the scene on the stack is as high as the canvas")
    width, height = laidOutSizeOf(GAME.navigationStack)
    assert(width == 390 and height == 844, "the navigation stack is the canvas's size")
    local newScene = EmptyScene({})
    GAME.navigationStack:push(newScene)
    GAME.navigationStack:updateSelf(1 / 60)
    width, height = laidOutSizeOf(newScene.uiRoot)
    assert(width == 390 and height == 844, "a scene pushed now is the canvas's size")
  end)
  logger.trace("passed test testResizingTheCanvasResizesTheScenesAndANewSceneTakesItsSize")
end

local function testTheDebugSettingSizesTheCanvasToTheWindowAndBack()
  withSceneOnStack(function(scene)
    DebugSettings.set("canvasMatchesWindow", true)
    GAME:resizeCanvasForDebugSetting()
    local windowWidth, windowHeight = love.window.getMode()
    local canvasWidth, canvasHeight = GAME:getCanvasSize()
    assert(canvasWidth == windowWidth - windowWidth % 2, "the canvas is as wide as the window, rounded down to even")
    assert(canvasHeight == windowHeight - windowHeight % 2, "the canvas is as high as the window, rounded down to even")

    DebugSettings.set("canvasMatchesWindow", false)
    GAME:resizeCanvasForDebugSetting()
    canvasWidth, canvasHeight = GAME:getCanvasSize()
    assert(canvasWidth == consts.CANVAS_WIDTH and canvasHeight == consts.CANVAS_HEIGHT, "turned off, the canvas is 1280x720 again")
    local width, height = laidOutSizeOf(scene.uiRoot)
    assert(width == consts.CANVAS_WIDTH and height == consts.CANVAS_HEIGHT, "turned off, the scene is 1280x720 again")
  end)
  logger.trace("passed test testTheDebugSettingSizesTheCanvasToTheWindowAndBack")
end

-- A canvas of a new size that fits the window at a new scale reloads the images and fonts for that scale, as a resize does
local function testResizingTheCanvasToANewScaleReloadsTheImages()
  withSceneOnStack(function()
    local gameScaleType, refresh = config.gameScaleType, GAME.refreshCanvasAndImagesForNewScale
    local reloads = 0
    config.gameScaleType = "fit"
    GAME.refreshCanvasAndImagesForNewScale = function()
      reloads = reloads + 1
    end
    local ok, err = pcall(function()
      GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
      reloads = 0
      GAME:setCanvasSize(390, 844)
    end)
    config.gameScaleType, GAME.refreshCanvasAndImagesForNewScale = gameScaleType, refresh
    assert(ok, err)
    assert(reloads == 1, "the images were reloaded " .. reloads .. " times for the new scale")
  end)
  logger.trace("passed test testResizingTheCanvasToANewScaleReloadsTheImages")
end

logger.info("running CanvasSizeTests")
testResizingTheCanvasResizesTheScenesAndANewSceneTakesItsSize()
testTheDebugSettingSizesTheCanvasToTheWindowAndBack()
testResizingTheCanvasToANewScaleReloadsTheImages()
