local touchHandler = require("client.src.ui.touchHandler")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local InputSource = require("client.src.input.InputSource")
local inputManager = require("client.src.inputManager")
local Player = require("client.src.Player")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ReleaseBuild = require("client.tests.ReleaseBuild")
local logger = require("common.lib.logger")

-- Returns a size by size element, floating at x, y in its parent when given a place
---@param size number
---@param x number?
---@param y number?
---@return UiElement
local function square(size, x, y)
  local floating = x and Layout.floatAt("leftTop", x, y) or nil
  return ui.UiElement({layoutRules = {sizing = Layout.fixedSize(size, size), floating = floating}})
end

-- Lays out the game's tree, holder included, as the frame before a touch does
local function layOut()
  GAME.uiRoot:layOut()
end

-- Runs the test with a 200 by 200 holder on top of everything at 100, 100, taking it away and ending the touch afterwards
---@param test fun(holder: UiElement)
local function withHolder(test)
  local holder = square(200, 100, 100)
  GAME.uiRoot:addChild(holder)
  local ok, err = pcall(test, holder)
  touchHandler:release(0, 0)
  holder:detach()
  if not ok then
    error(err, 0)
  end
end

-- Returns an element in the holder at the given place, recording each touch event it handles in calls
---@param parent UiElement
---@param x number
---@param y number
---@param events string[] the touch events it handles, such as onTouch and onRelease
---@param calls string[] where the events it receives are recorded, as "<name> <event> <x> <y>"
---@param name string
---@return UiElement
local function recordingElement(parent, x, y, events, calls, name)
  local element = square(50, x, y)
  for _, event in ipairs(events) do
    element[event] = function(_, eventX, eventY)
      calls[#calls + 1] = string.format("%s %s %g %g", name, event, eventX or 0, eventY or 0)
    end
  end
  parent:addChild(element)
  return element
end

local function assertCalls(calls, expected)
  local message = "received\n  " .. table.concat(calls, "\n  ") .. "\nexpected\n  " .. table.concat(expected, "\n  ")
  assert(#calls == #expected, message)
  for i = 1, #expected do
    assert(calls[i] == expected[i], message)
  end
end

local function testATouchGoesToTheTopmostElementUnderIt()
  withHolder(function(holder)
    local calls = {}
    recordingElement(holder, 0, 0, {"onTouch"}, calls, "below")
    recordingElement(holder, 20, 20, {"onTouch"}, calls, "above")
    layOut()
    touchHandler:touch(130, 130)

    assertCalls(calls, {"above onTouch 130 130"})
  end)
  logger.trace("passed test testATouchGoesToTheTopmostElementUnderIt")
end

-- A debug build stops at the overflow, so this runs as a release build
local function testAChildOutsideAParentThatDoesNotClipIsHit()
  withHolder(function(holder)
    local calls = {}
    recordingElement(holder, 250, 0, {"onTouch"}, calls, "outside")
    layOut()
    touchHandler:touch(360, 110)

    assertCalls(calls, {"outside onTouch 360 110"})
  end)
  logger.trace("passed test testAChildOutsideAParentThatDoesNotClipIsHit")
end

local function testAChildInTheFlowOutsideAParentThatClipsIsNotHit()
  withHolder(function(holder)
    local calls = {}
    holder:setLayoutRule("clip", {horizontal = true})
    holder:setLayoutRule("padding", {left = 250})
    local child = square(50)
    child.onTouch = function()
      calls[#calls + 1] = "cut off"
    end
    holder:addChild(child)
    layOut()
    touchHandler:touch(360, 110)

    assertCalls(calls, {})
  end)
  logger.trace("passed test testAChildInTheFlowOutsideAParentThatClipsIsNotHit")
end

local function testAFloatingChildOfAParentThatClipsIsHitOutsideItAndOverTheChildrenInItsFlow()
  withHolder(function(holder)
    local calls = {}
    holder:setLayoutRule("clip", {horizontal = true})
    recordingElement(holder, 150, 0, {"onTouch"}, calls, "floating")
    local inFlow = square(200)
    inFlow.onTouch = function()
      calls[#calls + 1] = "in flow"
    end
    holder:addChild(inFlow)
    recordingElement(holder, 250, 0, {"onTouch"}, calls, "outside")
    layOut()
    touchHandler:touch(260, 110)
    touchHandler:release(260, 110)
    touchHandler:touch(360, 110)

    assertCalls(calls, {"floating onTouch 260 110", "outside onTouch 360 110"})
  end)
  logger.trace("passed test testAFloatingChildOfAParentThatClipsIsHitOutsideItAndOverTheChildrenInItsFlow")
end

local function testATouchTheElementDoesNotHandleGoesToItsParent()
  withHolder(function(holder)
    local calls = {}
    local parent = recordingElement(holder, 0, 0, {"onTouch"}, calls, "parent")
    parent:setFixedSize(200, 200)
    recordingElement(parent, 10, 10, {"onRelease"}, calls, "child")
    layOut()
    touchHandler:touch(120, 120)

    assertCalls(calls, {"parent onTouch 120 120"})
  end)
  logger.trace("passed test testATouchTheElementDoesNotHandleGoesToItsParent")
end

local function testTheTouchedElementIsPressedUntilReleased()
  withHolder(function(holder)
    local element = recordingElement(holder, 0, 0, {"onRelease"}, {}, "button")
    layOut()
    touchHandler:touch(110, 110)
    assert(element.isPressed, "the element under the touch is pressed")
    touchHandler:release(110, 110)

    assert(not element.isPressed, "a released element is not pressed")
  end)
  logger.trace("passed test testTheTouchedElementIsPressedUntilReleased")
end

local function testAShortDragStillReleasesOnTheTouchedElement()
  withHolder(function(holder)
    local calls = {}
    local scroller = recordingElement(holder, 0, 0, {"onTouch", "onDrag", "onRelease"}, calls, "scroller")
    scroller:setFixedSize(200, 200)
    recordingElement(scroller, 0, 0, {"onRelease"}, calls, "button")
    layOut()
    touchHandler:touch(110, 110)
    touchHandler:drag(113, 112)
    touchHandler:release(113, 112)

    assertCalls(calls, {"scroller onTouch 110 110", "button onRelease 113 112"})
  end)
  logger.trace("passed test testAShortDragStillReleasesOnTheTouchedElement")
end

-- A parent that drags is told where the touch started when it takes over a touch a child took
local function testALongDragHandsTheTouchToTheParentThatDrags()
  withHolder(function(holder)
    local calls = {}
    local scroller = recordingElement(holder, 0, 0, {"onTouch", "onDrag", "onRelease"}, calls, "scroller")
    scroller:setFixedSize(200, 200)
    recordingElement(scroller, 0, 0, {"onTouch", "onRelease"}, calls, "button")
    layOut()
    touchHandler:touch(110, 110)
    touchHandler:drag(110, 140)
    touchHandler:release(110, 150)

    assertCalls(calls, {
      "button onTouch 110 110",
      "scroller onTouch 110 110",
      "scroller onDrag 110 140",
      "scroller onRelease 110 150",
    })
  end)
  logger.trace("passed test testALongDragHandsTheTouchToTheParentThatDrags")
end

local function testALongDragGoesToTheNearestParentThatDrags()
  withHolder(function(holder)
    local calls = {}
    local scroller = recordingElement(holder, 0, 0, {"onTouch", "onDrag", "onRelease"}, calls, "scroller")
    scroller:setFixedSize(200, 200)
    local button = recordingElement(scroller, 0, 0, {"onRelease"}, calls, "button")
    layOut()
    touchHandler:touch(110, 110)
    touchHandler:drag(110, 140)
    assert(not button.isPressed, "a button dragged off is no longer pressed")
    touchHandler:release(110, 150)

    assertCalls(calls, {
      "scroller onTouch 110 110",
      "scroller onDrag 110 140",
      "scroller onRelease 110 150",
    })
  end)
  logger.trace("passed test testALongDragGoesToTheNearestParentThatDrags")
end

local function testAnElementThatDragsGetsEveryDrag()
  withHolder(function(holder)
    local calls = {}
    recordingElement(holder, 0, 0, {"onTouch", "onDrag", "onRelease"}, calls, "slider")
    layOut()
    touchHandler:touch(110, 110)
    touchHandler:drag(112, 110)
    touchHandler:release(112, 110)

    assertCalls(calls, {"slider onTouch 110 110", "slider onDrag 112 110", "slider onRelease 112 110"})
  end)
  logger.trace("passed test testAnElementThatDragsGetsEveryDrag")
end

local function testATouchSelectsTheChildInAParentThatSelects()
  withHolder(function(holder)
    local selected
    local list = square(200)
    list.selectChild = function(_, child)
      selected = child
    end
    holder:addChild(list)
    local row = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(200, 50)}})
    list:addChild(row)
    recordingElement(row, 0, 0, {"onRelease"}, {}, "switch")
    layOut()
    touchHandler:touch(110, 110)

    assert(selected == row, "the list should select the row the touch is in")
  end)
  logger.trace("passed test testATouchSelectsTheChildInAParentThatSelects")
end

-- Runs the test like withHolder, with a player whose input device is touch
---@param test fun(holder: UiElement, player: Player)
local function withTouchPlayer(test)
  local player = Player("touch player", -1, true)
  player.playerNumber = 1
  player:restrictInputs(inputManager.getTouchInputConfiguration())
  local ok, err = pcall(withHolder, function(holder)
    test(holder, player)
  end)
  player:unrestrictInputs()
  if not ok then
    error(err, 0)
  end
end

local function testATapIsFromThePlayerWhoseInputDeviceIsTouch()
  withTouchPlayer(function(holder, player)
    local activatedBy
    local element = square(50, 0, 0)
    element.activate = function(_, inputSource)
      activatedBy = inputSource
    end
    holder:addChild(element)
    layOut()
    touchHandler:touch(110, 110)
    touchHandler:release(110, 110)

    assert(activatedBy == player.inputSource, "the tap should come from the touch player's source")
  end)
  logger.trace("passed test testATapIsFromThePlayerWhoseInputDeviceIsTouch")
end

local function testATouchPlayersGridCursorIsHidden()
  withTouchPlayer(function(holder, player)
    local grid = ui.Grid({unitSize = 50, gridWidth = 2, gridHeight = 1})
    for x = 1, 2 do
      local button = square(40)
      button.activate = function() end
      grid:createElementAt(x, 1, 1, 1, "button" .. x, button)
    end
    holder:addChild(grid)
    local frameImages = {{getDimensions = function() return 8, 8 end}, {getDimensions = function() return 8, 8 end}}
    local cursor = ui.GridCursor({grid = grid, player = player, frameImages = frameImages})
    holder:focusChild(cursor, player.inputSource)
    layOut()
    touchHandler:touch(175, 125)
    touchHandler:release(175, 125)

    local draws = 0
    local drawQuad = GraphicsUtil.drawQuad
    GraphicsUtil.drawQuad = function() draws = draws + 1 end
    local ok, err = pcall(function()
      for _ = 1, 32 do
        cursor:drawSelf()
      end
    end)
    GraphicsUtil.drawQuad = drawQuad
    assert(ok, err)
    assert(draws == 0, "a touch player's cursor should not be drawn")
    assert(cursor.selectedGridPos.x == 1, "a tap should not move the cursor")
  end)
  logger.trace("passed test testATouchPlayersGridCursorIsHidden")
end

local function testATouchOnAnElementHiddenSinceReleasesNothing()
  withHolder(function(holder)
    local calls = {}
    local element = recordingElement(holder, 0, 0, {"onDrag", "onRelease"}, calls, "button")
    layOut()
    touchHandler:touch(110, 110)
    holder:setVisibility(false)
    touchHandler:drag(130, 130)
    touchHandler:release(130, 130)

    assertCalls(calls, {})
    assert(not element.isPressed, "the touch should still end")
  end)
  logger.trace("passed test testATouchOnAnElementHiddenSinceReleasesNothing")
end

-- The navigation stack is disabled while a transition runs
local function testATouchOnAnElementUnderAParentDisabledSinceReleasesNothing()
  withHolder(function(holder)
    local calls = {}
    recordingElement(holder, 0, 0, {"onRelease", "onHold"}, calls, "button")
    layOut()
    touchHandler:touch(110, 110)
    holder.isEnabled = false
    touchHandler:update(1)
    touchHandler:release(110, 110)

    assertCalls(calls, {})
  end)
  logger.trace("passed test testATouchOnAnElementUnderAParentDisabledSinceReleasesNothing")
end

local function testAnElementOfTheSceneOnScreenIsHitThroughTheGamesTree()
  local calls = {}
  ---@class TouchedScene : Scene
  local scene = Scene({})
  scene.name = "TouchedScene"
  recordingElement(scene.uiRoot, 600, 600, {"onTouch"}, calls, "in scene")
  local navigationStack = NavigationStack({})
  -- over the game's own stack rather than beside it
  navigationStack:setLayoutRule("floating", Layout.floatAt("leftTop"))
  navigationStack:push(scene)
  navigationStack:updateSelf(1 / 60)
  GAME.uiRoot:addChild(navigationStack)
  layOut()
  touchHandler:touch(610, 610)
  touchHandler:release(610, 610)
  navigationStack:detach()

  assertCalls(calls, {"in scene onTouch 610 610"})
  logger.trace("passed test testAnElementOfTheSceneOnScreenIsHitThroughTheGamesTree")
end

local function testAClippingElementWithNothingToScrollTakesNoTouch()
  withHolder(function(holder)
    local calls = {}
    recordingElement(holder, 0, 0, {"onTouch"}, calls, "below")
    local clipping = square(50, 0, 0)
    clipping:setLayoutRule("clip", {vertical = true})
    holder:addChild(clipping)
    layOut()
    touchHandler:touch(110, 110)

    assertCalls(calls, {"below onTouch 110 110"})
  end)
  logger.trace("passed test testAClippingElementWithNothingToScrollTakesNoTouch")
end

-- Returns an element in the holder that records each time it is activated and by which input source
local function activatingElement(parent, x, y, calls, name)
  local element = square(50, x, y)
  element.activate = function(_, inputSource)
    calls[#calls + 1] = name .. " activate " .. (inputSource == InputSource.anyPlayer and "anyPlayer" or "other")
  end
  parent:addChild(element)
  return element
end

local function testATouchReleasedInsideTheElementActivatesIt()
  withHolder(function(holder)
    local calls = {}
    activatingElement(holder, 0, 0, calls, "button")
    layOut()

    touchHandler:touch(110, 110)
    assertCalls(calls, {})
    touchHandler:release(112, 112)

    assertCalls(calls, {"button activate anyPlayer"})
  end)
end

-- A button row is the button, so a tap on its title runs the row
local function testATapOnAButtonRowsTitleRunsTheRow()
  withHolder(function(holder)
    local runs = 0
    local row = ui.ButtonMenuItem({title = "tap", translate = false, leastWidth = 100, onClick = function()
      runs = runs + 1
    end})
    holder:addChild(row)
    layOut()
    local titleX, titleY = row.title:getScreenPos()
    local x, y = titleX + row.title.layoutRect.width / 2, titleY + row.title.layoutRect.height / 2

    touchHandler:touch(x, y)
    touchHandler:release(x, y)

    assert(runs == 1, "a tap on the title should run the row once, it ran " .. runs .. " times")
  end)
end

local function testATouchReleasedOutsideTheElementActivatesNothing()
  withHolder(function(holder)
    local calls = {}
    activatingElement(holder, 0, 0, calls, "button")
    layOut()

    touchHandler:touch(110, 110)
    touchHandler:release(110, 158)

    assertCalls(calls, {})
  end)
end

local function testTheHandlersOfTheParentsOfAnElementThatActivatesGetNoneOfItsTouch()
  withHolder(function(holder)
    local calls = {}
    local parent = recordingElement(holder, 0, 0, {"onTouch", "onRelease"}, calls, "parent")
    activatingElement(parent, 0, 0, calls, "button")
    layOut()

    touchHandler:touch(110, 110)
    touchHandler:release(110, 110)

    assertCalls(calls, {"button activate anyPlayer"})
  end)
end

local function testAnElementThatDragsIsReleasedAndThenActivated()
  withHolder(function(holder)
    local calls = {}
    local element = activatingElement(holder, 0, 0, calls, "slider")
    element.onRelease = function()
      calls[#calls + 1] = "slider onRelease"
    end
    layOut()

    touchHandler:touch(110, 110)
    touchHandler:release(110, 110)

    assertCalls(calls, {"slider onRelease", "slider activate anyPlayer"})
  end)
end

local function testAnElementItsReleaseHidNoLongerActivates()
  withHolder(function(holder)
    local calls = {}
    local element = activatingElement(holder, 0, 0, calls, "button")
    element.onRelease = function(self)
      self:setVisibility(false)
    end
    layOut()

    touchHandler:touch(110, 110)
    touchHandler:release(110, 110)

    assertCalls(calls, {})
  end)
end

local function testATouchAParentDragsDoesNotActivateTheElementItLandedOn()
  withHolder(function(holder)
    local calls = {}
    local parent = recordingElement(holder, 0, 0, {"onDrag", "onRelease"}, calls, "parent")
    parent:setLayoutRule("sizing", Layout.fixedSize(200, 200))
    local child = square(50, 0, 0)
    child.onTouch = function() end
    child.activate = function()
      calls[#calls + 1] = "child activate"
    end
    parent:addChild(child)
    layOut()

    touchHandler:touch(110, 110)
    touchHandler:drag(110, 140)
    touchHandler:release(110, 140)

    for _, call in ipairs(calls) do
      assert(call ~= "child activate", "a touch dragged away by a parent should not activate the element it landed on")
    end
  end)
end

testATouchGoesToTheTopmostElementUnderIt()
testATouchReleasedInsideTheElementActivatesIt()
testATapOnAButtonRowsTitleRunsTheRow()
testATouchReleasedOutsideTheElementActivatesNothing()
testTheHandlersOfTheParentsOfAnElementThatActivatesGetNoneOfItsTouch()
testAnElementThatDragsIsReleasedAndThenActivated()
testAnElementItsReleaseHidNoLongerActivates()
testATouchAParentDragsDoesNotActivateTheElementItLandedOn()
testAnElementOfTheSceneOnScreenIsHitThroughTheGamesTree()
testAClippingElementWithNothingToScrollTakesNoTouch()
ReleaseBuild.run(testAChildOutsideAParentThatDoesNotClipIsHit)
testAChildInTheFlowOutsideAParentThatClipsIsNotHit()
testAFloatingChildOfAParentThatClipsIsHitOutsideItAndOverTheChildrenInItsFlow()
testATouchTheElementDoesNotHandleGoesToItsParent()
testTheTouchedElementIsPressedUntilReleased()
testAShortDragStillReleasesOnTheTouchedElement()
testALongDragGoesToTheNearestParentThatDrags()
testALongDragHandsTheTouchToTheParentThatDrags()
testAnElementThatDragsGetsEveryDrag()
testATouchSelectsTheChildInAParentThatSelects()
testATapIsFromThePlayerWhoseInputDeviceIsTouch()
testATouchPlayersGridCursorIsHidden()
testATouchOnAnElementHiddenSinceReleasesNothing()
testATouchOnAnElementUnderAParentDisabledSinceReleasesNothing()
