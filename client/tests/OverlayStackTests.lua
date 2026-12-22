local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local BugReportScene = require("client.src.scenes.BugReportScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local inputManager = require("client.src.inputManager")
local touchHandler = require("client.src.ui.touchHandler")
local class = require("common.lib.class")
local SceneRecorder = require("client.tests.SceneRecorder")
local Player = require("client.src.Player")
local InputSource = require("client.src.input.InputSource")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local UIElement = require("client.src.ui.UIElement")

-- A scene with an element focused that counts the selects it gets, in all and by input source, and its updates, and
-- offers a hint. It takes the presses of the input sources, or of the any-player source without any.
local CountingScene = class(function(self, inputSources)
  self.selects = 0
  self.selectsOf = {}
  self.updates = 0
  self.inputSources = inputSources
  self.focusedElement = UIElement({})
  self.uiRoot:addChild(self.focusedElement)
  self.uiRoot:focusChild(self.focusedElement, InputSource.anyPlayer)
end, Scene)

CountingScene.name = "CountingScene"

function CountingScene:handlePress(inputSource)
  if inputSource:isPressed(UIKeyPress.SELECT) then
    self.selects = self.selects + 1
    self.selectsOf[inputSource] = (self.selectsOf[inputSource] or 0) + 1
    return true
  end
  return false
end

function CountingScene:getInputSources()
  return self.inputSources or Scene.getInputSources(self)
end

function CountingScene:updateSelf()
  self.updates = self.updates + 1
end

function CountingScene:getHintActions()
  return {"back"}
end

-- Runs one frame of the game's ui in which every device starts the press
---@param press UIKeyPress
local function updateWithPress(press)
  local isDown = inputManager.everyDevice.isDown
  isDown[press.keyName] = 1
  GAME.uiRoot:update(0)
  isDown[press.keyName] = nil
  GAME.uiRoot:layOut()
end

-- Runs one frame of the game's ui in which the key goes down
---@param key string
local function updateWithKey(key)
  inputManager.mappedKeys.isDown[key] = 1
  inputManager:updateKeyMaps()
  GAME.uiRoot:update(0)
  inputManager.mappedKeys.isDown[key] = nil
  inputManager:updateKeyMaps()
  GAME.uiRoot:layOut()
end

-- Runs one frame of the game's ui in which the player's own device starts a select
---@param player Player
local function updateWithSelectOf(player)
  updateWithKey(player.inputConfiguration[UIKeyPress.SELECT.keyName])
end

-- Runs the test with two local players who each have a device, on a scene that takes the presses of both and of any player,
-- under an overlay
---@param test fun(first: Player, second: Player, gameScene: table, overlayScene: table)
local function withOverlayOverTwoPlayers(test)
  local first, second = Player("First", -1, true), Player("Second", -1, true)
  first.playerNumber, second.playerNumber = 1, 2
  local selectKey = UIKeyPress.SELECT.keyName
  local secondsKey = inputManager.inputConfigurations[2][selectKey]
  inputManager.inputConfigurations[2][selectKey] = "f13"
  first:restrictInputs(inputManager.inputConfigurations[1])
  second:restrictInputs(inputManager.inputConfigurations[2])
  local gameScene = CountingScene({InputSource.anyPlayer, first.inputSource, second.inputSource})
  local overlayScene = CountingScene()
  SceneRecorder.runOnStack(gameScene, function()
    GAME.overlayStack:open(overlayScene)
    SceneRecorder.settle()
    test(first, second, gameScene, overlayScene)
    GAME.overlayStack:close()
  end)
  first:unrestrictInputs()
  second:unrestrictInputs()
  inputManager.inputConfigurations[2][selectKey] = secondsKey
  inputManager:updateKeyMaps()
end

-- Runs the test with a scene on the game's navigation stack and another open over it
---@param test fun(gameScene: table, overlayScene: table, gameStack: NavigationStack)
local function withOpenOverlay(test)
  local gameScene, overlayScene = CountingScene(), CountingScene()
  SceneRecorder.runOnStack(gameScene, function(recording)
    GAME.overlayStack:open(overlayScene)
    SceneRecorder.settle()
    test(gameScene, overlayScene, recording.stack --[[@as NavigationStack]])
    GAME.overlayStack:close()
  end)
end

local function theOverlayHasThePressesWhileTheGameGoesOn()
  withOpenOverlay(function(gameScene, overlayScene, gameStack)
    local updatesBefore = gameScene.updates
    updateWithPress(UIKeyPress.SELECT)
    assert(overlayScene.selects == 1 and gameScene.selects == 0, "The press should reach only the scene of the overlay")
    assert(gameScene.updates == updatesBefore + 1, "The scene under the overlay should go on")
    assert(not gameStack:isShowingHints(), "The hints of the scene without the presses should be hidden")

    GAME.overlayStack:close()
    updateWithPress(UIKeyPress.SELECT)
    assert(overlayScene.selects == 1 and gameScene.selects == 1, "Closing should give the presses back")
    assert(gameScene.uiRoot:getFocusedElement(InputSource.anyPlayer) == gameScene.focusedElement,
           "The scene should still have focused what it had")
    assert(gameStack:isShowingHints(), "Closing should show the scene's hints again")
  end)
end

local function theOverlayStaysOpenWhenTheGameChangesScenes()
  withOpenOverlay(function(gameScene, overlayScene, gameStack)
    local nextScene = CountingScene()
    gameStack:push(nextScene)
    SceneRecorder.settle()
    updateWithPress(UIKeyPress.SELECT)
    assert(gameStack:getActiveScene() == nextScene, "The game should have changed scenes")
    assert(GAME.overlayStack:getActiveScene() == overlayScene, "The overlay should show the same scene")
    assert(overlayScene.selects == 1 and nextScene.selects == 0, "The presses should stay with the overlay")
    assert(not gameStack:isShowingHints(), "The new scene's hints should be hidden too")
  end)
end

local function everyonesPressesGoToTheOverlay()
  withOverlayOverTwoPlayers(function(first, second, gameScene, overlayScene)
    updateWithSelectOf(first)
    updateWithSelectOf(second)
    assert(overlayScene.selects == 2, "Each player's press should reach the overlay once")
    assert(gameScene.selects == 0, "No player's press should reach the game under the overlay")

    GAME.overlayStack:close()
    updateWithSelectOf(second)
    assert(gameScene.selectsOf[second.inputSource] == 1, "Closing should give a player's presses back to the game")
  end)
end

local function aMessageUnderTheOverlayIsNotSkipped()
  withOpenOverlay(function(_, overlayScene, gameStack)
    local transition = MessageTransition(0, 10, "message", false)
    gameStack:push(CountingScene(), transition)
    GAME.uiRoot:update(5)
    updateWithPress(UIKeyPress.SELECT)
    assert(gameStack.transition == transition, "A press on the overlay should not skip the message under it")
    assert(overlayScene.selects == 1, "The press should reach the overlay")
    GAME.overlayStack:close()
    updateWithPress(UIKeyPress.SELECT)
    assert(gameStack.transition == nil, "A press should skip the message once the overlay is closed")
  end)
end

local function backFromTheOnlySceneClosesTheOverlay()
  withOpenOverlay(function(_, overlayScene, gameStack)
    local second = CountingScene()
    overlayScene.navigationStack:push(second)
    second:pop()
    assert(GAME.overlayStack:getActiveScene() == overlayScene, "A back should show the scene below on the overlay")
    overlayScene:pop()
    assert(not GAME.overlayStack:isOpen() and not GAME.overlayStack.isVisible, "A back from the only scene should close the overlay")
    assert(#gameStack.scenes == 1, "The game's own scenes should be left alone")
  end)
end

local function leavingTheBottomSceneClosesTheScenesAboveItToo()
  withOpenOverlay(function(_, overlayScene)
    GAME.overlayStack:push(CountingScene())
    GAME.overlayStack:popFrom(overlayScene)
    assert(not GAME.overlayStack:isOpen(), "Leaving the bottom scene should close the overlay")
  end)
end

local function onlyOneThingIsOpenAtATime()
  withOpenOverlay(function(_, overlayScene)
    GAME.overlayStack:open(CountingScene())
    assert(#GAME.overlayStack.scenes == 1 and GAME.overlayStack:getActiveScene() == overlayScene)
  end)
end

local function touchesStayOnTheOverlay()
  local gameScene, touches = CountingScene(), 0
  gameScene.uiRoot.onTouch = function()
    touches = touches + 1
    return true
  end
  local gameStack = SceneRecorder.swapGameStack(NavigationStack({}))
  GAME.navigationStack:push(gameScene)
  GAME.overlayStack:open(CountingScene())
  SceneRecorder.settle()
  touchHandler:touch(300, 300)
  touchHandler:release(300, 300)
  local touchesWhileOpen = touches
  GAME.overlayStack:close()
  touchHandler:touch(300, 300)
  touchHandler:release(300, 300)
  SceneRecorder.swapGameStack(gameStack)

  assert(touchesWhileOpen == 0, "A touch should not reach the game under the overlay")
  assert(touches == 1, "A touch should reach the game again once the overlay is closed")
end

local function theDebugSettingsOpenAndCloseOverTheGame()
  SceneRecorder.runOnStack(CountingScene(), function(recording)
    GAME:toggleDebugSettings()
    SceneRecorder.settle()
    local settings = GAME.overlayStack:getActiveScene()
    assert(settings and settings.page and #settings.page.shownRows > 0, "The debug settings should be open")
    assert(#recording.stack.scenes == 1, "The game's own scenes should be left alone")
    GAME:toggleDebugSettings()
    assert(not GAME.overlayStack:isOpen(), "Toggling again should close them")

    local bugReport = BugReportScene({reportedScene = CountingScene()})
    GAME.overlayStack:open(bugReport)
    GAME:toggleDebugSettings()
    assert(GAME.overlayStack:getActiveScene() == bugReport, "Toggling them should leave a bug report open")
    GAME.overlayStack:close()
  end)
end

theOverlayHasThePressesWhileTheGameGoesOn()
theOverlayStaysOpenWhenTheGameChangesScenes()
everyonesPressesGoToTheOverlay()
aMessageUnderTheOverlayIsNotSkipped()
backFromTheOnlySceneClosesTheOverlay()
leavingTheBottomSceneClosesTheScenesAboveItToo()
onlyOneThingIsOpenAtATime()
touchesStayOnTheOverlay()
theDebugSettingsOpenAndCloseOverTheGame()
