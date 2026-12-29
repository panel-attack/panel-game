local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local StackPanel = require("client.src.ui.StackPanel")
local MultiPlayerSelectionWrapper = require("client.src.ui.MultiPlayerSelectionWrapper")
local Grid = require("client.src.ui.Grid")
local GridCursor = require("client.src.ui.GridCursor")
local PagedUniGrid = require("client.src.ui.PagedUniGrid")
local InputField = require("client.src.ui.InputField")
local Menu = require("client.src.ui.Menu")
local ButtonMenuItem = require("client.src.ui.ButtonMenuItem")
local SliderMenuItem = require("client.src.ui.SliderMenuItem")
local SwitchMenuItem = require("client.src.ui.SwitchMenuItem")
local Slider = require("client.src.ui.Slider")
local TextButton = require("client.src.ui.TextButton")
local Label = require("client.src.ui.Label")
local BoolSelector = require("client.src.ui.BoolSelector")
local MenuSwitch = require("client.src.ui.MenuSwitch")
local Carousel = require("client.src.ui.Carousel")
local ScrollText = require("client.src.ui.ScrollText")
local CharacterSelectScene = require("client.src.scenes.CharacterSelectScene")
local InputSource = require("client.src.input.InputSource")
local inputManager = require("client.src.inputManager")
local UIKeyPress = require("client.src.input.UIKeyPress")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")
local touchHandler = require("client.src.ui.touchHandler")

-- an element that counts the frames it is offered presses, uses them if told to, and resigns its focus when told to
local function createRecordingElement(usesPresses)
  local element = UIElement({})
  element.received = {}
  element.resignOnNextPress = {}
  element.handlePress = function(self, inputSource)
    self.received[inputSource] = (self.received[inputSource] or 0) + 1
    if self.resignOnNextPress[inputSource] then
      self.resignOnNextPress[inputSource] = nil
      self:resignFocus(inputSource)
      return true
    end
    return usesPresses == true
  end
  return element
end

local function testEditingAnInputFieldKeepsHasFocusAMethod()
  local field = InputField({})

  field:startEditing()
  assert(field.isEditing, "startEditing should mark the field as editing")
  assert(type(field.hasFocus) == "function", "editing should not replace the hasFocus method")
  field:stopEditing()
  assert(not field.isEditing, "stopEditing should clear the editing mark")
end

local function testAPressGoesToTheEndOfTheFocusChainFirst()
  local source = TestInput.playerSource()
  local root = createRecordingElement(true)
  local middle = createRecordingElement(true)
  local deepest = createRecordingElement(true)
  root:focusChild(middle, source)
  middle:focusChild(deepest, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(deepest.received[source] == 1, "the end of the focus chain should be offered the press")
  assert(middle.received[source] == nil and root.received[source] == nil, "a press that was used should go no further up the chain")
end

local function testAPressNobodyUsedClimbsTheChainOnce()
  local source = TestInput.playerSource()
  local root = createRecordingElement()
  local middle = createRecordingElement()
  local deepest = createRecordingElement()
  root:focusChild(middle, source)
  middle:focusChild(deepest, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(deepest.received[source] == 1 and middle.received[source] == 1 and root.received[source] == 1,
    "each element of the chain should be offered an unused press exactly once")
end

local function testAPressOutsideTheChainIsNotOffered()
  local source = TestInput.playerSource()
  local other = TestInput.playerSource()
  local root = createRecordingElement()
  local focused = createRecordingElement()
  local unfocused = createRecordingElement()
  root:addChild(unfocused)
  root:focusChild(focused, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(unfocused.received[source] == nil, "an element the source has not focused should get none of its presses")
  assert(focused.received[other] == nil, "an element should get no presses of a source that has not focused it")
end

local function testSelectActivatesAndBackGoesBack()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local element = UIElement({})
  local activations, backs = 0, 0
  element.activate = function(_, inputSource)
    assert(inputSource == source, "activate should be told whose select it was")
    activations = activations + 1
  end
  element.back = function()
    backs = backs + 1
  end
  root:focusChild(element, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(activations == 1 and backs == 0, "a select should run the activate action")
  TestInput.dispatch(root, source, UIKeyPress.BACK)
  assert(activations == 1 and backs == 1, "a back should run the back action")
  TestInput.dispatch(root, source, UIKeyPress.LEFT)
  TestInput.dispatch(root, source)
  assert(activations == 1 and backs == 1, "no other press and no frame without one should run an action")
end

local function testAnActionOnlyRunsOnTheFirstElementThatHasOne()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local child = UIElement({})
  local rootBacks, childActivations, rootActivations = 0, 0, 0
  root.back = function() rootBacks = rootBacks + 1 end
  root.activate = function() rootActivations = rootActivations + 1 end
  child.activate = function() childActivations = childActivations + 1 end
  root:focusChild(child, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  TestInput.dispatch(root, source, UIKeyPress.BACK)

  assert(childActivations == 1 and rootActivations == 0, "a select should activate the deepest element with an activate action only")
  assert(rootBacks == 1, "a back should reach the closest element up the chain that has a back action")
end

local function testHandlePressWinsOverActivate()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local element = createRecordingElement(true)
  local activations = 0
  element.activate = function() activations = activations + 1 end
  root:focusChild(element, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(activations == 0, "an element that used the select in handlePress should not also be activated")
end

local function testADisabledElementEndsTheChainAboveIt()
  local source = TestInput.playerSource()
  local root = createRecordingElement()
  local disabled = createRecordingElement()
  disabled.isEnabled = false
  root:focusChild(disabled, source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(disabled.received[source] == nil, "a disabled element should be offered no presses")
  assert(root.received[source] == 1, "the element above a disabled one should be the end of the chain")
end

local function testTwoSourcesFocusTheSameElementIndependently()
  local p1 = TestInput.playerSource()
  local p2 = TestInput.playerSource()
  local p1Cursor = createRecordingElement()
  local p2Cursor = createRecordingElement()
  local shared = createRecordingElement(true)
  p1Cursor:focusChild(shared, p1)
  p2Cursor:focusChild(shared, p2)

  shared.resignOnNextPress[p2] = true
  TestInput.dispatch(p2Cursor, p2)
  TestInput.dispatch(p1Cursor, p1)
  TestInput.dispatch(p2Cursor, p2)

  assert(p2Cursor.received[p2] == 1, "p2's cursor should have p2's focus again after the shared element resigned it")
  assert(shared:hasFocus(p1) and not shared:hasFocus(p2), "p2 resigning should not take p1's focus")
  assert(p1Cursor.received[p1] == nil, "p1's presses should still be used by the shared element")
end

local function testResigningFocusGivesItToTheElementThatFocused()
  local source = TestInput.playerSource()
  local root = createRecordingElement()
  local middle = createRecordingElement(true)
  local deepest = createRecordingElement(true)
  root:focusChild(middle, source)
  middle:focusChild(deepest, source)

  deepest:resignFocus(source)
  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(middle:hasFocus(source) and not deepest:hasFocus(source), "the focus should go up one")
  assert(middle.received[source] == 1 and deepest.received[source] == nil, "the presses should go to the element with the focus")
  deepest:resignFocus(source)
  assert(middle:hasFocus(source), "resigning a focus an element does not have should change nothing")
end

local function testOnlyTheDeepestFocusedElementHasFocus()
  local p1 = TestInput.playerSource()
  local p2 = TestInput.playerSource()
  local root = UIElement({})
  root.isFocusRoot = true
  local middle, deepest = UIElement({}), UIElement({})
  assert(root:hasFocus(p1), "the root has the focus while nothing else does")
  assert(not middle:hasFocus(p1), "nothing has focused the element yet")

  root:focusChild(middle, p1)
  middle:focusChild(deepest, p1)

  assert(deepest:hasFocus(p1), "the deepest focused element has the focus")
  assert(not middle:hasFocus(p1) and not root:hasFocus(p1), "the elements above it do not")
  assert(root:hasFocus(p2) and not deepest:hasFocus(p2), "each source has a focus of its own")
end

local function testTheRootCannotResignItsFocus()
  local source = TestInput.playerSource()
  local root = UIElement({})
  root.isFocusRoot = true

  root:resignFocus(source)

  assert(root:hasFocus(source), "something always has the focus")
end

local function testFocusingAChildDropsWhatWasFocusedBelow()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local first, inner, second = UIElement({}), UIElement({}), UIElement({})
  root:focusChild(first, source)
  first:focusChild(inner, source)

  root:focusChild(second, source)
  assert(second:hasFocus(source) and not inner:hasFocus(source), "focusing another child should take the focus from the old one")
  root:focusChild(first, source)

  assert(first:hasFocus(source), "a child focused again should have the focus itself")
  assert(not inner:hasFocus(source), "what it focused before should not have it back")
end

-- an element that writes its focus callbacks to the log
local function createLoggingElement(name, log)
  local element = UIElement({})
  element.onFocus = function() log[#log + 1] = name .. " onFocus" end
  element.onFocusLost = function() log[#log + 1] = name .. " onFocusLost" end
  return element
end

local function testFocusCallbacksFollowWhatIsPushedAndPopped()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local log = {}
  local first, inner, second = createLoggingElement("first", log), createLoggingElement("inner", log), createLoggingElement("second", log)
  root:focusChild(first, source)
  first:focusChild(inner, source)
  root:focusChild(second, source)
  second:resignFocus(source)

  local expected = "first onFocus, inner onFocus, inner onFocusLost, first onFocusLost, second onFocus, second onFocusLost"
  assert(table.concat(log, ", ") == expected, "unexpected callbacks: " .. table.concat(log, ", "))
end

local function testFocusingTheDeepestFocusedChildAgainDoesNothing()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local log = {}
  local child = createLoggingElement("child", log)
  root:focusChild(child, source)
  root:focusChild(child, source)

  assert(#log == 1, "the deepest focused child should not lose or gain the focus again: " .. table.concat(log, ", "))
end

local function testAScrollTextKeepsItsDirectionsAndIgnoresASelect()
  local source = TestInput.playerSource()
  local root = createRecordingElement()
  local text = ScrollText({label = Label.createBody({text = "t", translate = false})})
  root:focusChild(text, source)

  TestInput.dispatch(root, source, UIKeyPress.DOWN)
  assert(root.received[source] == nil, "a direction the text scrolled with should go no further")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(text:hasFocus(source), "a select should do nothing to the text")
end

local function createMenu(itemCount)
  local items = {}
  for i = 1, itemCount do
    items[i] = ButtonMenuItem({title = "item" .. i, translate = false, onClick = function(row)
      row.clicks = (row.clicks or 0) + 1
    end})
  end
  return Menu({menuItems = items}), items
end

local function testAMenuFocusesItsSelectedItem()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local menu, items = createMenu(3)
  root:focusChild(menu, source)

  TestInput.dispatch(root, source, UIKeyPress.DOWN)
  assert(menu.selectedIndex == 2, "down should select the next item")
  assert(items[2]:hasFocus(source), "the selected item should have the focus")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(items[2].clicks == 1 and not items[1].clicks, "a select should run the selected item")
  TestInput.dispatch(root, source, UIKeyPress.UP)
  assert(menu.selectedIndex == 1, "up should select the previous item")
  menu.menuItems[1].isEnabled = false
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(not items[1].clicks, "a disabled item should take no presses")
end

local function testAMenuMovesTheFocusWhenItsItemsChange()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local menu, items = createMenu(3)
  menu:setSelectedIndex(2)
  assert(not items[2]:hasFocus(source), "a menu without the focus should give none")
  root:focusChild(menu, source)
  assert(items[2]:hasFocus(source), "a focused menu should focus its selected item")

  menu:removeMenuItemAtIndex(2)
  assert(items[1]:hasFocus(source), "removing the selected item should focus the one selected instead")
  menu:removeMenuItemAtIndex(2)
  menu:removeMenuItemAtIndex(1)
  assert(menu:hasFocus(source), "an empty menu should keep the focus itself")
  menu:addMenuItem(1, items[2])

  assert(items[2]:hasFocus(source), "an item added to an empty menu should be focused")
end

local function testBackInAMenuGoesToItsLastItemAndThenActivatesIt()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local menu, items = createMenu(3)
  root:focusChild(menu, source)

  TestInput.dispatch(root, source, UIKeyPress.BACK)
  assert(menu.selectedIndex == 3 and not items[3].clicks, "a back should first go to the last item")
  TestInput.dispatch(root, source, UIKeyPress.BACK)
  assert(items[3].clicks == 1, "a back on the last item should activate it")
end

local function testAControlInAMenuItemGetsItsItemsPresses()
  local source = TestInput.playerSource()
  local root = UIElement({})
  local slider = Slider({min = 1, max = 10, value = 5})
  local selector = MenuSwitch({})
  local menu = Menu({menuItems = {SliderMenuItem({title = "slider", translate = false, slider = slider}),
    SwitchMenuItem({title = "bool", translate = false, switch = selector})}})
  root:focusChild(menu, source)

  TestInput.dispatch(root, source, UIKeyPress.RIGHT)
  assert(slider.value == 6, "right on a slider item should raise the slider, which is at " .. slider.value)
  TestInput.dispatch(root, source, UIKeyPress.DOWN)
  assert(menu.selectedIndex == 2, "a press the slider has no use for should reach the menu")
  assert(selector:hasFocus(source), "a selected toggle should have the focus")
  TestInput.dispatch(root, source, UIKeyPress.RIGHT)
  assert(selector.value == false, "a direction should not change a toggle")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(selector.value == true and selector:hasFocus(source), "a select on a toggle in a menu should flip it")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(selector.value == false, "every select on a toggle should flip it")
  TestInput.dispatch(root, source, UIKeyPress.UP)
  assert(menu.selectedIndex == 1, "a direction the toggle has no use for should reach the menu")
  assert(slider.value == 6, "an item the selection moved off should get no more presses")
end

local FRAME_IMAGES = {{getDimensions = function() return 8, 8 end}}

local function createClickCountingButton()
  local button
  button = TextButton({label = Label.createBody({text = "b", translate = false}), onClick = function()
    button.clicks = (button.clicks or 0) + 1
  end})
  return button
end

local function testAGridCursorFocusesTheCellItIsOn()
  local source = TestInput.playerSource()
  local grid = Grid({unitSize = 8, gridWidth = 2, gridHeight = 1})
  local left, right = createClickCountingButton(), createClickCountingButton()
  grid:createElementAt(1, 1, 1, 1, "left", left)
  grid:createElementAt(2, 1, 1, 1, "right", right)
  local cursor = GridCursor({grid = grid, player = source.player, frameImages = FRAME_IMAGES})
  local backs = 0
  cursor.back = function() backs = backs + 1 end
  local root = UIElement({})
  root:focusChild(cursor, source)

  TestInput.dispatch(root, source, UIKeyPress.RIGHT)
  assert(right:hasFocus(source), "the content of the cell the cursor is on should have the focus")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(right.clicks == 1 and not left.clicks, "a select should activate the content of the cell the cursor is on")
  TestInput.dispatch(root, source, UIKeyPress.BACK)
  assert(backs == 1, "a back nothing in the cell uses should run the cursor's back action")
end

local function createToggle()
  return BoolSelector({})
end

local function createThreePassengerCarousel()
  local passengers = {}
  for i = 1, 3 do
    passengers[i] = {id = "passenger" .. i, uiElement = UIElement({})}
  end
  return Carousel({passengers = passengers})
end

-- a wrapper holding a selector per player in the top left cell of a 2 by 2 grid, with a cursor per player on it
local function createSharedSelectorGrid(sources, createSelector)
  local wrapper = MultiPlayerSelectionWrapper({alignment = "top"})
  local selectors = {}
  local grid = Grid({unitSize = 8, gridWidth = 2, gridHeight = 2})
  grid:createElementAt(1, 1, 1, 1, "selector", wrapper)
  grid:createElementAt(2, 1, 1, 1, "right", createClickCountingButton())
  grid:createElementAt(1, 2, 1, 1, "below", createClickCountingButton())
  local root = UIElement({})
  local cursors = {}
  for i, source in ipairs(sources) do
    selectors[i] = createSelector()
    local container = UIElement({})
    container:addChild(selectors[i])
    wrapper:addElement(container, source.player, selectors[i])
    cursors[i] = GridCursor({grid = grid, player = source.player, frameImages = FRAME_IMAGES})
    root:focusChild(cursors[i], source)
  end
  return root, cursors, selectors, wrapper
end

local function testACursorOnASharedToggleCellFocusesThatPlayersToggle()
  local source = TestInput.playerSource()
  local root, cursors, selectors, wrapper = createSharedSelectorGrid({source}, createToggle)
  local toggle, position = selectors[1], cursors[1].selectedGridPos

  assert(toggle:hasFocus(source), "the cursor on the cell should focus the player's toggle")
  assert(not wrapper:isAPlayerSelecting(), "a toggle under a cursor is not one a player has entered")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(toggle.value == true and toggle:hasFocus(source), "a select should flip the toggle and leave it focused")
  TestInput.dispatch(root, source, UIKeyPress.RIGHT)
  assert(position.x == 2 and toggle.value == true, "a direction should move the cursor off the toggle")
  TestInput.dispatch(root, source, UIKeyPress.LEFT)
  assert(position.x == 1 and toggle:hasFocus(source), "the cursor coming back should focus the toggle again")
  TestInput.dispatch(root, source, UIKeyPress.DOWN)
  assert(position.y == 2 and not toggle:hasFocus(source), "every direction should move the cursor off the toggle")
end

local function testASharedCarouselIsOnlyFocusedByASelect()
  local source = TestInput.playerSource()
  local root, cursors, selectors, wrapper = createSharedSelectorGrid({source}, createThreePassengerCarousel)
  local carousel, position = selectors[1], cursors[1].selectedGridPos

  assert(wrapper:hasFocus(source), "the cursor on the cell should not focus the carousel")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(carousel:hasFocus(source) and wrapper:isAPlayerSelecting(), "a select should focus the player's carousel")
  for _, press in ipairs({UIKeyPress.RIGHT, UIKeyPress.DOWN, UIKeyPress.UP}) do
    TestInput.dispatch(root, source, press)
  end
  assert(carousel.selectedId == 2, "right should spin the focused carousel")
  assert(position.x == 1 and position.y == 1, "the cursor should stay while a carousel has the focus")
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  assert(wrapper:hasFocus(source), "a select should give the focus back to the cell")
end

-- local 2P character select (#606): both players use the same selector, and one leaving it must not free the other
local function testOnePlayerLeavingASharedSelectorKeepsTheOtherIn()
  local p1 = TestInput.playerSource()
  local p2 = TestInput.playerSource()
  local root, _, selectors, wrapper = createSharedSelectorGrid({p1, p2}, createThreePassengerCarousel)
  TestInput.dispatch(root, p1, UIKeyPress.SELECT)
  TestInput.dispatch(root, p2, UIKeyPress.SELECT)
  assert(selectors[1]:hasFocus(p1) and selectors[2]:hasFocus(p2), "each player should be in their own selector")
  assert(not selectors[1]:hasFocus(p2) and not selectors[2]:hasFocus(p1), "neither should be in the other's")

  TestInput.dispatch(root, p1, UIKeyPress.BACK)
  assert(wrapper:hasFocus(p1), "p1 leaving should put p1 back on the cell")
  assert(selectors[2]:hasFocus(p2), "p1 leaving should not take p2 out of the selector")
  TestInput.dispatch(root, p2, UIKeyPress.RIGHT)

  assert(selectors[2].selectedId == 2 and selectors[1].selectedId == 1, "p2's presses should still reach p2's selector only")
end

local function createPagedGridUnderACursor(source)
  local grid = Grid({unitSize = 8, gridWidth = 2, gridHeight = 1})
  local pagedGrid = PagedUniGrid({unitSize = 8, gridWidth = 1, gridHeight = 1})
  local buttons = {createClickCountingButton(), createClickCountingButton()}
  for _, button in ipairs(buttons) do
    pagedGrid:addElement(button)
  end
  grid:createElementAt(1, 1, 1, 1, "paged", pagedGrid)
  grid:createElementAt(2, 1, 1, 1, "other", createClickCountingButton())
  local cursor = GridCursor({grid = grid, player = source.player, frameImages = FRAME_IMAGES, translateSubGrids = true})
  -- as character select connects its cursors
  pagedGrid:connectSignal("pageTurned", cursor, cursor.focusCellContent)
  local root = UIElement({})
  root:focusChild(cursor, source)
  return root, pagedGrid, buttons
end

local function testASelectAfterAPageTurnActivatesTheNewPage()
  local source = TestInput.playerSource()
  local root, pagedGrid, buttons = createPagedGridUnderACursor(source)

  pagedGrid:turnPage(1)
  TestInput.dispatch(root, source, UIKeyPress.SELECT)

  assert(buttons[2].clicks == 1 and not buttons[1].clicks, "a select should activate what the cursor is on after the turn")
end

-- runs CharacterSelectScene's handling of the presses its ui left over, with the any-player source making the press
local function pressInCharacterSelect(scene, press)
  ---@type {isDown: table, isPressed: table}
  local everyDevice = inputManager.everyDevice
  local isDown = everyDevice.isDown[press.keyName]
  everyDevice.isDown[press.keyName] = true
  local used = CharacterSelectScene.handlePress(scene, InputSource.anyPlayer, 0)
  everyDevice.isDown[press.keyName] = isDown
  return used
end

local function testTheRaiseKeysTurnTheCharacterPageFromAnywhereInCharacterSelect()
  local source = TestInput.playerSource()
  local _, pagedGrid = createPagedGridUnderACursor(source)
  local overlayOpen = false
  local scene = {ui = {characterGrid = pagedGrid}, inputDeviceOverlay = {isActive = function() return overlayOpen end}}

  pressInCharacterSelect(scene, UIKeyPress.NEXT_PAGE)
  assert(pagedGrid.currentPage == 2, "raise2 should turn to the next page")
  pressInCharacterSelect(scene, UIKeyPress.PREVIOUS_PAGE)
  assert(pagedGrid.currentPage == 1, "raise1 should turn to the previous page")
  overlayOpen = true
  pressInCharacterSelect(scene, UIKeyPress.NEXT_PAGE)

  assert(pagedGrid.currentPage == 1, "no page should turn under the input device overlay")
end

-- a character button that can be super selected, recording how long each of its clicks was held and by which source,
-- under a cursor
local function createSuperSelectButtonUnderACursor(source)
  local button = createClickCountingButton()
  button.holds = {}
  button.holdSources = {}
  button.onClick = function(self, inputSource, secondsHeld)
    self.holds[#self.holds + 1] = secondsHeld
    self.holdSources[#self.holdSources + 1] = inputSource
  end
  CharacterSelectScene.applySuperSelectInteraction(button)
  local grid = Grid({unitSize = 8, gridWidth = 2, gridHeight = 1})
  grid:createElementAt(1, 1, 1, 1, "character", button)
  grid:createElementAt(2, 1, 1, 1, "other", createClickCountingButton())
  local cursor = GridCursor({grid = grid, player = source.player, frameImages = FRAME_IMAGES})
  local root = UIElement({})
  root:focusChild(cursor, source)
  return root, cursor, button
end

-- Dispatches a frame of dt seconds in which the source holds select
local function dispatchHeldSelect(root, source, dt)
  local device = source:getDevice()
  device.isPressed[UIKeyPress.SELECT.keyName] = 1
  root:dispatchPresses(source, dt)
  device.isPressed[UIKeyPress.SELECT.keyName] = nil
end

local function testACharacterButtonClicksWithTheTimeItsSelectWasHeld()
  local source = TestInput.playerSource()
  local root, cursor, button = createSuperSelectButtonUnderACursor(source)

  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  dispatchHeldSelect(root, source, 0.5)
  dispatchHeldSelect(root, source, 0.25)
  assert(#button.holds == 0, "the button should not click while the select is held")
  TestInput.dispatch(root, source)
  assert(#button.holds == 1 and button.holds[1] == 0.75, "the release should click with the time held")
  assert(button.holdSources[1] == source, "the release should click for the source that held the select")
  TestInput.dispatch(root, source, UIKeyPress.RIGHT)

  assert(cursor.selectedGridPos.x == 2, "the cursor should move once no select is held")
end

local function testASuperSelectThatLostTheFocusDoesNotClick()
  local source = TestInput.playerSource()
  local root, cursor, button = createSuperSelectButtonUnderACursor(source)
  TestInput.dispatch(root, source, UIKeyPress.SELECT)
  dispatchHeldSelect(root, source, 0.5)

  cursor:updatePosition(2, 1, true)
  cursor:updatePosition(1, 1, true)
  TestInput.dispatch(root, source)

  assert(#button.holds == 0, "a hold the button lost the focus during should not click")
end

-- An element shown over a screen takes the presses from the element the screen gives them to, keeps them while a row deeper
-- down is rebuilt, and gives them back to that element, which passes them on to what it has selected
local function testAnElementOverAScreenTakesThePressesAndGivesThemBack()
  local source = InputSource.anyPlayer
  local screen = UIElement({})
  screen.isFocusRoot = true
  local menu, items = createMenu(2)
  local page = UIElement({})
  page.onFocus = function(_, inputSource)
    page:focusChild(menu, inputSource)
  end
  page:addChild(menu)
  local overlay = createRecordingElement(true)
  screen:addChild(page)
  screen:focusChild(page, source)

  overlay:takePressesOver(screen)
  menu:setSelectedIndex(2)
  local overlayKeptThem = overlay:hasFocus(source)
  overlay:givePressesBack()

  assert(overlayKeptThem, "the element over the screen should keep the presses while the page's menu selects another row")
  assert(page:getFocusedElement(source) == items[2], "the page should pass the presses back to its menu's selected row")
end

-- A touch or the wheel in a part of a screen that takes the presses on a touch gives it the presses from the part that had them,
-- and the element holding the parts hears which part has them now
local function testATouchOrTheWheelGivesAPartThePresses()
  local source = InputSource.anyPlayer
  local focusRoot = UIElement({})
  focusRoot.isFocusRoot = true
  local holder = UIElement({layoutRules = {floating = Layout.floatAt("leftTop", 0, 0), layoutDirection = "topToBottom"}})
  local first, second = createRecordingElement(true), createRecordingElement(true)
  for _, part in ipairs({first, second}) do
    part:setLayoutRule("sizing", Layout.fixedSize(200, 50))
    part.focusesOnTouch = true
    part.onScroll = function() end
    holder:addChild(part)
  end
  local partsFocused = {}
  holder.onChildFocused = function(_, child)
    partsFocused[#partsFocused + 1] = child
  end
  GAME.uiRoot:addChild(holder)
  GAME.uiRoot:layOut()
  focusRoot:focusChild(holder, source)
  holder:focusChild(first, source)
  touchHandler:touch(100, 75)
  touchHandler:release(100, 75)
  local touchedHasPresses = holder.focusedChild[source] == second
  touchHandler:scroll(100, 25, 0, -1)
  local wheeledHasPresses = holder.focusedChild[source] == first
  holder:detach()
  assert(touchedHasPresses, "the part touched should have the presses")
  assert(wheeledHasPresses, "the part the wheel turned over should have the presses")
  assert(#partsFocused == 3 and partsFocused[2] == second and partsFocused[3] == first,
         "the holder should hear each part that got the presses, heard " .. #partsFocused)
end

local tests = {
  testFocusCallbacksFollowWhatIsPushedAndPopped = testFocusCallbacksFollowWhatIsPushedAndPopped,
  testFocusingTheDeepestFocusedChildAgainDoesNothing = testFocusingTheDeepestFocusedChildAgainDoesNothing,
  testAMenuMovesTheFocusWhenItsItemsChange = testAMenuMovesTheFocusWhenItsItemsChange,
  testEditingAnInputFieldKeepsHasFocusAMethod = testEditingAnInputFieldKeepsHasFocusAMethod,
  testAPressGoesToTheEndOfTheFocusChainFirst = testAPressGoesToTheEndOfTheFocusChainFirst,
  testAPressNobodyUsedClimbsTheChainOnce = testAPressNobodyUsedClimbsTheChainOnce,
  testAPressOutsideTheChainIsNotOffered = testAPressOutsideTheChainIsNotOffered,
  testSelectActivatesAndBackGoesBack = testSelectActivatesAndBackGoesBack,
  testAnActionOnlyRunsOnTheFirstElementThatHasOne = testAnActionOnlyRunsOnTheFirstElementThatHasOne,
  testHandlePressWinsOverActivate = testHandlePressWinsOverActivate,
  testADisabledElementEndsTheChainAboveIt = testADisabledElementEndsTheChainAboveIt,
  testTwoSourcesFocusTheSameElementIndependently = testTwoSourcesFocusTheSameElementIndependently,
  testResigningFocusGivesItToTheElementThatFocused = testResigningFocusGivesItToTheElementThatFocused,
  testOnlyTheDeepestFocusedElementHasFocus = testOnlyTheDeepestFocusedElementHasFocus,
  testTheRootCannotResignItsFocus = testTheRootCannotResignItsFocus,
  testFocusingAChildDropsWhatWasFocusedBelow = testFocusingAChildDropsWhatWasFocusedBelow,
  testAScrollTextKeepsItsDirectionsAndIgnoresASelect = testAScrollTextKeepsItsDirectionsAndIgnoresASelect,
  testAMenuFocusesItsSelectedItem = testAMenuFocusesItsSelectedItem,
  testAnElementOverAScreenTakesThePressesAndGivesThemBack = testAnElementOverAScreenTakesThePressesAndGivesThemBack,
  testATouchOrTheWheelGivesAPartThePresses = testATouchOrTheWheelGivesAPartThePresses,
  testBackInAMenuGoesToItsLastItemAndThenActivatesIt = testBackInAMenuGoesToItsLastItemAndThenActivatesIt,
  testAControlInAMenuItemGetsItsItemsPresses = testAControlInAMenuItemGetsItsItemsPresses,
  testAGridCursorFocusesTheCellItIsOn = testAGridCursorFocusesTheCellItIsOn,
  testACursorOnASharedToggleCellFocusesThatPlayersToggle = testACursorOnASharedToggleCellFocusesThatPlayersToggle,
  testASharedCarouselIsOnlyFocusedByASelect = testASharedCarouselIsOnlyFocusedByASelect,
  testOnePlayerLeavingASharedSelectorKeepsTheOtherIn = testOnePlayerLeavingASharedSelectorKeepsTheOtherIn,
  testASelectAfterAPageTurnActivatesTheNewPage = testASelectAfterAPageTurnActivatesTheNewPage,
  testTheRaiseKeysTurnTheCharacterPageFromAnywhereInCharacterSelect = testTheRaiseKeysTurnTheCharacterPageFromAnywhereInCharacterSelect,
  testACharacterButtonClicksWithTheTimeItsSelectWasHeld = testACharacterButtonClicksWithTheTimeItsSelectWasHeld,
  testASuperSelectThatLostTheFocusDoesNotClick = testASuperSelectThatLostTheFocusDoesNotClick,
}

local names = {}
for name in pairs(tests) do
  names[#names + 1] = name
end
table.sort(names)
for _, name in ipairs(names) do
  tests[name]()
  logger.trace("passed test " .. name)
end
