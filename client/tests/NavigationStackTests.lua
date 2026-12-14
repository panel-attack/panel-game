local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local Transition = require("client.src.scenes.Transitions.Transition")
local ChallengeModeMenuScene = require("client.src.scenes.ChallengeModeMenuScene")
local LocalGameModeSelectionScene = require("client.src.scenes.LocalGameModeSelectionScene")
local TrainingMenuScene = require("client.src.scenes.TrainingMenuScene")
local UiElement = require("client.src.ui.UIElement")
local class = require("common.lib.class")

local SceneOverridingUpdate = class(function(self)
end, Scene)

function SceneOverridingUpdate:update(dt)
end

local SceneOverridingUpdateSelf = class(function(self)
end, Scene)

function SceneOverridingUpdateSelf:updateSelf(dt)
end

-- An element that counts the updates it gets
local UpdateCounter = class(function(self)
  self.updateCount = 0
end, UiElement)

function UpdateCounter:updateSelf(dt)
  self.updateCount = self.updateCount + 1
end

-- Returns how many updates an element in the scene's ui gets from one update of a navigation stack showing the scene
---@param scene table a scene
---@return integer
local function uiUpdatesPerStackUpdate(scene)
  -- the stack logs the name of a scene it is given
  scene.name = scene.name or "TestScene"
  local counter = UpdateCounter({})
  scene.uiRoot:addChild(counter)
  local navigationStack = NavigationStack({})
  navigationStack:push(scene)
  -- the first update ends the transition the push started
  navigationStack:update(1 / 60)
  counter.updateCount = 0

  navigationStack:update(1 / 60)

  return counter.updateCount
end

-- The stack updates the ui of the scene on top, so a scene can't leave it out or do it twice
local function testTheSceneOnTopHasItsUiUpdatedOnceHoweverItUpdates()
  local scenes = {
    {name = "a plain scene", scene = Scene({})},
    {name = "a scene overriding update", scene = SceneOverridingUpdate()},
    {name = "a scene overriding updateSelf", scene = SceneOverridingUpdateSelf()},
    {name = "the training menu", scene = TrainingMenuScene({})},
    {name = "the challenge mode menu", scene = ChallengeModeMenuScene({})},
    {name = "the local game mode selection", scene = LocalGameModeSelectionScene({})},
  }
  for _, case in ipairs(scenes) do
    local updateCount = uiUpdatesPerStackUpdate(case.scene)
    assert(updateCount == 1, "the ui of " .. case.name .. " was updated " .. updateCount .. " times in one update")
  end
end

local function testActiveSceneAnimatorRunsWhenTheSceneOverridesUpdate()
  local scene = SceneOverridingUpdate()
  local target = {value = 0}
  scene.animator:to(target, 1, {value = 1}):ease("linear")
  local navigationStack = NavigationStack({})
  navigationStack.scenes = {scene}

  navigationStack:updateSelf(0.5)

  assert(math.abs(target.value - 0.5) < 0.0001, "the active scene's animator should advance, got " .. target.value)
end

local function testActiveSceneAnimationPlaysWhenTheSceneOverridesUpdate()
  local scene = SceneOverridingUpdate()
  local playedOn
  scene.sceneAnimation = {play = function(_, animator) playedOn = animator end}
  local navigationStack = NavigationStack({})
  navigationStack.scenes = {scene}

  navigationStack:updateSelf(0.5)

  assert(playedOn == scene.animator, "the active scene's animation should play on the scene's animator")
end

---@param name string
---@return Scene
local function namedScene(name)
  ---@class NamedScene : Scene
  local scene = Scene({})
  scene.name = name
  return scene
end

local function testTheSceneOnTopIsInTheStacksTreeAndLaidOutWithIt()
  local below, top = namedScene("Below"), namedScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:push(below)
  navigationStack:updateSelf(1 / 60)
  navigationStack:push(top)
  navigationStack:updateSelf(1 / 60)

  navigationStack:layOut()

  assert(top.uiRoot.parent == navigationStack, "the scene on top should be a child of the navigation stack")
  assert(not top.uiRoot.layoutDirty and top.uiRoot.layoutRect.width > 0, "the scene on top should be laid out")
  assert(below.uiRoot.parent == nil and below.uiRoot.layoutDirty, "a scene that isn't shown waits for its next turn on top")
end

local function testATransitionIsLaidOutWithBothItsScenes()
  local oldScene, newScene = namedScene("Old"), namedScene("New")
  local transition = Transition(0, 1)
  local navigationStack = NavigationStack({})
  navigationStack:push(oldScene)
  navigationStack:updateSelf(1 / 60)
  navigationStack:push(newScene, transition)

  navigationStack:layOut()

  for name, root in pairs({transition = transition.uiRoot, old = oldScene.uiRoot, new = newScene.uiRoot}) do
    assert(root.parent == navigationStack and not root.layoutDirty, "the " .. name .. " ui should be laid out")
  end
end

local function testAFinishedTransitionLeavesOnlyTheSceneOnTopInTheTree()
  local oldScene, newScene = namedScene("Old"), namedScene("New")
  local navigationStack = NavigationStack({})
  navigationStack:push(oldScene)
  navigationStack:updateSelf(1 / 60)
  navigationStack:replace(newScene, Transition(0, 1))

  navigationStack:updateSelf(2)

  assert(#navigationStack.children == 1 and navigationStack.children[1] == newScene.uiRoot, "only the new scene stays in the tree")
end

-- A scene that counts how often it is left and refreshed
---@class CountingScene : Scene
---@field leaveCount integer
---@field refreshCount integer
local CountingScene = class(function(self, name)
  self.name = name
  self.leaveCount = 0
  self.refreshCount = 0
end, Scene)

function CountingScene:onLeave()
  self.leaveCount = self.leaveCount + 1
end

function CountingScene:refresh()
  self.refreshCount = self.refreshCount + 1
end

local function testPushingASceneWithTheTopsNameKeepsBoth()
  local first, second = namedScene("Same"), namedScene("Same")
  local navigationStack = NavigationStack({})
  navigationStack:push(first)
  navigationStack:push(second)

  assert(#navigationStack.scenes == 2, "both scenes should be on the stack, not " .. #navigationStack.scenes)
  assert(navigationStack.scenes[1] == first and navigationStack.scenes[2] == second, "the second is on top of the first")
end

-- Each way of taking scenes off the stack leaves every scene it takes off once, and no other
local function testEveryRemovalLeavesTheRemovedScenesOnce()
  local removals = {
    pop = function(stack)
      stack:pop()
    end,
    popToTop = function(stack)
      stack:popToTop()
    end,
    popToLowest = function(stack)
      stack:popToLowest(CountingScene)
    end,
    replace = function(stack)
      stack:replace(namedScene("Replacement"))
      stack:pop()
    end,
  }
  for removalName, remove in pairs(removals) do
    local bottom, middle, top = CountingScene("Bottom"), CountingScene("Middle"), CountingScene("Top")
    local navigationStack = NavigationStack({})
    navigationStack:push(bottom)
    navigationStack:push(middle)
    navigationStack:push(top)

    remove(navigationStack)
    navigationStack:popToTop()

    for sceneName, scene in pairs({Middle = middle, Top = top}) do
      assert(scene.leaveCount == 1, removalName .. " left " .. sceneName .. " " .. scene.leaveCount .. " times")
    end
    assert(bottom.leaveCount == 0, removalName .. " left the bottom scene")
  end
end

-- A change named without a transition is done before the call returns, so the next press already reaches the new scene
-- popToLowest goes back to the lowest scene of the class itself, or to the bottom scene when none is of it
local function testPopToLowestGoesBackToTheLowestSceneOfTheClass()
  local SubScene = class(function(self)
  end, CountingScene)
  local bottom, lowest, upper, top = namedScene("Bottom"), CountingScene("Lowest"), CountingScene("Upper"), SubScene("Top")
  local navigationStack = NavigationStack({})
  for _, scene in ipairs({bottom, lowest, upper, top}) do
    navigationStack:push(scene)
  end

  navigationStack:popToLowest(CountingScene)

  assert(navigationStack:getActiveScene() == lowest, "the lowest CountingScene should be active, not a subclass or one above")
  assert(upper.leaveCount == 1 and top.leaveCount == 1, "each scene above it should be left once")

  navigationStack:popToLowest(SubScene)

  assert(navigationStack:getActiveScene() == bottom, "with no SubScene on the stack the bottom scene should be active")
end

local function testASceneChangeWithoutATransitionIsDoneAtOnce()
  local below, top = CountingScene("Below"), CountingScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:push(below)

  navigationStack:push(top)

  assert(navigationStack:getActiveScene() == top, "the pushed scene should be active at once")
  assert(top.refreshCount == 1, "the pushed scene should be refreshed once, not " .. top.refreshCount .. " times")
  assert(#navigationStack.children == 1 and navigationStack.children[1] == top.uiRoot, "only the pushed scene is in the tree")

  local isCallbackRun = false
  navigationStack:pop(nil, function()
    isCallbackRun = true
  end)

  assert(navigationStack:getActiveScene() == below, "the scene below should be active at once")
  assert(isCallbackRun, "the pop's callback should run at once")
  assert(below.refreshCount == 2, "the scene below should be refreshed again on becoming active")
end

-- A scene that counts the updates it is given presses in
---@class PressCountingScene : Scene
---@field pressUpdateCount integer
local PressCountingScene = class(function(self, name)
  self.name = name
  self.pressUpdateCount = 0
end, Scene)

function PressCountingScene:dispatchPresses(dt)
  self.pressUpdateCount = self.pressUpdateCount + 1
end

-- A key event that leaves a scene, as escape in a text field, comes before the frame's update: the press already acted, so
-- the scene shown by it gets presses from the next update on
local function testASceneShownBeforeTheUpdateGetsPressesFromTheNextOne()
  local below, top = PressCountingScene("Below"), PressCountingScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:push(below)
  navigationStack:push(top)
  navigationStack:updateSelf(1 / 60)

  navigationStack:pop()
  navigationStack:updateSelf(1 / 60)

  assert(below.pressUpdateCount == 0, "the scene shown before the update should get no presses in it")
  navigationStack:updateSelf(1 / 60)
  assert(below.pressUpdateCount == 1, "the scene should get presses from the next update on")
end

-- A scene pushed by a press is pushed during the update, after the presses went out, so it gets the next update's presses
local function testASceneShownDuringTheUpdateGetsTheNextUpdatesPresses()
  local below, top = PressCountingScene("Below"), PressCountingScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:push(below)
  navigationStack:updateSelf(1 / 60)
  function below:update()
    navigationStack:push(top)
  end

  navigationStack:updateSelf(1 / 60)
  navigationStack:updateSelf(1 / 60)

  assert(top.pressUpdateCount == 1, "the pushed scene should get the next update's presses")
end

-- A scene a press takes off the stack runs no more of its logic in that update, as a game left from its pause menu has
-- released its match by then
local function testASceneAPressTookOffTheStackIsNotUpdated()
  local below, top = CountingScene("Below"), CountingScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:push(below)
  navigationStack:push(top)
  navigationStack:updateSelf(1 / 60)
  local topUpdateCount = 0
  function top:dispatchPresses()
    navigationStack:pop()
  end
  function top:update()
    topUpdateCount = topUpdateCount + 1
  end

  navigationStack:updateSelf(1 / 60)

  assert(topUpdateCount == 0, "the scene the press took off was updated " .. topUpdateCount .. " times")
end

-- A scene change made while a transition runs, as a controller plugged in during an error message, still runs what the
-- transition was to run once it ended, as shutting down the room the message leaves
local function testAChangeCuttingIntoATransitionRunsItsCallback()
  for _, cutInTransition in ipairs({false, true}) do
    local bottom, top = CountingScene("Bottom"), CountingScene("Top")
    local navigationStack = NavigationStack({})
    navigationStack:push(bottom)
    navigationStack:push(top)
    local callbackRunCount = 0
    navigationStack:pop(Transition(0, 1), function()
      callbackRunCount = callbackRunCount + 1
    end)

    navigationStack:push(CountingScene("CutIn"), cutInTransition and Transition(0, 1) or nil)
    navigationStack:updateSelf(2)

    assert(callbackRunCount == 1, "a cut in " .. (cutInTransition and "with" or "without") .. " a transition ran the callback "
           .. callbackRunCount .. " times")
  end
end

local function testDrawingASceneBeforeItsLayoutIsAnError()
  local scene = Scene({})
  local ok, err = pcall(scene.draw, scene)
  assert(not ok and tostring(err):find("a scene is drawn before its ui is laid out"), "drawing gave " .. tostring(err))
  scene:layOut()
  scene:draw()
end

-- isTopScene and containsScene tell a scene's class apart from a subclass of it, as the stack's callers check for one screen
local function testTheStackFindsScenesByTheirExactClass()
  local SubScene = class(function(self)
  end, ChallengeModeMenuScene)
  local navigationStack = NavigationStack({})
  navigationStack.scenes = {namedScene("Bottom"), ChallengeModeMenuScene({}), SubScene({})}

  assert(navigationStack:isTopScene(SubScene), "the top scene is a SubScene")
  assert(not navigationStack:isTopScene(ChallengeModeMenuScene), "a subclass on top isn't its parent class")
  assert(navigationStack:containsScene(ChallengeModeMenuScene), "a scene below the top is on the stack")
  assert(not navigationStack:containsScene(TrainingMenuScene), "no TrainingMenuScene is on the stack")
end

testActiveSceneAnimatorRunsWhenTheSceneOverridesUpdate()
testActiveSceneAnimationPlaysWhenTheSceneOverridesUpdate()
testTheSceneOnTopHasItsUiUpdatedOnceHoweverItUpdates()
testTheSceneOnTopIsInTheStacksTreeAndLaidOutWithIt()
testATransitionIsLaidOutWithBothItsScenes()
testAFinishedTransitionLeavesOnlyTheSceneOnTopInTheTree()
testPushingASceneWithTheTopsNameKeepsBoth()
testEveryRemovalLeavesTheRemovedScenesOnce()
testASceneChangeWithoutATransitionIsDoneAtOnce()
testPopToLowestGoesBackToTheLowestSceneOfTheClass()
testASceneShownBeforeTheUpdateGetsPressesFromTheNextOne()
testASceneShownDuringTheUpdateGetsTheNextUpdatesPresses()
testASceneAPressTookOffTheStackIsNotUpdated()
testAChangeCuttingIntoATransitionRunsItsCallback()
testDrawingASceneBeforeItsLayoutIsAnError()
testTheStackFindsScenesByTheirExactClass()
