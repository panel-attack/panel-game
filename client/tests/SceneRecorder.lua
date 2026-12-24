local NavigationStack = require("client.src.NavigationStack")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local touchHandler = require("client.src.ui.touchHandler")
local TestScreen = require("client.tests.TestScreen")

-- Runs a scene's test with the navigation stack, the theme's menu sounds and the config file stubbed, recording what the scene
-- asked of them, or on a navigation stack of its own that scenes are really pushed on and popped off
local SceneRecorder = {}

local SOUNDS = {playValidationSfx = "validation", playCancelSfx = "cancel", playMoveSfx = "move"}
local NO_NAMES_BELOW = {}

---@class SceneRecording
---@field pops integer how many times a scene was popped, by the stub
---@field poppedTo Scene[] the scenes the stack was popped back to, in order, by the stub
---@field pushed Scene[] the scenes pushed, in order, on the stub
---@field sounds string[] the menu sounds played in order: "validation", "cancel" or "move"
---@field configWrites integer how many times the config was saved

-- Puts the navigation stack in the game's ui, under the notifications
---@param stack NavigationStack
local function addToGameUi(stack)
  GAME.uiRoot:addChild(stack)
  GAME.uiRoot:moveChild(stack, 1)
end

-- Makes the navigation stack the game's, in its ui too, so a test updates and draws no scenes but its own
---@param stack NavigationStack
---@return NavigationStack # the game's navigation stack until now
function SceneRecorder.swapGameStack(stack)
  local swappedOut = GAME.navigationStack
  swappedOut:detach()
  GAME.navigationStack = stack
  addToGameUi(stack)
  return swappedOut
end

-- Runs the test with the navigation stack, the theme's menu sounds and the config file stubbed, putting the real ones back
-- however it ends
---@param navigationStack table the stack GAME.navigationStack is during the test
---@param recording SceneRecording
---@param testFunction fun(recording: SceneRecording)
local function runWithStubs(navigationStack, recording, testFunction)
  local gameNavigationStack = GAME.navigationStack
  local writeConfFile = write_conf_file
  local theme = GAME.theme
  local themeSounds = {}
  -- rawset so the language server doesn't take a stub's pop and push as the signatures of the real ones
  rawset(GAME, "navigationStack", navigationStack)
  write_conf_file = function()
    recording.configWrites = recording.configWrites + 1
  end
  for method, sound in pairs(SOUNDS) do
    themeSounds[method] = rawget(theme, method)
    rawset(theme, method, function()
      recording.sounds[#recording.sounds + 1] = sound
    end)
  end

  local ok, err = pcall(testFunction, recording)

  rawset(GAME, "navigationStack", gameNavigationStack)
  write_conf_file = writeConfFile
  for method in pairs(SOUNDS) do
    rawset(theme, method, themeSounds[method])
  end
  if not ok then
    error(err, 0)
  end
end

---@return SceneRecording
local function createRecording()
  return {pops = 0, poppedTo = {}, pushed = {}, sounds = {}, configWrites = 0}
end

-- Runs the test with the stubs in place, recording the pops and pushes of a stub navigation stack
---@param testFunction fun(recording: SceneRecording)
function SceneRecorder.run(testFunction)
  local recording = createRecording()
  runWithStubs({
    scenes = GAME.navigationStack.scenes,
    pop = function()
      recording.pops = recording.pops + 1
    end,
    popTo = function(_, scene)
      recording.poppedTo[#recording.poppedTo + 1] = scene
    end,
    push = function(_, scene)
      recording.pushed[#recording.pushed + 1] = scene
    end,
    getPath = function()
      return NO_NAMES_BELOW
    end,
  }, recording, testFunction)
end

-- Lays the game's ui out, then updates it and lays it out again, as a frame and the next one do
function SceneRecorder.settle()
  GAME.uiRoot:layOut()
  GAME.uiRoot:update(0)
  GAME.uiRoot:layOut()
end

-- Runs the test with the menu sounds and config file stubbed on a navigation stack of its own, GAME.navigationStack meanwhile,
-- starting with the scene, on a screen of the size at the game's top left with the canvas that size, as in the game. The screen
-- goes, the canvas gets its size back, and the touch is let go, however the test ends.
---@param firstScene Scene
---@param testFunction fun(recording: SceneRecording, stack: NavigationStack)
---@param width number? the canvas's width when nil
---@param height number? the canvas's height when nil
function SceneRecorder.runOnStack(firstScene, testFunction, width, height)
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  if not width or not height then
    width, height = canvasWidth, canvasHeight
  end
  GAME:setCanvasSize(width, height)
  local gameStack = GAME.navigationStack
  gameStack:detach()
  local stack = NavigationStack({})
  local screen = UIElement({layoutRules = {sizing = Layout.fixedSize(width, height), floating = Layout.floatAt("leftTop")}})
  screen:addChild(stack)
  GAME.uiRoot:addChild(screen)
  local recording = createRecording()
  local ok, err = pcall(runWithStubs, stack, recording, function()
    stack:push(firstScene)
    SceneRecorder.settle()
    testFunction(recording, stack)
  end)
  touchHandler:release(0, 0)
  screen:detach()
  addToGameUi(gameStack)
  GAME:setCanvasSize(canvasWidth, canvasHeight)
  if not ok then
    error(err, 0)
  end
end

---@param scene Scene a scene that is a menu
---@return MenuRows # its rows
function SceneRecorder.getMenuRows(scene)
  return assert(scene.menuRows, "the scene is no menu")
end

---@param scene Scene a scene that shows a page
---@return MenuPage # its page
function SceneRecorder.getPage(scene)
  return assert(scene.page, "the scene shows no page")
end

---@param stack NavigationStack
---@return MenuRows # the rows of the scene the stack shows
function SceneRecorder.getShownMenuRows(stack)
  return SceneRecorder.getMenuRows(stack:getActiveScene())
end

-- Opens the row with the title in the menu the stack shows, as a select on it does
---@param stack NavigationStack
---@param title string
function SceneRecorder.openRowTitled(stack, title)
  local menuRows = SceneRecorder.getShownMenuRows(stack)
  for _, row in ipairs(menuRows.shownRows) do
    if row.title == title then
      menuRows:openRow(row)
      SceneRecorder.settle()
      return
    end
  end
  error("no row titled " .. title)
end

---@param scene Scene
local function showPathAndUi(scene)
  scene:showPath(NO_NAMES_BELOW)
  scene.uiRoot:setVisibility(true)
end

-- Shows the scene's path, with no scenes below it, and its ui, and lays it out, as the navigation stack does for the scene it
-- draws, so a scene a test makes on its own names itself, plays its menu sounds and has a place for each element
---@generic T : Scene
---@param scene T
---@return T scene
function SceneRecorder.show(scene)
  showPathAndUi(scene)
  return TestScreen.layOutScene(scene)
end

return SceneRecorder
