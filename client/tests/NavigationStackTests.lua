local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local Transition = require("client.src.scenes.Transitions.Transition")
local ChallengeModeMenuScene = require("client.src.scenes.ChallengeModeMenuScene")
local TrainingMenuScene = require("client.src.scenes.TrainingMenuScene")
local UiElement = require("client.src.ui.UIElement")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local TestScreen = require("client.tests.TestScreen")
local ReleaseBuild = require("client.tests.ReleaseBuild")

-- Returns whether the stack's children are the scene's ui root and the hint bar over it alone
---@param navigationStack NavigationStack
---@param scene Scene
---@return boolean
local function isTheOnlySceneInTheTree(navigationStack, scene)
  local children = navigationStack.children
  return #children == 2 and tableUtils.contains(children, scene.uiRoot) and tableUtils.contains(children, navigationStack.hintBar)
end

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

  TestScreen.put(navigationStack):layOut()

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

  TestScreen.put(navigationStack):layOut()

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

  assert(isTheOnlySceneInTheTree(navigationStack, newScene), "only the new scene stays in the tree")
end

-- A scene that counts how often it is entered, left and refreshed
---@class CountingScene : Scene
---@field enterCount integer
---@field leaveCount integer
---@field refreshCount integer
---@field title string? its name in the path of the scenes above it
local CountingScene = class(function(self, name, title)
  self.name = name
  self.title = title
  self.enterCount = 0
  self.leaveCount = 0
  self.refreshCount = 0
end, Scene)

function CountingScene:getTitle()
  return self.title
end

function CountingScene:onEnter()
  self.enterCount = self.enterCount + 1
end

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
    popTo = function(stack, bottom)
      stack:popTo(bottom)
    end,
    popFrom = function(stack, _, middle)
      stack:popFrom(middle)
    end,
    replaceFrom = function(stack, _, middle)
      stack:replaceFrom(middle, namedScene("Replacement"))
      stack:pop()
    end,
  }
  for removalName, remove in pairs(removals) do
    local bottom, middle, top = CountingScene("Bottom"), CountingScene("Middle"), CountingScene("Top")
    local navigationStack = NavigationStack({})
    navigationStack:push(bottom)
    navigationStack:push(middle)
    navigationStack:push(top)

    remove(navigationStack, bottom, middle)
    navigationStack:popToTop()

    for sceneName, scene in pairs({Middle = middle, Top = top}) do
      assert(scene.leaveCount == 1, removalName .. " left " .. sceneName .. " " .. scene.leaveCount .. " times")
    end
    assert(bottom.leaveCount == 0, removalName .. " left the bottom scene")
  end
end

-- A change named without a transition is done before the call returns, so the next press already reaches the new scene
local function testASceneChangeWithoutATransitionIsDoneAtOnce()
  local below, top = CountingScene("Below"), CountingScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:push(below)

  navigationStack:push(top)

  assert(navigationStack:getActiveScene() == top, "the pushed scene should be active at once")
  assert(top.refreshCount == 1, "the pushed scene should be refreshed once, not " .. top.refreshCount .. " times")
  assert(isTheOnlySceneInTheTree(navigationStack, top), "only the pushed scene is in the tree")

  local isCallbackRun = false
  navigationStack:pop(nil, function()
    isCallbackRun = true
  end)

  assert(navigationStack:getActiveScene() == below, "the scene below should be active at once")
  assert(isCallbackRun, "the pop's callback should run at once")
  assert(below.refreshCount == 2, "the scene below should be refreshed again on becoming active")
end

-- popTo goes back to a scene itself, whatever its name, taking off only the scenes above it
local function testPopToGoesBackToTheSceneItself()
  local bottom, first, second, top = CountingScene("Bottom"), CountingScene("Same"), CountingScene("Same"), CountingScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:pushAll({bottom, first, second, top})
  local isCallbackRun = false

  navigationStack:popTo(first, nil, function()
    isCallbackRun = true
  end)

  assert(navigationStack:getActiveScene() == first, "the scene popped to should be active")
  assert(#navigationStack.scenes == 2, "only the scenes above it should be taken off, " .. #navigationStack.scenes .. " are left")
  assert(isCallbackRun, "the callback should run once the scene is shown")
  assert(first.leaveCount == 0 and second.leaveCount == 1 and top.leaveCount == 1, "each scene above it should be left once")
end

-- popToLowest goes back to the lowest scene of the class itself, or to the bottom scene when none is of it
local function testPopToLowestGoesBackToTheLowestSceneOfTheClass()
  local SubScene = class(function(self)
  end, CountingScene)
  local bottom, lowest, upper, top = namedScene("Bottom"), CountingScene("Lowest"), CountingScene("Upper"), SubScene("Top")
  local navigationStack = NavigationStack({})
  navigationStack:pushAll({bottom, lowest, upper, top})

  navigationStack:popToLowest(CountingScene)

  assert(navigationStack:getActiveScene() == lowest, "the lowest CountingScene should be active, not a subclass or one above")
  assert(upper.leaveCount == 1 and top.leaveCount == 1, "each scene above it should be left once")

  navigationStack:popToLowest(SubScene)

  assert(navigationStack:getActiveScene() == bottom, "with no SubScene on the stack the bottom scene should be active")
end

-- popFrom takes a scene off along with every scene above it, as leaving a menu that opened menus of its own does
local function testPopFromTakesTheSceneOffWithTheScenesAboveIt()
  local bottom, owner, ownersPage = CountingScene("Bottom"), CountingScene("Owner"), CountingScene("OwnersPage")
  local navigationStack = NavigationStack({})
  navigationStack:pushAll({bottom, owner, ownersPage})

  navigationStack:popFrom(owner)

  assert(navigationStack:getActiveScene() == bottom, "the scene below the one popped from should be active")
  assert(owner.leaveCount == 1 and ownersPage.leaveCount == 1, "the scene and the one above it should be left once")
end

-- replaceFrom puts a new scene in place of a scene and every scene above it, and enters it
local function testReplaceFromReplacesTheSceneAndTheScenesAboveIt()
  local bottom, owner, ownersPage = CountingScene("Bottom"), CountingScene("Owner"), CountingScene("OwnersPage")
  local replacement = CountingScene("Replacement")
  local navigationStack = NavigationStack({})
  navigationStack:pushAll({bottom, owner, ownersPage})

  navigationStack:replaceFrom(owner, replacement)

  assert(#navigationStack.scenes == 2 and navigationStack.scenes[1] == bottom, "only the scene below should stay")
  assert(navigationStack:getActiveScene() == replacement, "the new scene should be active")
  assert(replacement.enterCount == 1, "the new scene should be entered once, not " .. replacement.enterCount .. " times")
  assert(owner.leaveCount == 1 and ownersPage.leaveCount == 1, "the replaced scenes should be left once")
end

-- pushAll opens several scenes in one step, as a link deep into a menu does: each is entered, and only the last is shown
local function testPushAllPutsTheScenesOnInOrderAndShowsTheLast()
  local bottom = CountingScene("Bottom")
  local month, day, group = CountingScene("Month"), CountingScene("Day"), CountingScene("Group")
  local navigationStack = NavigationStack({})
  navigationStack:push(bottom)

  navigationStack:pushAll({month, day, group})

  assert(#navigationStack.scenes == 4 and navigationStack.scenes[2] == month and navigationStack.scenes[3] == day,
         "the scenes should be on the stack in their order")
  assert(navigationStack:getActiveScene() == group, "the last scene should be active")
  for name, scene in pairs({Month = month, Day = day, Group = group}) do
    assert(scene.enterCount == 1, name .. " should be entered once, not " .. scene.enterCount .. " times")
  end
  assert(group.refreshCount == 1 and month.refreshCount == 0 and day.refreshCount == 0, "only the scene shown is refreshed")
  assert(isTheOnlySceneInTheTree(navigationStack, group), "only the last scene is in the tree")
end

-- A scene pushed or put in place of another is entered once it is the active one
local function testPushAndReplaceEnterTheNewSceneOnceItIsActive()
  local bottom, pushed, replacement = CountingScene("Bottom"), CountingScene("Pushed"), CountingScene("Replacement")
  local navigationStack = NavigationStack({})
  navigationStack:push(bottom)
  local activeWhenEntered
  function pushed:onEnter()
    CountingScene.onEnter(self)
    activeWhenEntered = navigationStack:getActiveScene()
  end

  navigationStack:push(pushed)
  navigationStack:replace(replacement)
  navigationStack:pop()

  assert(pushed.enterCount == 1 and activeWhenEntered == pushed, "the pushed scene should be entered once it is active")
  assert(replacement.enterCount == 1, "the replacement should be entered once, not " .. replacement.enterCount .. " times")
  assert(bottom.enterCount == 1, "a scene shown again after a pop isn't entered again")
end

-- A scene put on with a transition is entered once the transition ends and it is shown, or once a change cuts the transition
-- short while the scene stays on the stack; a scene the change takes off was never shown and isn't entered
local function testAScenePutOnWithATransitionIsEnteredOnceItIsShown()
  local changes = {
    push = function(stack, scene, transition)
      stack:push(scene, transition)
    end,
    pushAll = function(stack, scene, transition)
      stack:pushAll({scene}, transition)
    end,
    replace = function(stack, scene, transition)
      stack:replace(scene, transition)
    end,
    replaceFrom = function(stack, scene, transition)
      stack:replaceFrom(stack.scenes[#stack.scenes], scene, transition)
    end,
  }
  for changeName, change in pairs(changes) do
    local bottom, entered = CountingScene("Bottom"), CountingScene("Entered")
    local navigationStack = NavigationStack({})
    navigationStack:push(bottom)
    navigationStack:push(CountingScene("Middle"))
    local activeWhenEntered
    function entered:onEnter()
      CountingScene.onEnter(self)
      activeWhenEntered = navigationStack:getActiveScene()
    end

    change(navigationStack, entered, Transition(0, 1))
    local enterCountWhileTransitioning = entered.enterCount
    navigationStack:updateSelf(2)

    assert(enterCountWhileTransitioning == 0, changeName .. " entered the scene before its transition ended")
    assert(entered.enterCount == 1 and activeWhenEntered == entered, changeName .. " should enter the scene once it is shown")

    local coveredByCutIn, takenOffByCutIn = CountingScene("CoveredByCutIn"), CountingScene("TakenOffByCutIn")
    change(navigationStack, coveredByCutIn, Transition(0, 1))
    navigationStack:push(CountingScene("CutIn"))
    navigationStack:push(takenOffByCutIn, Transition(0, 1))
    navigationStack:pop()

    assert(coveredByCutIn.enterCount == 1, changeName .. " entered a scene a cut in covered " .. coveredByCutIn.enterCount .. " times")
    assert(takenOffByCutIn.enterCount == 0, changeName .. " entered a scene a cut in took off")
  end
end

-- The path to a scene names the scenes below it that have a title, leaving out one the scene above it names too, as a day's
-- date names its month
local function testThePathNamesTheTitledScenesBelowAScene()
  local home, settings, audio = CountingScene("Home"), CountingScene("Settings", "Settings"), CountingScene("Audio", "Audio")
  local musicTest = CountingScene("MusicTest", "Music test")
  local navigationStack = NavigationStack({})
  navigationStack:pushAll({home, settings, audio, musicTest})

  local path = navigationStack:getPath(musicTest)
  assert(#path == 2 and path[1] == "Settings" and path[2] == "Audio", "the path is " .. table.concat(path, ", "))
  assert(#navigationStack:getPath(home) == 0, "nothing is below the bottom scene")
  assert(#navigationStack:getPath(CountingScene("Elsewhere", "Elsewhere")) == 0, "a scene not on the stack has no path")

  local replays, month = CountingScene("Replays", "Replays"), CountingScene("Month", "Dec 2026")
  local day = CountingScene("Day", "Sat Dec 5 2026")
  day.namesSceneBelow = true
  local group = CountingScene("Group", "Endless")
  navigationStack:popTo(home)
  navigationStack:pushAll({replays, month, day, group})
  path = navigationStack:getPath(group)
  assert(#path == 2 and path[1] == "Replays" and path[2] == "Sat Dec 5 2026", "the path is " .. table.concat(path, ", "))
end

-- A scene's crumb names the two nearest scenes below it
local function testACrumbNamesTheTwoNearestScenesBelow()
  local scene = Scene({})
  local crumb = scene:getCrumb({"Settings", "Profile", "Name"})
  assert(#crumb == 2 and crumb[1] == "Profile" and crumb[2] == "Name", "the crumb is " .. table.concat(crumb, ", "))
  crumb = scene:getCrumb({"Settings"})
  assert(#crumb == 1 and crumb[1] == "Settings", "the crumb is " .. table.concat(crumb, ", "))
  assert(#scene:getCrumb({}) == 0, "nothing below names nothing")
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

-- A scene whose hints name an action for opening something while it offers to
---@class OfferingScene : Scene
---@field offersOpen boolean
---@overload fun(): OfferingScene
local OfferingScene = class(function(self)
  self.name = "Offering"
  self.offersOpen = false
end, Scene)

function OfferingScene:getHintActions()
  return self.offersOpen and {"back", "open"} or {"back"}
end

-- An element whose scene offers to open something from the element's second update on
local OfferChanger = class(function(self, options)
  self.scene = options.scene
  self.updateCount = 0
end, UiElement)

function OfferChanger:updateSelf(dt)
  self.updateCount = self.updateCount + 1
  if self.updateCount == 2 then
    self.scene.offersOpen = true
    self.scene:tellHintsChanged()
  end
end

-- A hint the scene's ui adds while the stack updates is drawn the same frame, though the hint bar had its update already
local function testAHintAddedByTheScenesUiUpdateIsDrawnTheSameFrame()
  local scene = OfferingScene()
  scene.uiRoot:addChild(OfferChanger({scene = scene}))
  local navigationStack = NavigationStack({})
  navigationStack:push(scene)
  local screen = TestScreen.put(navigationStack)
  navigationStack:update(1 / 60)

  navigationStack:update(1 / 60)
  screen:layOut()

  assert(navigationStack.hintBar.hints[2].action == "open", "the scene's new action is named")
  navigationStack:draw()
end

local function testDrawingASceneBeforeItsLayoutIsAnError()
  local scene = Scene({})
  TestScreen.put(scene.uiRoot)
  local ok, err = pcall(scene.draw, scene)
  assert(not ok and tostring(err):find("a scene is drawn before its ui is laid out"), "drawing gave " .. tostring(err))
  scene:layOut()
  scene:draw()
end

-- A player's build draws nothing of a scene or the hint bar over it before their first layout, and all of it after
local function testAPlayersBuildDrawsNothingBeforeTheLayout()
  local drawCount = 0
  local scene = namedScene("Undrawn")
  function scene:getHintActions()
    return {"back"}
  end
  function scene:drawSelf()
    drawCount = drawCount + 1
  end
  local navigationStack = NavigationStack({})
  navigationStack:push(scene)
  local screen = TestScreen.put(navigationStack)
  assert(navigationStack.hintBar.isVisible, "the hint bar is shown over the scene")

  screen:draw()
  assert(drawCount == 0, "the scene is not drawn before its layout")

  screen:layOut()
  screen:draw()
  assert(drawCount == 1, "the scene is drawn after its layout")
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
testPopToGoesBackToTheSceneItself()
testPopToLowestGoesBackToTheLowestSceneOfTheClass()
testPopFromTakesTheSceneOffWithTheScenesAboveIt()
testReplaceFromReplacesTheSceneAndTheScenesAboveIt()
testPushAllPutsTheScenesOnInOrderAndShowsTheLast()
testPushAndReplaceEnterTheNewSceneOnceItIsActive()
testThePathNamesTheTitledScenesBelowAScene()
testACrumbNamesTheTwoNearestScenesBelow()
testASceneShownBeforeTheUpdateGetsPressesFromTheNextOne()
testASceneShownDuringTheUpdateGetsTheNextUpdatesPresses()
testASceneAPressTookOffTheStackIsNotUpdated()
testAChangeCuttingIntoATransitionRunsItsCallback()
testAScenePutOnWithATransitionIsEnteredOnceItIsShown()
testDrawingASceneBeforeItsLayoutIsAnError()
ReleaseBuild.run(testAPlayersBuildDrawsNothingBeforeTheLayout)
testAHintAddedByTheScenesUiUpdateIsDrawnTheSameFrame()
testTheStackFindsScenesByTheirExactClass()
