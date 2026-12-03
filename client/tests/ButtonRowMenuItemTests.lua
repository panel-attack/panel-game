local ButtonRowMenuItem = require("client.src.ui.ButtonRowMenuItem")
local ButtonMenuItem = require("client.src.ui.ButtonMenuItem")
local Menu = require("client.src.ui.Menu")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local Player = require("client.src.Player")
local UIKeyPress = require("client.src.input.UIKeyPress")
local touchHandler = require("client.src.ui.touchHandler")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

-- Returns a row of the buttons One, Two and Three, which count the times each is run in runs by its title
---@return ButtonRowMenuItem
---@return table<string, integer> runs
local function oneTwoThreeRow()
  local runs = {}
  local buttons = {}
  for _, title in ipairs({"One", "Two", "Three"}) do
    runs[title] = 0
    buttons[#buttons + 1] = ButtonMenuItem.createForButtonRow({title = title, translate = false, onClick = function()
      runs[title] = runs[title] + 1
    end})
  end
  return ButtonRowMenuItem({buttons = buttons}), runs
end

-- Returns the keys of a device that has none of them down, for the test to press
local function createFakeInputs()
  return {isDown = {}, isPressed = {}, isUp = {}}
end

-- Returns the input source of a new player whose presses the test sets
---@return InputSource
local function createPlayerSource()
  local player = Player("buttonRowTester", -1, true)
  player.inputConfiguration = createFakeInputs()
  return player.inputSource
end

-- Dispatches one frame from root in which the source makes the press
---@param root UiElement
---@param source InputSource
---@param press UIKeyPress
local function dispatch(root, source, press)
  local device = source:getDevice()
  device.isDown[press.keyName] = true
  root:dispatchPresses(source, 0)
  device.isDown[press.keyName] = nil
end

-- Returns a menu of a button row under a key row stand-in, the menu focused by a new player from a root, the button row selected
---@return UiElement root
---@return Menu menu
---@return ButtonRowMenuItem row
---@return table<string, integer> runs
---@return InputSource source
local function focusedMenuWithARowSelected()
  local row, runs = oneTwoThreeRow()
  local above = ButtonMenuItem({title = "Above", translate = false, onClick = function() end})
  local menu = Menu({menuItems = {above, row}})
  local root = UIElement({})
  root.isFocusRoot = true
  root:addChild(menu)
  local source = createPlayerSource()
  root:focusChild(menu, source)
  menu:setSelectedIndex(2)
  return root, menu, row, runs, source
end

-- The buttons of a row sit side by side, as wide as each other
local function theButtonsOfARowAreAsWideAsEachOther()
  local row = oneTwoThreeRow()
  row:setLayoutRule("sizing", {horizontal = Layout.fixed(400)})
  row:layOut()
  local one, two, three = row.buttons[1], row.buttons[2], row.buttons[3]

  assertEqual(two.layoutRect.width, one.layoutRect.width, "The width of Two beside One")
  assertEqual(three.layoutRect.width, one.layoutRect.width, "The width of Three beside One")
  assert(two.layoutRect.x > one.layoutRect.x and three.layoutRect.x > two.layoutRect.x, "The buttons should be in order left to right")
  assertEqual(one.layoutRect.height, Layout.TOUCH_TARGET_SIZE, "A button's height")
end

-- While the menu's selection is on the row, only its selected button, the first, is drawn selected
local function onlyTheSelectedButtonIsSelected()
  local _, menu, row = focusedMenuWithARowSelected()

  assert(row.buttons[1].isSelected, "The row's first button should be selected")
  assert(not row.buttons[2].isSelected and not row.buttons[3].isSelected, "The other buttons should not be selected")

  menu:setSelectedIndex(1)

  assert(not row.buttons[1].isSelected, "No button should be selected once the menu's selection leaves the row")
end

-- Right and left move the row's selection between its buttons, and a select runs the selected one
local function rightLeftAndSelectRunTheButtonMovedTo()
  local root, menu, row, runs, source = focusedMenuWithARowSelected()

  dispatch(root, source, UIKeyPress.RIGHT)
  dispatch(root, source, UIKeyPress.RIGHT)
  dispatch(root, source, UIKeyPress.LEFT)
  dispatch(root, source, UIKeyPress.SELECT)

  assertEqual(menu.selectedIndex, 2, "The menu's selection")
  assert(row.buttons[2].isSelected and not row.buttons[1].isSelected, "Two should be the selected button")
  assertEqual(runs.Two, 1, "The times a select ran Two")
  assertEqual(runs.One + runs.Three, 0, "The times a select ran the other buttons")
end

-- Right on the last button and left on the first keep the selection where it is
local function theSelectionStopsAtTheRowsEnds()
  local root, _, row, _, source = focusedMenuWithARowSelected()

  dispatch(root, source, UIKeyPress.LEFT)
  assert(row.buttons[1].isSelected, "Left on the first button should keep it selected")

  for _ = 1, 3 do
    dispatch(root, source, UIKeyPress.RIGHT)
  end
  assert(row.buttons[3].isSelected, "Right on the last button should keep it selected")
end

-- Up leaves the row for the menu's row above it
local function upLeavesTheRow()
  local root, menu, _, _, source = focusedMenuWithARowSelected()

  dispatch(root, source, UIKeyPress.UP)

  assertEqual(menu.selectedIndex, 1, "The menu's selection after up from the button row")
end

-- A tap on a button runs that button, whichever button the row has selected
local function aTapRunsTheButtonTapped()
  local row, runs = oneTwoThreeRow()
  row:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 0))
  GAME.uiRoot:addChild(row)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local x, y = row.buttons[3]:getScreenPos()
    touchHandler:touch(x + 4, y + 4)
    touchHandler:release(x + 4, y + 4)
    assertEqual(runs.Three, 1, "The times a tap ran Three")
    assertEqual(runs.One, 0, "The times a tap ran the selected One")
    assertEqual(row.selectedButtonIndex, 3, "The button the row's selection is on after the tap on Three")
  end)
  touchHandler:release(0, 0)
  row:detach()
  if not ok then
    error(err, 0)
  end
end

theButtonsOfARowAreAsWideAsEachOther()
onlyTheSelectedButtonIsSelected()
rightLeftAndSelectRunTheButtonMovedTo()
theSelectionStopsAtTheRowsEnds()
upLeavesTheRow()
aTapRunsTheButtonTapped()
